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
import '../ai/ai_assistant_sheet.dart';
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
  ('Meds', Icons.medication_outlined, Color(0xFF16A34A)),
  ('Ventilation', Icons.air, Color(0xFF0891B2)),
  ('Connection', Icons.cable, Color(0xFF64748B)),
  ('Feeding', Icons.local_drink_outlined, Color(0xFFEA580C)),
  ('Event', Icons.event_note, Color(0xFFDB2777)),
  ('Follow Up', Icons.assignment_turned_in_outlined, Color(0xFF0D9488)),
  ('Handover', Icons.swap_horiz_rounded, Color(0xFFEA580C)),
  ('Calc & I/O', Icons.calculate_outlined, Color(0xFF4F46E5)),
  ('Report', Icons.description_outlined, Color(0xFF0D9488)),
  ('To Do', Icons.medical_services_rounded, Color(0xFF2563EB)),
  ('AI Guide', Icons.auto_awesome_rounded, Color(0xFF9333EA)),
];

/// Consolidated main icon bar order including AI Guide, Ventilation, Connection, Feeding, and Event.
const _primaryTabOrder = [0, 18, 1, 17, 3, 4, 8, 9, 10, 11, 12, 15, 16];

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
  bool _headerExpanded = true;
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
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: const [
                  '',
                  'A+',
                  'A-',
                  'B+',
                  'B-',
                  'AB+',
                  'AB-',
                  'O+',
                  'O-',
                ].contains(p.g('abo'))
                    ? p.g('abo')
                    : '',
                decoration: const InputDecoration(labelText: 'ABO / Blood Group'),
                items: const ['', 'A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-']
                    .map(
                      (g) => DropdownMenuItem(
                        value: g,
                        child: Text(g.isEmpty ? 'Not recorded' : g),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  patientStore.updateField(p, 'abo', v ?? '', immediate: true);
                },
              ),
              const SizedBox(height: 10),
              _dialogField(p, 'ga', 'GA', hint: 'e.g. 33 wk'),
              _dialogDateField(p, 'birth_date', 'Birth Date & Time'),
              _dialogDateField(p, 'admission_date', 'Admission Date & Time'),
              _dialogField(p, 'age', 'Age', hint: 'e.g. 9d 15h'),
              _dialogField(p, 'weight', 'Current Weight', hint: 'e.g. 1230 g'),
              _dialogField(p, 'birth_weight', 'Birth Weight', hint: 'e.g. 1100 g'),
              _dialogDiagnosisPicker(p),
            ]),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Save Changes'),
          ),
        ],
      ),
    );
    await patientStore.flushPatient(p.id);
    _updatePresence();
  }

  static const _commonDiagnoses = [
    'RD IV (Respiratory Distress Gr. IV)',
    'RD III (Respiratory Distress Gr. III)',
    'RD II (Respiratory Distress Gr. II)',
    'RD I (Respiratory Distress Gr. I)',
    'RDS (Respiratory Distress Syndrome)',
    'Prematurity / VLBW',
    'Neonatal Sepsis',
    'Neonatal Jaundice / Hyperbilirubinemia',
    'TTN (Transient Tachypnea of Newborn)',
    'MAS (Meconium Aspiration Syndrome)',
    'PPHN (Persistent Pulmonary Hypertension)',
    'NEC (Necrotizing Enterocolitis)',
  ];

  Widget _dialogDiagnosisPicker(Patient p) {
    final ctrl = TextEditingController(text: p.g('dx'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: ctrl,
          minLines: 1,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: 'Primary Diagnosis',
            hintText: 'Type or choose from list...',
            suffixIcon: PopupMenuButton<String>(
              tooltip: 'Common NICU diagnoses',
              icon: const Icon(Icons.arrow_drop_down_circle_outlined),
              onSelected: (dx) {
                ctrl.text = dx;
                patientStore.updateField(p, 'dx', dx, immediate: true);
              },
              itemBuilder: (_) => [
                for (final dx in _commonDiagnoses)
                  PopupMenuItem(
                    value: dx,
                    child: Text(dx, style: const TextStyle(fontSize: 12.5)),
                  ),
              ],
            ),
          ),
          onChanged: (v) => patientStore.updateField(p, 'dx', v),
        ),
        const SizedBox(height: 6),
        Wrap(spacing: 5, runSpacing: 4, children: [
          for (final dx in const [
            'RD IV',
            'RD III',
            'RDS',
            'Neonatal Sepsis',
            'Neonatal Jaundice',
            'TTN',
            'Prematurity / VLBW',
          ])
            ActionChip(
              label: Text(dx, style: const TextStyle(fontSize: 10.5)),
              onPressed: () {
                ctrl.text = dx;
                patientStore.updateField(p, 'dx', dx, immediate: true);
              },
            ),
        ]),
      ],
    );
  }

  Widget _dialogDateField(Patient p, String key, String label) {
    final ctrl = TextEditingController(text: p.g(key));
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DatePickerTextField(
        controller: ctrl,
        label: label,
        hint: 'YYYY-MM-DD HH:MM',
        includeTime: true,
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
        onChanged: (v) {
          patientStore.updateField(p, key, v, immediate: false);
          if (key == 'age') {
            final now = DateTime.now();
            final iso =
                '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
            patientStore.updateField(p, 'age_set_date', iso, immediate: false);
          }
        },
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
            for (final idx in _primaryTabOrder)
              if (!appState.isTabHidden(idx)) idx,
          ];
          final hidden = [
            for (final idx in _primaryTabOrder)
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
      for (final i in _primaryTabOrder)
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
                                        AnimatedContainer(
                                          duration:
                                              const Duration(milliseconds: 180),
                                          width: 50,
                                          height: 50,
                                          decoration: BoxDecoration(
                                            color: tab == i
                                                ? _tabs[i].$3
                                                : _tabs[i].$3.withValues(
                                                    alpha: MC.isDark(context)
                                                        ? 0.24
                                                        : 0.14,
                                                  ),
                                            borderRadius:
                                                BorderRadius.circular(16),
                                            boxShadow: tab == i
                                                ? [
                                                    BoxShadow(
                                                      color: _tabs[i]
                                                          .$3
                                                          .withValues(
                                                              alpha: 0.35),
                                                      blurRadius: 10,
                                                      offset:
                                                          const Offset(0, 4),
                                                    ),
                                                  ]
                                                : null,
                                            border: Border.all(
                                              color: tab == i
                                                  ? _tabs[i].$3
                                                  : _tabs[i].$3.withValues(
                                                      alpha: 0.22),
                                              width: tab == i ? 2.0 : 1.0,
                                            ),
                                          ),
                                          child: Icon(
                                            _tabs[i].$2,
                                            color: tab == i
                                                ? Colors.white
                                                : _tabs[i].$3,
                                            size: 24,
                                          ),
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

  Widget _miniBox(String label, Widget valueWidget, {double? width}) =>
      Container(
        width: width,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: MC.surfaceOf(context),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: MC.borderOf(context)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                color: MC.mutedOf(context),
                fontSize: 10.5,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 2),
            valueWidget,
          ],
        ),
      );

  Widget _miniTextBox(String label, String value) => _miniBox(
        label,
        Text(
          value.trim().isEmpty ? '—' : value.trim(),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 12.5,
            color: MC.textOf(context),
          ),
        ),
      );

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
          floatingActionButton: AiAssistantFab(focusPatient: p),
          appBar: AppBar(
            titleSpacing: 0,
            title: Text(
              p.g('name'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: MC.headingOf(context),
              ),
            ),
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
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top identity line: Bed box + Name + MRN pill
                  Row(children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: MC.surfaceOf(context),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: const Color(0xFF16A34A),
                          width: 1.5,
                        ),
                      ),
                      child: Text(
                        p.g('bed').trim().isEmpty
                            ? 'Bed —'
                            : 'Bed ${p.g('bed').trim()}',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          color: MC.textOf(context),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: MC.softAccentOf(context),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        appState.departmentName(p.deptId),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: MC.accentOf(context),
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (p.g('mrn').trim().isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: MC.softAccentOf(context),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          'MRN ${p.g('mrn')}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: MC.accentOf(context),
                          ),
                        ),
                      ),
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: _headerExpanded
                          ? 'Collapse patient summary'
                          : 'Expand patient summary',
                      visualDensity: VisualDensity.compact,
                      constraints:
                          const BoxConstraints(minWidth: 32, minHeight: 32),
                      padding: EdgeInsets.zero,
                      onPressed: () =>
                          setState(() => _headerExpanded = !_headerExpanded),
                      icon: Icon(
                        _headerExpanded
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        color: MC.accentOf(context),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 8),
                  Text(
                    p.g('name'),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                      height: 1.25,
                      color: MC.headingOf(context),
                    ),
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: _headerExpanded
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                  const SizedBox(height: 10),
                  // Compact 3-column mini-boxes grid (matching screenshot #5)
                  LayoutBuilder(builder: (context, constraints) {
                    final cols = constraints.maxWidth >= 600 ? 4 : 3;
                    final w = (constraints.maxWidth - 8 * (cols - 1)) / cols;
                    final inUnit = p.inUnitLabel();
                    final bw = p.g('birth_weight').trim();
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        SizedBox(width: w, child: _miniTextBox('Sex', p.g('sex'))),
                        SizedBox(
                          width: w,
                          child: _miniTextBox(
                            'ABO',
                            p.g('abo'),
                          ),
                        ),
                        SizedBox(width: w, child: _miniTextBox('GA', p.g('ga'))),
                        SizedBox(
                          width: w,
                          child: _miniTextBox(
                              'PMA', ageSummary?.pmaFormatted ?? '—'),
                        ),
                        SizedBox(width: w, child: _miniTextBox('Age', p.g('age'))),
                        SizedBox(
                          width: w,
                          child: _miniTextBox(
                            'In ${appState.departmentName(p.deptId)}',
                            inUnit.isEmpty ? '—' : inUnit,
                          ),
                        ),
                        SizedBox(
                          width: w,
                          child: _miniTextBox(
                            bw.isNotEmpty ? 'Wt · BW $bw' : 'Wt',
                            p.g('weight'),
                          ),
                        ),
                        SizedBox(
                          width: w,
                          child: _miniTextBox('DOB', p.g('birth_date')),
                        ),
                        SizedBox(
                          width: w,
                          child: _miniTextBox('DOA', p.g('admission_date')),
                        ),
                      ],
                    );
                  }),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _miniBox(
                        'Condition',
                        StatusChip(st, statusColor(st)),
                      ),
                      if (p.g('dx').trim().isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: _miniTextBox('Diagnosis', p.g('dx')),
                        ),
                      ],
                    ],
                  ),
                  if (p.g('consultant').trim().isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: _miniTextBox('Consultant', p.g('consultant')),
                    ),
                  ],
                            ],
                          )
                        : const SizedBox.shrink(),
                  ),
                  if (clinicalFlags.isNotEmpty) ...[
                    const SizedBox(height: 10),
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
                                  ? const Color(0xFFDC2626)
                                  : const Color(0xFFD97706),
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
              if (unreadCount > 0) ...[
                const SizedBox(height: 10),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: MC.softAccentOf(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: MC.accentOf(context).withValues(alpha: 0.30),
                    ),
                  ),
                  child: Row(children: [
                    Icon(Icons.mark_chat_unread_outlined,
                        size: 16, color: MC.accentOf(context)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '$unreadCount unread update(s)${unreadEditors.isNotEmpty ? ' by ${unreadEditors.join(', ')}' : ''}',
                        style: TextStyle(
                          fontSize: 12,
                          color: MC.headingOf(context),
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
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOutCubic,
                transitionBuilder: (child, anim) => FadeTransition(
                  opacity: anim,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 0.02),
                      end: Offset.zero,
                    ).animate(anim),
                    child: child,
                  ),
                ),
                child: KeyedSubtree(
                  key: ValueKey('tab_${p.id}_$tab'),
                  child: PatientTabBody(
                    patient: p,
                    tab: tab,
                    readOnly: !canEdit,
                    onOpenTab: _selectTab,
                  ),
                ),
              ),
              const SizedBox(height: 30),
            ],
          ),
        );
      },
    );
  }
}
