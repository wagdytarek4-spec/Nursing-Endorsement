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
import 'widgets/patient_share.dart';
import 'widgets/patient_tabs.dart';

const _tabs = [
  ('Summary', Icons.grid_view_rounded, Color(0xFF10B981)),
  ('History', Icons.history, Color(0xFF7C3AED)),
  ('Rounds', Icons.medical_services_outlined, Color(0xFF2563EB)),
  ('Labs', Icons.science_outlined, Color(0xFFE11D48)),
  ('Imaging', Icons.image_outlined, Color(0xFF0EA5E9)),
  ('Culture', Icons.biotech, Color(0xFF9333EA)),
  ('Blood Products', Icons.bloodtype, Color(0xFFDC2626)),
  ('Timeline', Icons.timeline, Color(0xFF475569)),
  ('Rx', Icons.medication_outlined, Color(0xFF16A34A)),
  ('Ventilation', Icons.air, Color(0xFF0891B2)),
  ('Connection', Icons.cable, Color(0xFF64748B)),
  ('Feeding', Icons.local_drink_outlined, Color(0xFFEA580C)),
  ('Event', Icons.event_note, Color(0xFFDB2777)),
  ('Follow Up', Icons.assignment_turned_in_outlined, Color(0xFF0D9488)),
  ('ISBAR Shift', Icons.swap_horiz_rounded, Color(0xFF0284C7)),
  ('Calc & I/O', Icons.calculate_outlined, Color(0xFF4F46E5)),
  ('Export & Print', Icons.description_outlined, Color(0xFF1D4ED8)),
  ('To Do', Icons.checklist_rounded, Color(0xFF7C3AED)),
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
  bool _editTabsMode = false;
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
              _dialogField(p, 'bed', 'Bed Number', hint: 'e.g. 10'),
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

  Future<void> _renameTabDialog(int index) async {
    final current = appState.tabLabel(index, _tabs[index].$1);
    final ctrl = TextEditingController(text: current);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Rename section icon'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'Icon name',
            hintText: _tabs[index].$1,
          ),
          onSubmitted: (_) => Navigator.pop(d, true),
        ),
        actions: [
          TextButton(
            onPressed: () {
              ctrl.clear();
              Navigator.pop(d, true);
            },
            child: const Text('Reset'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await appState.renameTab(index, ctrl.text);
    }
    ctrl.dispose();
  }

  void _showQuickJumpSheet(Patient p) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => ListenableBuilder(
        listenable: appState,
        builder: (ctx, _) {
          final visible = [
            for (var idx = 0; idx < _tabs.length; idx++)
              if (!appState.isTabHidden(idx)) idx,
          ];
          final hidden = [
            for (var idx = 0; idx < _tabs.length; idx++)
              if (appState.isTabHidden(idx)) idx,
          ];
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Expanded(
                      child: Text(
                        'Jump to Section',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: MC.headingOf(ctx),
                        ),
                      ),
                    ),
                    if (appState.canEditPatients &&
                        (hidden.isNotEmpty ||
                            appState.tabLabelOverrides.isNotEmpty))
                      TextButton.icon(
                        onPressed: () => appState.resetTabCustomization(),
                        icon: const Icon(Icons.restore, size: 16),
                        label: const Text('Restore all'),
                      ),
                  ]),
                  const SizedBox(height: 12),
                  Flexible(
                    child: GridView.builder(
                      shrinkWrap: true,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        childAspectRatio: 1.08,
                      ),
                      itemCount: visible.length,
                      itemBuilder: (_, gridIdx) {
                        final i = visible[gridIdx];
                        final keys = patientTabFieldKeys[i] ?? const [];
                        final hasUnread =
                            appState.hasUnreadInKeys(p.id, p.meta, keys);
                        final isSelected = tab == i;
                        final label = appState.tabLabel(i, _tabs[i].$1);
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
                                      radius: 16,
                                      backgroundColor: _tabs[i].$3,
                                      child: Icon(
                                        _tabs[i].$2,
                                        color: Colors.white,
                                        size: 17,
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
                                const SizedBox(height: 4),
                                Text(
                                  label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: isSelected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                                if (appState.canEditPatients)
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      InkWell(
                                        onTap: () => _renameTabDialog(i),
                                        child: Padding(
                                          padding: const EdgeInsets.all(2),
                                          child: Icon(
                                            Icons.edit_outlined,
                                            size: 14,
                                            color: MC.mutedOf(ctx),
                                          ),
                                        ),
                                      ),
                                      if (i != 0)
                                        InkWell(
                                          onTap: () {
                                            appState.setTabHidden(i, true);
                                            if (tab == i) _selectTab(0);
                                          },
                                          child: const Padding(
                                            padding: EdgeInsets.all(2),
                                            child: Icon(
                                              Icons.delete_outline,
                                              size: 14,
                                              color: Colors.red,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  if (hidden.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Hidden icons (tap to restore):',
                      style: TextStyle(
                          fontSize: 11.5, color: MC.mutedOf(ctx)),
                    ),
                    const SizedBox(height: 6),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final hIdx in hidden)
                        ActionChip(
                          avatar: const Icon(Icons.visibility, size: 15),
                          label: Text(appState.tabLabel(hIdx, _tabs[hIdx].$1)),
                          onPressed: () => appState.setTabHidden(hIdx, false),
                        ),
                    ]),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _iconBar(Patient p) {
    final visibleTabs = [
      for (var i = 0; i < _tabs.length; i++)
        if (!appState.isTabHidden(i)) i,
    ];
    final canCustomize = appState.canEditPatients;
    return Card(
      child: Row(children: [
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
              tooltip: 'Quick jump / Manage icons',
              onPressed: () => _showQuickJumpSheet(p),
              icon: Icon(Icons.apps_rounded, color: MC.accentOf(context)),
            ),
            if (canCustomize)
              IconButton(
                tooltip: _editTabsMode ? 'Done editing icons' : 'Edit/remove icons',
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() => _editTabsMode = !_editTabsMode),
                icon: Icon(
                  _editTabsMode ? Icons.check_circle : Icons.edit_outlined,
                  size: 18,
                  color: _editTabsMode ? const Color(0xFF1FA37A) : MC.mutedOf(context),
                ),
              ),
          ]),
        ),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Row(children: [
              for (final i in visibleTabs)
                Builder(builder: (_) {
                  final keys = patientTabFieldKeys[i] ?? const [];
                  final hasUnread =
                      appState.hasUnreadInKeys(p.id, p.meta, keys);
                  final label = appState.tabLabel(i, _tabs[i].$1);
                              final pendingTodos = i == 17
                                  ? p
                                      .records('todos')
                                      .where((t) => t['done'] != true)
                                      .length
                                  : 0;
                              return InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: _editTabsMode
                                    ? () => _renameTabDialog(i)
                                    : () => _selectTab(i),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 6),
                                  child: Column(children: [
                                    Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        Container(
                                          width: 48,
                                          height: 48,
                                          decoration: BoxDecoration(
                                            gradient: LinearGradient(
                                              colors: [
                                                Color.lerp(_tabs[i].$3,
                                                    Colors.white, 0.22)!,
                                                _tabs[i].$3,
                                              ],
                                              begin: Alignment.topLeft,
                                              end: Alignment.bottomRight,
                                            ),
                                            borderRadius:
                                                BorderRadius.circular(15),
                                            boxShadow: [
                                              BoxShadow(
                                                color: _tabs[i]
                                                    .$3
                                                    .withValues(alpha: 0.30),
                                                blurRadius: 7,
                                                offset: const Offset(0, 3),
                                              ),
                                            ],
                                            border: tab == i
                                                ? Border.all(
                                                    color:
                                                        MC.headingOf(context),
                                                    width: 2.5,
                                                  )
                                                : null,
                                          ),
                                          child: Icon(_tabs[i].$2,
                                              color: Colors.white),
                                        ),
                                        if (pendingTodos > 0 && !_editTabsMode)
                                          Positioned(
                                            right: -5,
                                            top: -5,
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 5,
                                                      vertical: 1.5),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFDC2626),
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                border: Border.all(
                                                  color: Colors.white,
                                                  width: 1.5,
                                                ),
                                              ),
                                              child: Text(
                                                '$pendingTodos',
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ),
                                          )
                                        else if (hasUnread && !_editTabsMode)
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
                            if (_editTabsMode)
                              Positioned(
                                left: -6,
                                top: -6,
                                child: InkWell(
                                  onTap: () => _renameTabDialog(i),
                                  child: const CircleAvatar(
                                    radius: 10,
                                    backgroundColor: MC.blue,
                                    child: Icon(Icons.edit,
                                        size: 11, color: Colors.white),
                                  ),
                                ),
                              ),
                            if (_editTabsMode && i != 0)
                              Positioned(
                                right: -6,
                                top: -6,
                                child: InkWell(
                                  onTap: () {
                                    appState.setTabHidden(i, true);
                                    if (tab == i) _selectTab(0);
                                  },
                                  child: const CircleAvatar(
                                    radius: 10,
                                    backgroundColor: Colors.red,
                                    child: Icon(Icons.close,
                                        size: 11, color: Colors.white),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          label,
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
              if (canCustomize && appState.hiddenTabIndices.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: ActionChip(
                    avatar: const Icon(Icons.restore, size: 15),
                    label: Text('Restore (${appState.hiddenTabIndices.length})'),
                    onPressed: () => appState.resetTabCustomization(),
                  ),
                ),
            ]),
          ),
        ),
      ]),
    );
  }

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
                tooltip: 'Share on WhatsApp',
                icon: const Icon(Icons.chat_rounded, color: Color(0xFF16A34A)),
                onPressed: () {
                  final opened = sharePatientOnWhatsApp(p);
                  if (!opened) {
                    Clipboard.setData(
                      ClipboardData(text: buildPatientShareSummary(p)),
                    );
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content:
                            Text('Endorsement summary copied to clipboard'),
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
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: MC.softAccentOf(context),
                            shape: BoxShape.circle,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'Bed',
                                style: TextStyle(
                                  fontSize: 9.5,
                                  color: MC.accentOf(context),
                                ),
                              ),
                              Text(
                                p.g('bed').trim().isEmpty ? '—' : p.g('bed').trim(),
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: MC.headingOf(context),
                                  height: 1.05,
                                ),
                              ),
                            ],
                          ),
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
