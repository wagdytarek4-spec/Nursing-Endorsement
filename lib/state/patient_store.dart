import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../models/audit_entry.dart';
import '../models/department.dart';
import '../models/patient.dart';
import '../models/shift_handover.dart';
import '../models/user_role.dart';
import 'app_state.dart';

typedef FirestorePatchWriter = Future<void> Function(
  String patientId,
  Map<String, dynamic> patch,
);

typedef AuditEntryWriter = Future<void> Function(AuditEntry entry);

enum SaveStatus { idle, saving, saved, error }

class PatientStore extends ChangeNotifier {
  static const Duration defaultDebounceDuration = Duration(milliseconds: 600);

  final Duration debounceDuration;
  final FirestorePatchWriter? customWriter;
  final AuditEntryWriter? customAuditWriter;
  final String Function() _currentUserNameProvider;
  final String Function() _currentUidProvider;
  final UserRole Function() _currentRoleProvider;
  final bool Function(String deptId) _canAccessDepartmentProvider;
  final void Function(List<Map<String, dynamic>>)? reminderSyncCallback;

  List<Patient> items = [];
  bool loaded = false;
  bool _started = false;
  String? _activeScopeKey;
  VoidCallback? _appStateListener;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _subscription;
  String? lastError;
  SaveStatus saveStatus = SaveStatus.idle;

  /// Staged edits waiting for debounce timer before hitting Firestore.
  final Map<String, Map<String, String>> _pendingFields = {};

  /// Original field values captured before the current debounced edit batch,
  /// used to generate clean before→after audit trail diffs on flush.
  final Map<String, Map<String, String>> _pendingOriginals = {};

  /// Edits currently in flight to Firestore so incoming snapshots never flicker/clobber them.
  final Map<String, Map<String, String>> _inFlightFields = {};

  /// Per-patient debounce timers.
  final Map<String, Timer> _debounceTimers = {};

  /// Timer to reset the subtle "Saved" indicator back to idle.
  Timer? _savedIndicatorTimer;

  PatientStore({
    this.debounceDuration = defaultDebounceDuration,
    this.customWriter,
    this.customAuditWriter,
    String Function()? currentUserNameProvider,
    String Function()? currentUidProvider,
    UserRole Function()? currentRoleProvider,
    bool Function(String deptId)? canAccessDepartmentProvider,
    this.reminderSyncCallback,
  })  : _currentUserNameProvider =
            currentUserNameProvider ?? (() => appState.currentUserName),
        _currentUidProvider =
            currentUidProvider ?? (() => appState.currentUid),
        _currentRoleProvider =
            currentRoleProvider ?? (() => appState.currentRole),
        _canAccessDepartmentProvider = canAccessDepartmentProvider ??
            ((deptId) => appState.canAccessDepartment(deptId));

  CollectionReference<Map<String, dynamic>> get _col =>
      FirebaseFirestore.instance.collection('patients');

  bool get hasPendingSaves =>
      _pendingFields.values.any((m) => m.isNotEmpty) ||
      _inFlightFields.values.any((m) => m.isNotEmpty);

  Patient? byId(String id) {
    for (final p in items) {
      if (p.id == id) return p;
    }
    return null;
  }

  List<Patient> forDepartment(String deptId) =>
      items.where((p) => p.deptId == deptId).toList();

  /// Streams chronological audit trail entries for [patientId] (newest first).
  Stream<List<AuditEntry>> watchAuditLog(String patientId, {int limit = 100}) {
    return _col
        .doc(patientId)
        .collection('audit_log')
        .orderBy('at', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) => [
              for (final d in snap.docs)
                AuditEntry.fromFirestore(d.id, d.data()),
            ]);
  }

  /// Streams chronological ISBAR shift handover records for [patientId].
  Stream<List<ShiftHandover>> watchHandovers(
    String patientId, {
    int limit = 40,
  }) {
    return _col
        .doc(patientId)
        .collection('handovers')
        .orderBy('handedOverAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) => [
              for (final d in snap.docs)
                ShiftHandover.fromFirestore(d.id, d.data()),
            ]);
  }

  /// Signs off and persists a structured ISBAR shift handover for [patient].
  Future<String?> recordShiftHandover(
    Patient patient, {
    required String shift,
    required String identification,
    required String situation,
    required String background,
    required String assessment,
    required String recommendation,
  }) async {
    final role = _currentRoleProvider();
    if (!role.canEditPatients) {
      return 'Read-only role (${role.label}) cannot sign off shift handovers.';
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final by = _currentUserNameProvider();
    final byUid = _currentUidProvider();

    final handover = ShiftHandover(
      id: '',
      patientId: patient.id,
      patientName: patient.g('name'),
      deptId: patient.deptId,
      shift: shift,
      acuity: patient.status,
      identification: identification.trim(),
      situation: situation.trim(),
      background: background.trim(),
      assessment: assessment.trim(),
      recommendation: recommendation.trim(),
      fromName: by,
      fromUid: byUid,
      fromRole: role.storageKey,
      handedOverAt: now,
    );

    try {
      await _col
          .doc(patient.id)
          .collection('handovers')
          .add(handover.toFirestore());

      final summaryLine = '$shift by $by';
      updateField(patient, 'last_handover', summaryLine, immediate: true);
      unawaited(_writeAuditEntry(AuditEntry(
        id: '',
        patientId: patient.id,
        patientName: patient.g('name'),
        deptId: patient.deptId,
        action: AuditAction.create,
        fieldKey: 'last_handover',
        fieldLabel: 'Shift Handover (ISBAR)',
        section: 'ISBAR Handover',
        summary: 'Signed off $shift handover (${patient.status})',
        by: by,
        byUid: byUid,
        byRole: role.storageKey,
        at: now,
      )));
      return null;
    } catch (e) {
      return 'Could not save shift handover: $e';
    }
  }

  /// Co-signs an existing ISBAR shift handover as the receiving nurse.
  Future<String?> acknowledgeHandover(
    Patient patient,
    ShiftHandover handover,
  ) async {
    final role = _currentRoleProvider();
    if (!role.canEditPatients) {
      return 'Read-only role (${role.label}) cannot acknowledge handovers.';
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final by = _currentUserNameProvider();
    final byUid = _currentUidProvider();

    try {
      await _col
          .doc(patient.id)
          .collection('handovers')
          .doc(handover.id)
          .update({
        'toName': by,
        'toUid': byUid,
        'acknowledgedAt': now,
      });
      unawaited(_writeAuditEntry(AuditEntry(
        id: '',
        patientId: patient.id,
        patientName: patient.g('name'),
        deptId: patient.deptId,
        action: AuditAction.update,
        fieldKey: 'last_handover',
        fieldLabel: 'Shift Handover (ISBAR)',
        section: 'ISBAR Handover',
        summary:
            'Acknowledged ${handover.shift} handover from ${handover.fromName}',
        by: by,
        byUid: byUid,
        byRole: role.storageKey,
        at: now,
      )));
      return null;
    } catch (e) {
      return 'Could not acknowledge handover: $e';
    }
  }

  Future<void> load() async {
    if (_started) return;
    _started = true;
    appState.onBeforeUnload = () {
      flushAll();
    };
    _appStateListener ??= () {
      if (_started && _activeScopeKey != appState.departmentScopeKey) {
        _subscribeForCurrentScope();
      }
    };
    appState.addListener(_appStateListener!);
    _subscribeForCurrentScope();
  }

  void _subscribeForCurrentScope() {
    _subscription?.cancel();
    _subscription = null;
    final scopeKey = appState.departmentScopeKey;
    _activeScopeKey = scopeKey;

    if (!appState.allDeptsAccess && appState.allowedDeptIds.isEmpty) {
      applyRemoteSnapshot(const []);
      return;
    }

    Query<Map<String, dynamic>> query = _col;
    if (!appState.allDeptsAccess) {
      final allowed = appState.allowedDeptIds;
      if (allowed.length <= 30) {
        query = _col.where('deptId', whereIn: allowed);
      }
    }

    _subscription = query.snapshots().listen((snap) {
      final incoming = <Patient>[
        for (final d in snap.docs) Patient.fromFirestore(d.id, d.data()),
      ].where((p) => _canAccessDepartmentProvider(p.deptId)).toList();
      applyRemoteSnapshot(incoming);
    }, onError: (Object error) {
      loaded = true;
      lastError = 'Could not sync patient records: $error';
      notifyListeners();
    });
  }

  /// Applies a fresh list of remote patients while preserving any local
  /// pending or in-flight field edits so concurrent updates never clobber typing.
  @visibleForTesting
  void applyRemoteSnapshot(List<Patient> incoming) {
    final wasLoaded = loaded;
    final prevMetaByPatient = <String, Map<String, FieldMeta>>{
      for (final old in items) old.id: Map<String, FieldMeta>.from(old.meta),
    };
    final prevIds = items.map((e) => e.id).toSet();
    final selfUid = _currentUidProvider();

    for (final p in incoming) {
      final inFlight = _inFlightFields[p.id];
      if (inFlight != null && inFlight.isNotEmpty) {
        p.data.addAll(inFlight);
      }
      final pending = _pendingFields[p.id];
      if (pending != null && pending.isNotEmpty) {
        p.data.addAll(pending);
      }

      // Emit real-time change notifications only after initial load when On Duty is active.
      if (wasLoaded && reminderSyncCallback == null && appState.onDuty) {
        final pname = p.g('name').trim().isEmpty ? 'Patient' : p.g('name').trim();
        if (!prevIds.contains(p.id)) {
          final createdByUid = p.meta.values.isNotEmpty ? p.meta.values.first.byUid : '';
          final createdBy = p.meta.values.isNotEmpty ? p.meta.values.first.by : 'Team';
          if (createdByUid.isNotEmpty && createdByUid != selfUid) {
            appState.notifyRemoteChange(
              patientId: p.id,
              patientName: pname,
              fieldLabel: 'New case added',
              editorName: createdBy,
              atMs: DateTime.now().millisecondsSinceEpoch,
            );
          }
        } else {
          final oldMeta = prevMetaByPatient[p.id] ?? const {};
          final changedLabels = <String>[];
          String editor = 'Team';
          int latestAt = 0;
          for (final entry in p.meta.entries) {
            final fm = entry.value;
            final prevAt = oldMeta[entry.key]?.at ?? 0;
            if (fm.at > prevAt && fm.byUid.isNotEmpty && fm.byUid != selfUid) {
              changedLabels.add(auditFieldLabel(entry.key));
              if (fm.at >= latestAt) {
                latestAt = fm.at;
                editor = fm.by.isEmpty ? 'Team' : fm.by;
              }
            }
          }
          if (changedLabels.isNotEmpty) {
            final summary = changedLabels.length <= 2
                ? changedLabels.join(', ')
                : '${changedLabels.take(2).join(', ')} +${changedLabels.length - 2}';
            appState.notifyRemoteChange(
              patientId: p.id,
              patientName: pname,
              fieldLabel: summary,
              editorName: editor,
              atMs: latestAt,
            );
          }
        }
      }
    }
    items = incoming;
    loaded = true;
    lastError = null;
    _syncFollowUps();
    notifyListeners();
  }

  Future<void> stop() async {
    await flushAll();
    if (_appStateListener != null) {
      appState.removeListener(_appStateListener!);
      _appStateListener = null;
    }
    await _subscription?.cancel();
    _subscription = null;
    _activeScopeKey = null;
    _started = false;
    loaded = false;
    items = [];
    lastError = null;
    saveStatus = SaveStatus.idle;
    _savedIndicatorTimer?.cancel();
    for (final t in _debounceTimers.values) {
      t.cancel();
    }
    _debounceTimers.clear();
    _pendingFields.clear();
    _pendingOriginals.clear();
    _inFlightFields.clear();
    notifyListeners();
  }

  /// Updates a single field with partial-merge persistence and RBAC enforcement.
  /// Set [immediate] to `false` for text fields (debounced 600ms) and `true`
  /// for discrete interactions (chips, dropdowns, dialogs, records).
  void updateField(
    Patient patient,
    String key,
    String value, {
    bool immediate = false,
  }) {
    updateFields(patient, {key: value}, immediate: immediate);
  }

  /// Updates one or more fields atomically via Firestore partial merge.
  void updateFields(
    Patient patient,
    Map<String, String> fields, {
    bool immediate = true,
  }) {
    if (fields.isEmpty) return;

    final role = _currentRoleProvider();
    if (!role.canEditPatients) {
      lastError = 'Read-only role (${role.label}) cannot edit patient records.';
      notifyListeners();
      return;
    }
    if (fields.containsKey('archived') && !role.canArchivePatients) {
      lastError = 'Only Charge Nurse or Admin can archive/restore cases.';
      notifyListeners();
      return;
    }
    if (!_canAccessDepartmentProvider(patient.deptId)) {
      lastError = 'You do not have access to this department.';
      notifyListeners();
      return;
    }
    final nextDept = fields['deptId'];
    if (nextDept != null && !_canAccessDepartmentProvider(nextDept)) {
      lastError = 'You do not have access to the target department.';
      notifyListeners();
      return;
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final by = _currentUserNameProvider();
    final byUid = _currentUidProvider();
    final target = byId(patient.id) ?? patient;

    final staged = _pendingFields.putIfAbsent(patient.id, () => {});
    final originals = _pendingOriginals.putIfAbsent(patient.id, () => {});
    var affectsReminders = false;

    for (final entry in fields.entries) {
      // Snapshot the original value only once per staged edit window.
      originals.putIfAbsent(entry.key, () => target.data[entry.key] ?? '');

      target.data[entry.key] = entry.value;
      if (!identical(target, patient)) {
        patient.data[entry.key] = entry.value;
      }
      final fm = FieldMeta(by: by, byUid: byUid, at: now);
      target.meta[entry.key] = fm;
      if (!identical(target, patient)) {
        patient.meta[entry.key] = fm;
      }
      staged[entry.key] = entry.value;

      if (entry.key == 'follow_ups' ||
          entry.key == 'todos' ||
          entry.key == 'archived' ||
          entry.key == 'name') {
        affectsReminders = true;
      }
    }

    target.data['updated'] = now.toString();
    if (!identical(target, patient)) {
      patient.data['updated'] = now.toString();
    }

    saveStatus = SaveStatus.saving;
    _savedIndicatorTimer?.cancel();

    if (affectsReminders) {
      _syncFollowUps();
    }
    notifyListeners();

    _debounceTimers.remove(patient.id)?.cancel();
    if (immediate) {
      unawaited(flushPatient(patient.id));
    } else {
      _debounceTimers[patient.id] = Timer(debounceDuration, () {
        _debounceTimers.remove(patient.id);
        unawaited(flushPatient(patient.id));
      });
    }
  }

  /// Flushes any debounced edits for [patientId] immediately to Firestore
  /// and appends immutable audit trail entries for all changed fields.
  Future<void> flushPatient(String patientId) async {
    _debounceTimers.remove(patientId)?.cancel();
    final batch = _pendingFields.remove(patientId);
    final originals = _pendingOriginals.remove(patientId) ?? {};
    if (batch == null || batch.isEmpty) return;

    final inFlight = _inFlightFields.putIfAbsent(patientId, () => {});
    inFlight.addAll(batch);

    final now = DateTime.now().millisecondsSinceEpoch;
    final by = _currentUserNameProvider();
    final byUid = _currentUidProvider();
    final role = _currentRoleProvider();

    final metaPatch = <String, dynamic>{};
    for (final key in batch.keys) {
      metaPatch[key] = FieldMeta(by: by, byUid: byUid, at: now).toMap();
    }

    final payload = <String, dynamic>{
      ...batch,
      'updated': now.toString(),
      if (metaPatch.isNotEmpty) 'meta': metaPatch,
    };

    try {
      if (customWriter != null) {
        await customWriter!(patientId, payload);
      } else {
        await _col.doc(patientId).set(payload, SetOptions(merge: true));
      }
      lastError = null;
      _clearInFlightKeys(patientId, batch);

      // Record immutable audit trail entries for fields whose value actually changed.
      final patient = byId(patientId);
      final patientName = patient?.g('name') ?? '';
      final deptId = patient?.deptId ?? defaultDepartmentId;
      for (final entry in batch.entries) {
        final prevVal = originals[entry.key] ?? '';
        if (prevVal == entry.value) continue;
        final action = entry.key == 'archived'
            ? (entry.value == '1' ? AuditAction.archive : AuditAction.restore)
            : AuditAction.update;
        final audit = AuditEntry(
          id: '',
          patientId: patientId,
          patientName: patientName,
          deptId: deptId,
          action: action,
          fieldKey: entry.key,
          fieldLabel: auditFieldLabel(entry.key),
          section: auditSectionForKey(entry.key),
          summary: buildFieldChangeSummary(
            fieldKey: entry.key,
            previousValue: prevVal,
            newValue: entry.value,
          ),
          by: by,
          byUid: byUid,
          byRole: role.storageKey,
          at: now,
        );
        unawaited(_writeAuditEntry(audit));
      }

      if (!hasPendingSaves) {
        saveStatus = SaveStatus.saved;
        _savedIndicatorTimer?.cancel();
        _savedIndicatorTimer = Timer(const Duration(seconds: 2), () {
          if (!hasPendingSaves && saveStatus == SaveStatus.saved) {
            saveStatus = SaveStatus.idle;
            notifyListeners();
          }
        });
      }
    } catch (error) {
      _clearInFlightKeys(patientId, batch);
      // Restore any keys not overwritten by newer edits so data isn't lost.
      final restaged = _pendingFields.putIfAbsent(patientId, () => {});
      final restagedOriginals =
          _pendingOriginals.putIfAbsent(patientId, () => {});
      for (final entry in batch.entries) {
        restaged.putIfAbsent(entry.key, () => entry.value);
        if (originals.containsKey(entry.key)) {
          restagedOriginals.putIfAbsent(entry.key, () => originals[entry.key]!);
        }
      }
      final name = byId(patientId)?.g('name') ?? patientId;
      lastError = 'Could not save $name: $error';
      saveStatus = SaveStatus.error;
    }
    notifyListeners();
  }

  Future<void> _writeAuditEntry(AuditEntry entry) async {
    try {
      if (customAuditWriter != null) {
        await customAuditWriter!(entry);
      } else {
        await _col
            .doc(entry.patientId)
            .collection('audit_log')
            .add(entry.toFirestore());
      }
    } catch (_) {
      // Never block clinical saves if audit subcollection write encounters a transient issue.
    }
  }

  void _clearInFlightKeys(String patientId, Map<String, String> written) {
    final inFlight = _inFlightFields[patientId];
    if (inFlight == null) return;
    for (final entry in written.entries) {
      if (inFlight[entry.key] == entry.value) {
        inFlight.remove(entry.key);
      }
    }
    if (inFlight.isEmpty) {
      _inFlightFields.remove(patientId);
    }
  }

  Future<void> flushAll() async {
    final ids = _pendingFields.keys.toList();
    await Future.wait([for (final id in ids) flushPatient(id)]);
  }

  Future<Patient?> add(Map<String, String> data) async {
    final role = _currentRoleProvider();
    if (!role.canEditPatients) {
      lastError = 'Read-only role (${role.label}) cannot add patient cases.';
      notifyListeners();
      return null;
    }

    final ref = _col.doc();
    final now = DateTime.now().millisecondsSinceEpoch;
    final nowStr = now.toString();
    final deptId = (data['deptId'] ?? '').trim().isEmpty
        ? appState.selectedDeptId
        : data['deptId']!.trim();
    if (!_canAccessDepartmentProvider(deptId)) {
      lastError = 'You do not have access to add cases in this department.';
      notifyListeners();
      return null;
    }
    final fullData = <String, String>{
      ...data,
      'deptId': deptId,
      'created': nowStr,
      'updated': nowStr,
    };
    final p = Patient(ref.id, fullData);
    try {
      await ref.set({
        ...fullData,
        'meta': {
          'name': FieldMeta(
            by: _currentUserNameProvider(),
            byUid: _currentUidProvider(),
            at: now,
          ).toMap(),
        },
      });
      if (byId(p.id) == null) {
        items.add(p);
      }
      lastError = null;
      _syncFollowUps();
      unawaited(_writeAuditEntry(AuditEntry(
        id: '',
        patientId: p.id,
        patientName: p.g('name'),
        deptId: deptId,
        action: AuditAction.create,
        fieldKey: 'name',
        fieldLabel: 'Patient Record',
        section: 'Demographics',
        summary:
            'Created case "${p.g('name')}"${p.g('mrn').isNotEmpty ? ' (MRN ${p.g('mrn')})' : ''}',
        by: _currentUserNameProvider(),
        byUid: _currentUidProvider(),
        byRole: role.storageKey,
        at: now,
      )));
      notifyListeners();
      return p;
    } catch (error) {
      lastError = 'Could not add the patient: $error';
      notifyListeners();
      return null;
    }
  }

  Future<void> remove(Patient p) async {
    final role = _currentRoleProvider();
    if (!role.canDeletePatients) {
      lastError = 'Only Charge Nurse or Admin can delete patient cases.';
      notifyListeners();
      return;
    }
    if (!_canAccessDepartmentProvider(p.deptId)) {
      lastError = 'You do not have access to delete cases in this department.';
      notifyListeners();
      return;
    }

    // Cancel pending debounced saves so they cannot recreate the deleted document.
    _debounceTimers.remove(p.id)?.cancel();
    _pendingFields.remove(p.id);
    _pendingOriginals.remove(p.id);
    _inFlightFields.remove(p.id);

    try {
      // Write deletion audit entry before removing the parent document.
      await _writeAuditEntry(AuditEntry(
        id: '',
        patientId: p.id,
        patientName: p.g('name'),
        deptId: p.deptId,
        action: AuditAction.delete,
        fieldKey: 'name',
        fieldLabel: 'Patient Record',
        section: 'Demographics',
        summary:
            'Deleted case "${p.g('name')}"${p.g('mrn').isNotEmpty ? ' (MRN ${p.g('mrn')})' : ''}',
        by: _currentUserNameProvider(),
        byUid: _currentUidProvider(),
        byRole: role.storageKey,
        at: DateTime.now().millisecondsSinceEpoch,
      ));
      await _col.doc(p.id).delete();
      items.removeWhere((item) => item.id == p.id);
      lastError = null;
      _syncFollowUps();
    } catch (error) {
      lastError = 'Could not delete ${p.g('name')}: $error';
    }
    notifyListeners();
  }

  void _syncFollowUps() {
    final snapshots = <Map<String, dynamic>>[
      for (final p in items)
        if (!p.isArchived)
          {
            'id': p.id,
            'name': p.g('name').isEmpty ? 'Patient' : p.g('name'),
            'archived': p.isArchived,
            'weightDates': [
              for (final w in p.weightLog)
                if ((w['date'] ?? '').toString().isNotEmpty)
                  (w['date'] ?? '').toString(),
            ],
            'followUps': p.followUps,
            'todos': p.records('todos'),
          },
    ];
    if (reminderSyncCallback != null) {
      reminderSyncCallback!(snapshots);
    } else {
      appState.syncPatientsForReminders(snapshots);
    }
  }

  void touch() => notifyListeners();

  @override
  void dispose() {
    if (_appStateListener != null) {
      appState.removeListener(_appStateListener!);
      _appStateListener = null;
    }
    _subscription?.cancel();
    _savedIndicatorTimer?.cancel();
    for (final t in _debounceTimers.values) {
      t.cancel();
    }
    super.dispose();
  }
}

final patientStore = PatientStore();
