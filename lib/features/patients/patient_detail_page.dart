import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/clinical/clinical_alerts.dart';
import '../../../core/clinical/clinical_calculators.dart';
import '../../../core/theme/medicus_theme.dart';
import '../../../models/patient.dart';
import '../../../models/shift_handover.dart';
import '../../../state/app_state.dart';
import '../../../state/patient_store.dart';
import 'patient_audit_log_page.dart';
import 'widgets/patient_common.dart';
import 'widgets/patient_tabs.dart';

const _tabs = [
  ('Summary', Icons.grid_view_rounded, Color(0xFF1FA37A)),
  ('History', Icons.history, Color(0xFF7B5CF0)),
  ('Rounds', Icons.medical_services_outlined, Color(0xFF2F7DE1)),
  ('Labs', Icons.science_outlined, Color(0xFFE0457B)),
  ('Imaging', Icons.image_outlined, Color(0xFF3AA0E8)),
  ('Culture', Icons.biotech, Color(0xFF8E65C5)),
  ('Blood Products', Icons.bloodtype, Color(0xFFD64B55)),
  ('Timeline', Icons.timeline, Color(0xFF547C9B)),
  ('Rx', Icons.medication_outlined, Color(0xFF2EB872)),
  ('Ventilation', Icons.air, Color(0xFF14A3B8)),
  ('Connection', Icons.cable, Color(0xFF607D8B)),
  ('Feeding', Icons.local_drink_outlined, Color(0xFFE08A1E)),
  ('Event', Icons.event_note, Color(0xFFD45B72)),
  ('Follow Up', Icons.assignment_turned_in_outlined, Color(0xFF00897B)),
  ('ISBAR Shift', Icons.swap_horiz_rounded, Color(0xFF0E7490)),
  ('Calc & I/O', Icons.calculate_outlined, Color(0xFF4F46E5)),
  ('Export & Print', Icons.description_outlined, Color(0xFF2867A8)),
];

class PatientDetailPage extends StatefulWidget {
  final String patientId;
  final Patient? initialPatient;
  final int initialTab;

  const PatientDetailPage({
    super.key,
    required this.patientId,
    this.initialPatient,
    this.initialTab = 0,
  });

  @override
  State<PatientDetailPage> createState() => _PatientDetailPageState();
}

class _PatientDetailPageState extends State<PatientDetailPage> {
  late int tab;
  late final Listenable _combined = Listenable.merge([patientStore, appState]);

  Patient? get _patient =>
      patientStore.byId(widget.patientId) ?? widget.initialPatient;

  @override
  void initState() {
    super.initState();
    tab = widget.initialTab.clamp(0, _tabs.length - 1);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _updatePresence();
      _markTabSeen(tab);
    });
  }

  void _updatePresence() {
    final p = _patient;
    if (p == null) return;
    final name = p.g('name').trim();
    appState.setCurrentPage(
      name.isEmpty ? 'Patient' : name,
      patientId: p.id,
    );
  }

  void _markTabSeen(int tabIndex) {
    final p = _patient;
    if (p == null) return;
    final keys = patientTabFieldKeys[tabIndex];
    if (keys != null && keys.isNotEmpty) {
      unawaited(appState.markKeysSeen(p.id, p.meta, keys));
    }
  }

  void _selectTab(int nextTab) {
    if (nextTab == tab) return;
    unawaited(patientStore.flushPatient(widget.patientId));
    setState(() => tab = nextTab);
    _markTabSeen(nextTab);
  }

  @override
  void dispose() {
    unawaited(patientStore.flushPatient(widget.patientId));
    appState.setCurrentPage('Patients (${appState.selectedDeptName})');
    super.dispose();
  }

  Future<void> _editInfo(Patient p) async {
    String selectedStatus = p.status;
    String selectedDept = p.deptId;
    final depts = appState.accessibleDepartments;

    await showDialog<void>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Patient information'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              DropdownButtonFormField<String>(
                initialValue: selectedStatus,
                decoration: const InputDecoration(labelText: 'Status'),
                items: const [
                  DropdownMenuItem(value: 'Stable', child: Text('Stable')),
                  DropdownMenuItem(value: 'Watch', child: Text('Watch')),
                  DropdownMenuItem(value: 'Critical', child: Text('Critical')),
                ],
                onChanged: (v) {
                  selectedStatus = v ?? 'Stable';
                  patientStore.updateField(p, 'status', selectedStatus,
                      immediate: true);
                },
              ),
              if (depts.length > 1) ...[
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: depts.any((x) => x.id == selectedDept)
                      ? selectedDept
                      : depts.first.id,
                  decoration: const InputDecoration(labelText: 'Department'),
                  items: [
                    for (final dept in depts)
                      DropdownMenuItem(value: dept.id, child: Text(dept.name)),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      selectedDept = v;
                      patientStore.updateField(p, 'deptId', v, immediate: true);
                    }
                  },
                ),
              ],
              const SizedBox(height: 10),
              _dialogField(p, 'name', 'Name'),
              _dialogField(p, 'mrn', 'MRN'),
              _dialogField(p, 'consultant', 'Consultant'),
              _dialogField(p, 'sex', 'Sex'),
              _dialogField(p, 'ga', 'GA', hint: 'e.g. 33 wk'),
              _dialogDateField(p, 'birth_date', 'Birth Date'),
              _dialogDateField(p, 'admission_date', 'Admission Date'),
              _dialogField(p, 'age', 'Age', hint: 'e.g. 9d 15h'),
              _dialogField(p, 'weight', 'Weight', hint: 'e.g. 1230 g'),
              _dialogField(p, 'dx', 'Diagnosis', lines: 2),
            ]),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Done'),
          ),
        ],
      ),
    );
    await patientStore.flushPatient(p.id);
    _updatePresence();
  }

  Widget _dialogDateField(Patient p, String key, String label) {
    final ctrl = TextEditingController(text: p.g(key));
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DatePickerTextField(
        controller: ctrl,
        label: label,
        hint: 'DD/MM/YYYY',
        onPicked: () =>
            patientStore.updateField(p, key, ctrl.text.trim(), immediate: true),
      ),
    );
  }

  Widget _dialogField(
    Patient p,
    String key,
    String label, {
    int lines = 1,
    String? hint,
  }) =>
      SyncedTextField(
        key: ValueKey('dlg_${p.id}_$key'),
        value: p.g(key),
        label: label,
        lines: lines,
        hint: hint,
        onChanged: (v) =>
            patientStore.updateField(p, key, v, immediate: false),
        onFocusLost: () => patientStore.flushPatient(p.id),
      );

  Widget _saveStatusBadge() {
    return switch (patientStore.saveStatus) {
      SaveStatus.saving => const Padding(
          padding: EdgeInsets.symmetric(horizontal: 6),
          child: StatusChip('Saving...', MC.blue, icon: Icons.sync),
        ),
      SaveStatus.saved => const Padding(
          padding: EdgeInsets.symmetric(horizontal: 6),
          child: StatusChip(
            'Saved',
            Color(0xFF1FA37A),
            icon: Icons.cloud_done_outlined,
          ),
        ),
      SaveStatus.error => InkWell(
          onTap: () => patientStore.flushPatient(widget.patientId),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 6),
            child: StatusChip(
              'Retry save',
              Color(0xFFD64545),
              icon: Icons.cloud_off,
            ),
          ),
        ),
      SaveStatus.idle => const SizedBox.shrink(),
    };
  }

  void _showQuickJumpSheet(Patient p) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Jump to Section',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: MC.headingOf(ctx),
                ),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: GridView.builder(
                  shrinkWrap: true,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 1.25,
                  ),
                  itemCount: _tabs.length,
                  itemBuilder: (_, i) {
                    final keys = patientTabFieldKeys[i] ?? const [];
                    final hasUnread =
                        appState.hasUnreadInKeys(p.id, p.meta, keys);
                    final isSelected = tab == i;
                    return InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        Navigator.pop(ctx);
                        _selectTab(i);
                      },
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? _tabs[i].$3.withValues(alpha: 0.16)
                              : MC.surfaceOf(ctx),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSelected
                                ? _tabs[i].$3
                                : MC.borderOf(ctx),
                            width: isSelected ? 1.8 : 1,
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Stack(
                              clipBehavior: Clip.none,
                              children: [
                                CircleAvatar(
                                  radius: 17,
                                  backgroundColor: _tabs[i].$3,
                                  child: Icon(
                                    _tabs[i].$2,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                ),
                                if (hasUnread)
                                  Positioned(
                                    right: -2,
                                    top: -2,
                                    child: Container(
                                      width: 10,
                                      height: 10,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF7B5CF0),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: Colors.white,
                                          width: 1.5,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            Text(
                              _tabs[i].$1,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _iconBar(Patient p) => Card(
        child: Row(children: [
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: IconButton(
              tooltip: 'Quick jump to all sections',
              onPressed: () => _showQuickJumpSheet(p),
              icon: Icon(Icons.apps_rounded, color: MC.accentOf(context)),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Row(children: [
                for (var i = 0; i < _tabs.length; i++)
                  Builder(builder: (_) {
                    final keys = patientTabFieldKeys[i] ?? const [];
                    final hasUnread =
                        appState.hasUnreadInKeys(p.id, p.meta, keys);
                    return InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => _selectTab(i),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 6),
                        child: Column(children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Container(
                                width: 46,
                                height: 46,
                                decoration: BoxDecoration(
                                  color: _tabs[i].$3,
                                  borderRadius: BorderRadius.circular(14),
                                  border: tab == i
                                      ? Border.all(
                                          color: MC.headingOf(context),
                                          width: 2.5,
                                        )
                                      : null,
                                ),
                                child: Icon(_tabs[i].$2, color: Colors.white),
                              ),
                              if (hasUnread)
                                Positioned(
                                  right: -2,
                                  top: -2,
                                  child: Container(
                                    width: 11,
                                    height: 11,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF7B5CF0),
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.white,
                                        width: 1.5,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _tabs[i].$1,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight:
                                  tab == i ? FontWeight.w700 : FontWeight.w500,
                              color: tab == i
                                  ? MC.headingOf(context)
                                  : MC.mutedOf(context),
                            ),
                          ),
                        ]),
                      ),
                    );
                  }),
              ]),
            ),
          ),
        ]),
      );

  Widget _info(String label, String value) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label,
            style: TextStyle(color: MC.mutedOf(context), fontSize: 11)),
        Text(
          value.isEmpty ? '-' : value,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
      ]);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _combined,
      builder: (context, _) {
        final p = _patient;
        if (p == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Patient')),
            body: const Center(
              child: Text('This patient record is no longer available.'),
            ),
          );
        }

        final st = p.status;
        final colleagues = appState.usersOnPatient(p.id, excludeSelf: true);
        final canEdit = appState.canEditPatients;
        final canArchive = appState.canArchivePatients;
        final canDelete = appState.canDeletePatients;
        final unreadCount = appState.unreadCountForPatient(p);
        final unreadEditors = appState.unreadEditorsForPatient(p);
        final ageSummary = computeNeonatalAge(p);
        final clinicalFlags = patientClinicalAlerts(p);

        return Scaffold(
          appBar: AppBar(
            title: Text(p.g('name')),
            actions: [
              Center(child: _saveStatusBadge()),
              IconButton(
                tooltip: 'Copy ISBAR summary',
                icon: const Icon(Icons.copy_all_outlined),
                onPressed: () async {
                  final text = IsbarDraft.fromPatient(
                    p,
                    departmentName: appState.departmentName(p.deptId),
                  ).toPlainText(handedBy: appState.currentUserName);
                  await Clipboard.setData(ClipboardData(text: text));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('ISBAR summary copied to clipboard'),
                      ),
                    );
                  }
                },
              ),
              IconButton(
                tooltip: 'Audit trail',
                icon: const Icon(Icons.history_edu_outlined),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PatientAuditLogPage(
                      patientId: p.id,
                      patientName: p.g('name'),
                    ),
                  ),
                ),
              ),
              if (canEdit)
                IconButton(
                  tooltip: 'Edit info',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _editInfo(p),
                ),
              if (canArchive || canDelete)
                PopupMenuButton<String>(
                  onSelected: (v) async {
                    final nav = Navigator.of(context);
                    if (v == 'archive') {
                      patientStore.updateField(
                        p,
                        'archived',
                        p.isArchived ? '' : '1',
                        immediate: true,
                      );
                      await patientStore.flushPatient(p.id);
                      if (nav.mounted) nav.pop();
                    } else if (v == 'delete') {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (c) => AlertDialog(
                          title: Text('Delete ${p.g('name')}?'),
                          content: const Text(
                            'This deletes the patient record. Deletion is recorded in the clinical audit trail.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(c, false),
                              child: const Text('Cancel'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(c, true),
                              child: const Text('Delete'),
                            ),
                          ],
                        ),
                      );
                      if (ok == true) {
                        await patientStore.remove(p);
                        if (nav.mounted) nav.pop();
                      }
                    }
                  },
                  itemBuilder: (c) => [
                    if (canArchive)
                      PopupMenuItem(
                        value: 'archive',
                        child: Text(p.isArchived ? 'Restore' : 'Archive'),
                      ),
                    if (canDelete)
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('Delete'),
                      ),
                  ],
                ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (!canEdit)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: MC.surfaceOf(context),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: MC.borderOf(context)),
                  ),
                  child: Row(children: [
                    Icon(Icons.lock_outline,
                        size: 16, color: MC.headingOf(context)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Read-only mode (Viewer). Editing is disabled for your role.',
                        style: TextStyle(
                            fontSize: 12, color: MC.headingOf(context)),
                      ),
                    ),
                  ]),
                ),
              if (colleagues.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1FA37A).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: const Color(0xFF1FA37A).withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(children: [
                    const Icon(Icons.visibility_outlined,
                        size: 16, color: Color(0xFF1FA37A)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Also viewing: ${colleagues.map((u) => u.name).join(', ')}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF1FA37A),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ]),
                ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        CircleAvatar(
                          radius: 22,
                          backgroundColor: MC.blue.withValues(alpha: 0.1),
                          child: const Icon(Icons.child_care, color: MC.blue),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            '${p.g('name')}\nMRN ${p.g('mrn')} · ${appState.departmentName(p.deptId)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        StatusChip(st, statusColor(st)),
                      ]),
                      const SizedBox(height: 14),
                      Wrap(spacing: 24, runSpacing: 10, children: [
                        _info('Sex', p.g('sex')),
                        _info('GA', p.g('ga')),
                        if (ageSummary != null)
                          _info('PMA', ageSummary.pmaFormatted),
                        if (ageSummary?.correctedFormatted != null)
                          _info('Corrected', ageSummary!.correctedFormatted!),
                        _info('Birth Date', p.g('birth_date')),
                        _info('Admission Date', p.g('admission_date')),
                        _info('Age', p.g('age')),
                        _info('Weight', p.g('weight')),
                        _info('Consultant', p.g('consultant')),
                      ]),
                      if (p.g('dx').isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(p.g('dx'), style: const TextStyle(color: MC.blue)),
                      ],
                      if (clinicalFlags.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        InkWell(
                          onTap: () => _selectTab(3),
                          borderRadius: BorderRadius.circular(8),
                          child: Wrap(spacing: 6, runSpacing: 6, children: [
                            for (final f in clinicalFlags)
                              Tooltip(
                                message: 'Ref: ${f.referenceHint}',
                                child: StatusChip(
                                  f.displayText,
                                  f.severity.isCritical
                                      ? const Color(0xFFD64545)
                                      : const Color(0xFFE8A317),
                                  icon: f.severity.isCritical
                                      ? Icons.priority_high_rounded
                                      : Icons.warning_amber_rounded,
                                ),
                              ),
                          ]),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (unreadCount > 0) ...[
                const SizedBox(height: 10),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF7B5CF0).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: const Color(0xFF7B5CF0).withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(children: [
                    const Icon(Icons.mark_chat_unread_outlined,
                        size: 16, color: Color(0xFF7B5CF0)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '$unreadCount unread update(s)${unreadEditors.isNotEmpty ? ' by ${unreadEditors.join(', ')}' : ''}',
                        style: TextStyle(
                          fontSize: 12,
                          color: MC.isDark(context)
                              ? const Color(0xFFC4B5FD)
                              : const Color(0xFF5B21B6),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => appState.markAllPatientKeysSeen(p),
                      child: const Text('Mark all read'),
                    ),
                  ]),
                ),
              ],
              const SizedBox(height: 12),
              _iconBar(p),
              const SizedBox(height: 12),
              PatientTabBody(
                patient: p,
                tab: tab,
                readOnly: !canEdit,
                onOpenTab: _selectTab,
              ),
              const SizedBox(height: 30),
            ],
          ),
        );
      },
    );
  }
}
