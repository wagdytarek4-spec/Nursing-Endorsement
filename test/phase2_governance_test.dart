import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:nicu_endorse/models/audit_entry.dart';
import 'package:nicu_endorse/models/patient.dart';
import 'package:nicu_endorse/models/user_role.dart';
import 'package:nicu_endorse/state/app_state.dart';
import 'package:nicu_endorse/state/patient_store.dart';

void main() {
  group('UserRole RBAC matrix', () {
    test('parses storage keys, defaults legacy null to nurse, honors bootstrap admin', () {
      expect(UserRole.fromString('admin'), UserRole.admin);
      expect(UserRole.fromString('charge_nurse'), UserRole.chargeNurse);
      expect(UserRole.fromString('nurse'), UserRole.nurse);
      expect(UserRole.fromString('viewer'), UserRole.viewer);
      expect(UserRole.fromString(null), UserRole.nurse);
      expect(UserRole.fromString('unknown'), UserRole.nurse);
      expect(
        UserRole.fromString('viewer', isBootstrapAdmin: true),
        UserRole.admin,
      );
    });

    test('enforces expected permission matrix per role', () {
      expect(UserRole.admin.canManageUsers, isTrue);
      expect(UserRole.admin.canManageDepartments, isTrue);
      expect(UserRole.admin.canDeletePatients, isTrue);

      expect(UserRole.chargeNurse.canManageUsers, isFalse);
      expect(UserRole.chargeNurse.canArchivePatients, isTrue);
      expect(UserRole.chargeNurse.canDeletePatients, isTrue);
      expect(UserRole.chargeNurse.canEditPatients, isTrue);

      expect(UserRole.nurse.canEditPatients, isTrue);
      expect(UserRole.nurse.canArchivePatients, isFalse);
      expect(UserRole.nurse.canDeletePatients, isFalse);

      expect(UserRole.viewer.isReadOnly, isTrue);
      expect(UserRole.viewer.canEditPatients, isFalse);
      expect(UserRole.viewer.canViewAuditTrail, isTrue);
    });
  });

  group('Audit Trail summary & recording', () {
    test('builds concise human-readable summaries for scalar, JSON list, and archive diffs', () {
      expect(
        buildFieldChangeSummary(
          fieldKey: 'vent_fio2',
          previousValue: '30',
          newValue: '40',
        ),
        'Changed FiO2 (%): "30" → "40"',
      );

      expect(
        buildFieldChangeSummary(
          fieldKey: 'archived',
          previousValue: '',
          newValue: '1',
        ),
        'Archived patient case',
      );

      final beforeMeds = jsonEncode([
        {'name': 'Ampicillin'}
      ]);
      final afterMeds = jsonEncode([
        {'name': 'Ampicillin'},
        {'name': 'Gentamicin'}
      ]);
      expect(
        buildFieldChangeSummary(
          fieldKey: 'med_records',
          previousValue: beforeMeds,
          newValue: afterMeds,
        ),
        'Added 1 item(s) in Medications (total: 2)',
      );
    });

    test('records a single clean audit entry after debounced typing and skips no-ops', () async {
      final audits = <AuditEntry>[];
      final store = PatientStore(
        debounceDuration: const Duration(milliseconds: 40),
        customWriter: (_, _) async {},
        customAuditWriter: (entry) async => audits.add(entry),
        currentUserNameProvider: () => 'Nurse Mona',
        currentUidProvider: () => 'uid_mona',
        currentRoleProvider: () => UserRole.nurse,
        reminderSyncCallback: (_) {},
      );

      final p = Patient('p1', {'name': 'Baby Z', 'history': 'Initial'});
      store.applyRemoteSnapshot([p]);

      // Rapid typing should produce only ONE before->after audit record.
      store.updateField(p, 'history', 'Initial +', immediate: false);
      store.updateField(p, 'history', 'Initial + RDS', immediate: false);
      await Future<void>.delayed(const Duration(milliseconds: 90));

      expect(audits.length, 1);
      expect(audits.single.action, AuditAction.update);
      expect(audits.single.section, 'History');
      expect(audits.single.by, 'Nurse Mona');
      expect(audits.single.byRole, 'nurse');
      expect(audits.single.summary, 'Changed History: "Initial" → "Initial + RDS"');

      // Typing and reverting back to original before flush should record NO audit entry.
      store.updateField(p, 'history', 'temp', immediate: false);
      store.updateField(p, 'history', 'Initial + RDS', immediate: false);
      await store.flushPatient('p1');
      expect(audits.length, 1);

      store.dispose();
    });

    test('blocks unauthorized writes for Viewer and archive for Nurse', () async {
      var writeCalls = 0;
      final audits = <AuditEntry>[];

      final viewerStore = PatientStore(
        customWriter: (_, _) async => writeCalls++,
        customAuditWriter: (e) async => audits.add(e),
        currentRoleProvider: () => UserRole.viewer,
        reminderSyncCallback: (_) {},
      );
      final p = Patient('p1', {'name': 'Baby 1', 'history': 'orig'});
      viewerStore.applyRemoteSnapshot([p]);

      viewerStore.updateField(p, 'history', 'tampered', immediate: true);
      await viewerStore.flushAll();
      expect(writeCalls, 0);
      expect(p.g('history'), 'orig');
      expect(viewerStore.lastError, contains('Read-only'));
      viewerStore.dispose();

      final nurseStore = PatientStore(
        customWriter: (_, _) async => writeCalls++,
        customAuditWriter: (e) async => audits.add(e),
        currentRoleProvider: () => UserRole.nurse,
        reminderSyncCallback: (_) {},
      );
      nurseStore.applyRemoteSnapshot([p]);
      nurseStore.updateField(p, 'archived', '1', immediate: true);
      await nurseStore.flushAll();
      expect(writeCalls, 0);
      expect(nurseStore.lastError, contains('Charge Nurse or Admin'));
      nurseStore.dispose();

      final chargeStore = PatientStore(
        customWriter: (_, _) async => writeCalls++,
        customAuditWriter: (e) async => audits.add(e),
        currentUserNameProvider: () => 'Charge Hoda',
        currentUidProvider: () => 'uid_hoda',
        currentRoleProvider: () => UserRole.chargeNurse,
        reminderSyncCallback: (_) {},
      );
      chargeStore.applyRemoteSnapshot([p]);
      chargeStore.updateField(p, 'archived', '1', immediate: true);
      await chargeStore.flushAll();
      expect(writeCalls, 1);
      expect(audits.single.action, AuditAction.archive);
      chargeStore.dispose();
    });
  });

  group('Per-user department access control', () {
    test('resolves allDepts for admins/bootstrap and defaults legacy approved users to nicu', () {
      final adminAccess = AppState.resolveDepartmentAccess(
        {'approved': true, 'role': 'admin'},
        role: UserRole.admin,
        isBootstrapAdmin: false,
      );
      expect(adminAccess.allDepts, isTrue);

      final legacyNurse = AppState.resolveDepartmentAccess(
        {'approved': true, 'role': 'nurse'},
        role: UserRole.nurse,
        isBootstrapAdmin: false,
      );
      expect(legacyNurse.allDepts, isFalse);
      expect(legacyNurse.allowedDepts, ['nicu']);

      final pendingUser = AppState.resolveDepartmentAccess(
        {'approved': false, 'role': 'nurse'},
        role: UserRole.nurse,
        isBootstrapAdmin: false,
      );
      expect(pendingUser.allDepts, isFalse);
      expect(pendingUser.allowedDepts, isEmpty);

      final scopedCharge = AppState.resolveDepartmentAccess(
        {
          'approved': true,
          'role': 'charge_nurse',
          'allDepts': false,
          'allowedDepts': ['nicu', 'picu'],
        },
        role: UserRole.chargeNurse,
        isBootstrapAdmin: false,
      );
      expect(scopedCharge.allDepts, isFalse);
      expect(scopedCharge.allowedDepts, ['nicu', 'picu']);
    });

    test('blocks PatientStore writes or transfers to unauthorized departments', () async {
      var writeCalls = 0;
      final store = PatientStore(
        customWriter: (_, _) async => writeCalls++,
        currentUserNameProvider: () => 'Charge Nurse',
        currentUidProvider: () => 'uid_charge',
        currentRoleProvider: () => UserRole.chargeNurse,
        canAccessDepartmentProvider: (deptId) => deptId == 'nicu',
        reminderSyncCallback: (_) {},
      );

      final picuPatient = Patient('p_picu', {'name': 'Baby P', 'deptId': 'picu'});
      final nicuPatient = Patient('p_nicu', {'name': 'Baby N', 'deptId': 'nicu'});
      store.applyRemoteSnapshot([picuPatient, nicuPatient]);

      // Editing a PICU patient is blocked
      store.updateField(picuPatient, 'history', 'blocked', immediate: true);
      await store.flushAll();
      expect(writeCalls, 0);
      expect(store.lastError, contains('access'));

      // Transferring a NICU patient to PICU is blocked
      store.updateField(nicuPatient, 'deptId', 'picu', immediate: true);
      await store.flushAll();
      expect(writeCalls, 0);
      expect(store.lastError, contains('target department'));

      // Editing NICU patient succeeds
      store.updateField(nicuPatient, 'history', 'Stable', immediate: true);
      await store.flushAll();
      expect(writeCalls, 1);

      store.dispose();
    });
  });
}
