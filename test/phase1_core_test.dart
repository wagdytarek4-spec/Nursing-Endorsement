import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:nicu_endorse/models/patient.dart';
import 'package:nicu_endorse/state/app_state.dart';
import 'package:nicu_endorse/state/patient_store.dart';

void main() {
  group('Patient model & Firestore compatibility', () {
    test('parses birth_date in ISO and DD/MM/YYYY formats and computes age', () {
      final now = DateTime(2026, 12, 13);
      final pIso = Patient('p1', {'birth_date': '2026-12-03'});
      expect(pIso.g('age', now: now), '10d');

      final pSlash = Patient('p2', {'birth_date': '01/12/2026'});
      expect(pSlash.g('age', now: now), '12d');

      final pInvalid = Patient('p3', {'birth_date': '31/02/2026', 'age': '5d'});
      expect(pInvalid.g('age', now: now), '5d');
    });

    test('fromFirestore defaults missing deptId to nicu and preserves meta cleanly', () {
      final p = Patient.fromFirestore('baby1', {
        'name': 'Baby A',
        'mrn': '1234',
        'meta': {
          'history': {
            'by': 'Nurse Sara',
            'byUid': 'uid_1',
            'at': 1700000000000,
          },
        },
      });

      expect(p.deptId, defaultDepartmentId);
      expect(p.g('name'), 'Baby A');
      expect(p.data.containsKey('meta'), isFalse);
      expect(p.meta['history']?.by, 'Nurse Sara');
      expect(p.meta['history']?.byUid, 'uid_1');
      expect(p.meta['history']?.at, 1700000000000);
    });
  });

  group('PatientStore debounced partial-merge persistence', () {
    test('batches rapid keystrokes into a single partial patch write', () async {
      final writes = <(String, Map<String, dynamic>)>[];
      final store = PatientStore(
        debounceDuration: const Duration(milliseconds: 60),
        customWriter: (id, patch) async {
          writes.add((id, Map<String, dynamic>.from(patch)));
        },
        currentUserNameProvider: () => 'Nurse A',
        currentUidProvider: () => 'u_a',
        reminderSyncCallback: (_) {},
      );

      final patient = Patient('p1', {
        'name': 'Baby One',
        'history': '',
        'rounds': 'Initial rounds',
      });
      store.applyRemoteSnapshot([patient]);

      // Simulate rapid typing into history
      store.updateField(patient, 'history', 'B', immediate: false);
      store.updateField(patient, 'history', 'Bo', immediate: false);
      store.updateField(patient, 'history', 'Born at 32w', immediate: false);

      expect(writes, isEmpty);
      expect(store.hasPendingSaves, isTrue);

      await Future<void>.delayed(const Duration(milliseconds: 110));

      expect(writes.length, 1);
      final (writtenId, patch) = writes.single;
      expect(writtenId, 'p1');
      expect(patch['history'], 'Born at 32w');
      // Critical: partial merge must NOT overwrite untouched fields like `rounds`
      expect(patch.containsKey('rounds'), isFalse);
      expect((patch['meta'] as Map)['history']['by'], 'Nurse A');
      expect(store.hasPendingSaves, isFalse);

      store.dispose();
    });

    test('concurrent remote snapshot does not clobber pending or in-flight local edits', () async {
      final writeCompleter = Completer<void>();
      final writes = <Map<String, dynamic>>[];

      final store = PatientStore(
        debounceDuration: const Duration(milliseconds: 500),
        customWriter: (id, patch) async {
          writes.add(Map<String, dynamic>.from(patch));
          await writeCompleter.future;
        },
        currentUserNameProvider: () => 'Nurse A',
        currentUidProvider: () => 'u_a',
        reminderSyncCallback: (_) {},
      );

      final initial = Patient('p1', {'history': 'old', 'gas': 'old_gas'});
      store.applyRemoteSnapshot([initial]);

      // Nurse A starts typing history (staged pending)
      store.updateField(initial, 'history', 'draft_in_progress', immediate: false);

      // Nurse B saves `gas` remotely before Nurse A flushes
      store.applyRemoteSnapshot([
        Patient('p1', {'history': 'old', 'gas': 'pH 7.38'}),
      ]);

      expect(store.byId('p1')!.g('gas'), 'pH 7.38');
      expect(store.byId('p1')!.g('history'), 'draft_in_progress');

      // Flush starts (now in-flight)
      final flushFuture = store.flushPatient('p1');
      // Another snapshot arrives while Nurse A's write is still in-flight
      store.applyRemoteSnapshot([
        Patient('p1', {'history': 'old', 'gas': 'pH 7.40'}),
      ]);
      expect(store.byId('p1')!.g('gas'), 'pH 7.40');
      expect(store.byId('p1')!.g('history'), 'draft_in_progress');

      writeCompleter.complete();
      await flushFuture;
      expect(writes.length, 1);
      expect(writes.single['history'], 'draft_in_progress');
      expect(writes.single.containsKey('gas'), isFalse);

      store.dispose();
    });

    test('restages fields on write failure so retry does not lose edits', () async {
      var shouldFail = true;
      final writes = <Map<String, dynamic>>[];

      final store = PatientStore(
        debounceDuration: const Duration(milliseconds: 20),
        customWriter: (id, patch) async {
          if (shouldFail) throw Exception('offline');
          writes.add(Map<String, dynamic>.from(patch));
        },
        currentUserNameProvider: () => 'Nurse A',
        currentUidProvider: () => 'u_a',
        reminderSyncCallback: (_) {},
      );

      final p = Patient('p1', {'name': 'Baby X'});
      store.applyRemoteSnapshot([p]);
      store.updateField(p, 'rounds', 'Stable overnight', immediate: false);

      await store.flushPatient('p1');
      expect(store.saveStatus, SaveStatus.error);
      expect(store.hasPendingSaves, isTrue);

      shouldFail = false;
      await store.flushPatient('p1');
      expect(store.saveStatus, SaveStatus.saved);
      expect(store.hasPendingSaves, isFalse);
      expect(writes.single['rounds'], 'Stable overnight');

      store.dispose();
    });
  });

  group('FollowUpAlert evaluation', () {
    test('returns due and upcoming alerts while excluding done, dismissed, and disabled', () {
      const nowMs = 1700000000000;
      final snapshots = [
        {
          'id': 'p1',
          'name': 'Baby 1',
          'followUps': [
            {
              'id': 'a1',
              'note': 'Repeat bilirubin',
              'dueAtMs': nowMs + 10 * 60000, // due in 10 min
              'remindBeforeMin': 30,
              'done': false,
              'by': 'Nurse A',
            },
            {
              'id': 'a2',
              'note': 'Already done',
              'dueAtMs': nowMs - 5 * 60000,
              'remindBeforeMin': 30,
              'done': true,
            },
            {
              'id': 'a3',
              'note': 'No reminder set',
              'dueAtMs': nowMs + 5 * 60000,
              'remindBeforeMin': -1,
              'done': false,
            },
            {
              'id': 'a4',
              'note': 'Overdue lab check',
              'dueAtMs': nowMs - 15 * 60000, // 15 min overdue
              'remindBeforeMin': 15,
              'done': false,
            },
            {
              'id': 'a5',
              'note': 'Dismissed alert',
              'dueAtMs': nowMs + 2 * 60000,
              'remindBeforeMin': 30,
              'done': false,
            },
          ],
        },
      ];

      final alerts = AppState.computeActiveAlerts(
        snapshots,
        nowMs: nowMs,
        dismissedIds: {'a5'},
      );

      expect(alerts.map((a) => a.id).toList(), ['a4', 'a1']);
      expect(alerts.first.isOverdueAt(nowMs), isTrue);
      expect(alerts.last.isOverdueAt(nowMs), isFalse);
    });
  });
}
