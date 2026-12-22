import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/clinical/clinical_alerts.dart';
import '../../../core/clinical/clinical_calculators.dart';
import '../../../core/theme/medicus_theme.dart';
import '../../../models/patient.dart';
import '../../../models/shift_handover.dart';
import '../../../state/app_state.dart';
import '../../../state/patient_store.dart';
import 'patient_detail_page.dart';
import 'todo_board_page.dart';
import 'widgets/patient_common.dart';
import 'widgets/patient_share.dart';

enum _PatientSort { consultant, acuity, updated, bed }

class PatientListPage extends StatefulWidget {
  const PatientListPage({super.key});

  @override
  State<PatientListPage> createState() => _PatientListPageState();
}

class _PatientListPageState extends State<PatientListPage> {
  String q = '';
  bool arch = false;
  bool _compactGrid = false;
  String? _statusFilter;
  bool _alertsOnly = false;
  _PatientSort _sort = _PatientSort.consultant;
  late final Listenable _combined = Listenable.merge([patientStore, appState]);

  @override
  void initState() {
    super.initState();
    if (!patientStore.loaded) patientStore.load();
  }

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  Future<void> _newCase() async {
    final name = TextEditingController();
    final bed = TextEditingController();
    final mrn = TextEditingController();
    final doc = TextEditingController();
    final ga = TextEditingController();
    final weight = TextEditingController();
    final birthDate = TextEditingController();
    String status = 'Stable';
    final deptName = appState.selectedDeptName;
    final isNicu = appState.selectedDeptId == AppState.defaultDeptId;

    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('New case · $deptName'),
        content: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: name,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: isNicu ? 'Baby name *' : 'Patient name *',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: bed,
                    decoration: const InputDecoration(
                      labelText: 'Bed',
                      hintText: 'e.g. 10',
                    ),
                  ),
                ),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: mrn,
                    decoration: const InputDecoration(labelText: 'MRN'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: status,
                    decoration: const InputDecoration(labelText: 'Status'),
                    items: const [
                      DropdownMenuItem(value: 'Stable', child: Text('Stable')),
                      DropdownMenuItem(value: 'Watch', child: Text('Watch')),
                      DropdownMenuItem(
                          value: 'Critical', child: Text('Critical')),
                    ],
                    onChanged: (v) => status = v ?? 'Stable',
                  ),
                ),
              ]),
              const SizedBox(height: 10),
              TextField(
                controller: doc,
                decoration:
                    const InputDecoration(labelText: 'Consultant (under whom)'),
              ),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: ga,
                    decoration: const InputDecoration(
                        labelText: 'GA', hintText: 'e.g. 33+2'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: weight,
                    decoration: const InputDecoration(
                        labelText: 'Weight', hintText: 'e.g. 1450 g'),
                  ),
                ),
              ]),
              const SizedBox(height: 10),
              DatePickerTextField(
                controller: birthDate,
                label: 'Birth Date (DD/MM/YYYY)',
                hint: 'DD/MM/YYYY',
              ),
            ]),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Add'),
          ),
        ],
      ),
    );

    final nameVal = name.text.trim();
    final bedVal = bed.text.trim();
    final mrnVal = mrn.text.trim();
    final docVal = doc.text.trim();
    final gaVal = ga.text.trim();
    final weightVal = weight.text.trim();
    final birthVal = birthDate.text.trim();
    name.dispose();
    bed.dispose();
    mrn.dispose();
    doc.dispose();
    ga.dispose();
    weight.dispose();
    birthDate.dispose();

    if (ok == true && nameVal.isNotEmpty) {
      await patientStore.add({
        'name': nameVal,
        if (bedVal.isNotEmpty) 'bed': bedVal,
        'mrn': mrnVal,
        'consultant': docVal,
        'status': status,
        if (gaVal.isNotEmpty) 'ga': gaVal,
        if (weightVal.isNotEmpty) 'weight': weightVal,
        if (birthVal.isNotEmpty) 'birth_date': birthVal,
        'deptId': appState.selectedDeptId,
      });
    }
  }

  Widget _kpiPill({
    required String label,
    required int count,
    required Color color,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: color.withValues(alpha: selected ? 0.22 : 0.10),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: color.withValues(alpha: selected ? 0.9 : 0.28),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(
            '$count',
            style: TextStyle(
              color: color,
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ]),
      ),
    );
  }

  Widget _todoBanner({
    required String deptId,
    required String deptName,
    required int pendingTodos,
    required int babiesWithTodos,
    required String unitWord,
  }) {
    final muted = MC.mutedOf(context);
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ToDoBoardPage(deptId: deptId, deptName: deptName),
        ),
      ),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF9368F7), Color(0xFF6D28D9)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(13),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF6D28D9).withValues(alpha: 0.28),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: const Icon(
                Icons.checklist_rounded,
                color: Colors.white,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'To Do',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: MC.textOf(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    pendingTodos > 0
                        ? '$pendingTodos pending · $babiesWithTodos $unitWord'
                        : 'All caught up · tap to view',
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
              decoration: BoxDecoration(
                color: pendingTodos > 0
                    ? MC.violet
                    : const Color(0xFF16A34A).withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                '$pendingTodos',
                style: TextStyle(
                  color: pendingTodos > 0
                      ? Colors.white
                      : const Color(0xFF16A34A),
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Icon(Icons.chevron_right_rounded, color: muted),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _combined,
      builder: (context, _) {
        final deptId = appState.selectedDeptId;
        final deptName = appState.selectedDeptName;
        final isNicu = deptId == AppState.defaultDeptId;
        final noDeptAssigned =
            !appState.allDeptsAccess && appState.accessibleDepartments.isEmpty;

        final deptPatients = patientStore.forDepartment(deptId);
        final activePatients = deptPatients.where((p) => !p.isArchived).toList();
        final activeN = activePatients.length;
        final archN = deptPatients.length - activeN;

        final criticalN =
            activePatients.where((p) => p.status == 'Critical').length;
        final watchN = activePatients.where((p) => p.status == 'Watch').length;
        final stableN = activePatients
            .where((p) => p.status != 'Critical' && p.status != 'Watch')
            .length;
        final alertCasesN = activePatients
            .where((p) => patientClinicalAlerts(p).isNotEmpty)
            .length;

        var pendingTodosTotal = 0;
        var babiesWithTodos = 0;
        for (final p in activePatients) {
          final cnt = p.records('todos').where((t) => t['done'] != true).length;
          if (cnt > 0) {
            pendingTodosTotal += cnt;
            babiesWithTodos++;
          }
        }

        final list = deptPatients
            .where((p) => p.isArchived == arch)
            .where((p) => _statusFilter == null || p.status == _statusFilter)
            .where((p) => !_alertsOnly || patientClinicalAlerts(p).isNotEmpty)
            .where((p) =>
                '${p.g('name')} ${p.g('bed')} ${p.g('mrn')} ${p.g('consultant')} ${p.g('dx')}'
                    .toLowerCase()
                    .contains(q))
            .toList();

        const acuityRank = {'Critical': 0, 'Watch': 1, 'Stable': 2};
        if (_sort == _PatientSort.acuity) {
          list.sort((a, b) {
            final c = (acuityRank[a.status] ?? 2)
                .compareTo(acuityRank[b.status] ?? 2);
            return c != 0
                ? c
                : a.g('name').toLowerCase().compareTo(b.g('name').toLowerCase());
          });
        } else if (_sort == _PatientSort.updated) {
          list.sort((a, b) {
            final ta = int.tryParse(a.g('updated')) ?? 0;
            final tb = int.tryParse(b.g('updated')) ?? 0;
            return tb.compareTo(ta);
          });
        } else if (_sort == _PatientSort.bed) {
          list.sort((a, b) {
            final ba = int.tryParse(a.g('bed').trim()) ?? 9999;
            final bb = int.tryParse(b.g('bed').trim()) ?? 9999;
            if (ba != bb) return ba.compareTo(bb);
            return a.g('bed').compareTo(b.g('bed'));
          });
        }

        final groups = <String, List<Patient>>{};
        if (_sort == _PatientSort.consultant) {
          for (final p in list) {
            final k =
                p.g('consultant').isEmpty ? 'Unassigned' : p.g('consultant');
            groups.putIfAbsent(k, () => []).add(p);
          }
        }

        final unitWord = isNicu ? 'babies' : 'patients';
        final headingColor = MC.headingOf(context);
        final accent = MC.accentOf(context);
        final mutedColor = MC.mutedOf(context);
        final isDark = MC.isDark(context);

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (appState.isReadOnly)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: MC.surfaceOf(context),
                  border: Border.all(color: MC.borderOf(context)),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(children: [
                  Icon(Icons.visibility_outlined,
                      size: 16, color: headingColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Read-only access (Viewer role). Contact an admin to request edit permissions.',
                      style: TextStyle(fontSize: 12, color: headingColor),
                    ),
                  ),
                ]),
              ),
            if (patientStore.lastError != null)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFDC2626).withValues(alpha: 0.12),
                  border: Border.all(
                      color: const Color(0xFFDC2626).withValues(alpha: 0.45)),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(children: [
                  const Icon(Icons.cloud_off, color: Color(0xFFDC2626)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      patientStore.lastError!,
                      style: const TextStyle(color: Color(0xFFDC2626)),
                    ),
                  ),
                ]),
              ),

            // ---- Greeting Header (matching screenshot) ----
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_greeting()}, ${appState.currentUserName}',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                      const SizedBox(height: 2),
                      RichText(
                        text: TextSpan(
                          style: TextStyle(
                            fontSize: 22,
                            color: MC.textOf(context),
                          ),
                          children: [
                            TextSpan(
                              text: '$activeN $unitWord ',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800),
                            ),
                            TextSpan(
                              text: 'in $deptName',
                              style: TextStyle(
                                fontWeight: FontWeight.w400,
                                color: mutedColor,
                                fontSize: 19,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (activeN > 0)
                  Tooltip(
                    message: 'Copy Shift SBAR',
                    child: IconButton.filledTonal(
                      onPressed: () async {
                        final brief = buildDepartmentShiftBrief(
                          patients: activePatients,
                          departmentName: deptName,
                          chargeNurse: appState.currentUserName,
                        );
                        await Clipboard.setData(ClipboardData(text: brief));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Copied ISBAR shift brief for ${activePatients.length} active case(s)',
                              ),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.copy_all_outlined, size: 19),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF251E3F)
                    : const Color(0xFFE7E0FB),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: MC.accentOf(context).withValues(alpha: 0.16),
                ),
              ),
              child: Text(
                'Have a smooth shift, ${appState.currentUserName}. Stay hydrated and double-check critical alerts.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: isDark
                      ? const Color(0xFFD6CEFA)
                      : const Color(0xFF4C1D95),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),

            // ---- Aggregated To Do Banner Card ----
            const SizedBox(height: 12),
            _todoBanner(
              deptId: deptId,
              deptName: deptName,
              pendingTodos: pendingTodosTotal,
              babiesWithTodos: babiesWithTodos,
              unitWord: unitWord,
            ),

            // ---- Search + New case pill row ----
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: TextField(
                  onChanged: (v) => setState(() => q = v.trim().toLowerCase()),
                  decoration: InputDecoration(
                    hintText: 'Search name, bed, MRN',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(26),
                      borderSide: BorderSide(color: MC.borderOf(context)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(26),
                      borderSide: BorderSide(color: MC.borderOf(context)),
                    ),
                  ),
                ),
              ),
              if (appState.canEditPatients && !noDeptAssigned) ...[
                const SizedBox(width: 10),
                FilledButton.icon(
                  onPressed: _newCase,
                  style: FilledButton.styleFrom(
                    backgroundColor: MC.violet,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(26),
                    ),
                  ),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text(
                    'New case',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ]),

            // ---- Active/Archived pill + View Toggle + Sort Dropdown ----
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: MC.surfaceOf(context),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: MC.borderOf(context)),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    _PillTab(
                      label: 'Active $activeN',
                      selected: !arch,
                      onTap: () => setState(() => arch = false),
                    ),
                    _PillTab(
                      label: 'Archived $archN',
                      selected: arch,
                      onTap: () => setState(() {
                        arch = true;
                        _statusFilter = null;
                        _alertsOnly = false;
                      }),
                    ),
                  ]),
                ),
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: MC.surfaceOf(context),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: MC.borderOf(context)),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => setState(() => _compactGrid = false),
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: !_compactGrid
                              ? MC.violet
                              : Colors.transparent,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.view_agenda_outlined,
                          size: 16,
                          color: !_compactGrid ? Colors.white : mutedColor,
                        ),
                      ),
                    ),
                    InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => setState(() => _compactGrid = true),
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color:
                              _compactGrid ? MC.violet : Colors.transparent,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.grid_view_rounded,
                          size: 16,
                          color: _compactGrid ? Colors.white : mutedColor,
                        ),
                      ),
                    ),
                  ]),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                  decoration: BoxDecoration(
                    color: MC.surfaceOf(context),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: MC.borderOf(context)),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<_PatientSort>(
                      value: _sort,
                      isDense: true,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: MC.textOf(context),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: _PatientSort.consultant,
                          child: Text('Consultant'),
                        ),
                        DropdownMenuItem(
                          value: _PatientSort.bed,
                          child: Text('Bed'),
                        ),
                        DropdownMenuItem(
                          value: _PatientSort.acuity,
                          child: Text('Acuity'),
                        ),
                        DropdownMenuItem(
                          value: _PatientSort.updated,
                          child: Text('Recent'),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _sort = v);
                      },
                    ),
                  ),
                ),
              ],
            ),

            // ---- Color-coded KPI pills ----
            if (!arch && activeN > 0) ...[
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  _kpiPill(
                    label: 'Critical',
                    count: criticalN,
                    color: const Color(0xFFDC2626),
                    selected: _statusFilter == 'Critical',
                    onTap: () => setState(() => _statusFilter =
                        _statusFilter == 'Critical' ? null : 'Critical'),
                  ),
                  const SizedBox(width: 8),
                  _kpiPill(
                    label: 'Watch',
                    count: watchN,
                    color: const Color(0xFFD97706),
                    selected: _statusFilter == 'Watch',
                    onTap: () => setState(() => _statusFilter =
                        _statusFilter == 'Watch' ? null : 'Watch'),
                  ),
                  const SizedBox(width: 8),
                  _kpiPill(
                    label: 'Stable',
                    count: stableN,
                    color: const Color(0xFF16A34A),
                    selected: _statusFilter == 'Stable',
                    onTap: () => setState(() => _statusFilter =
                        _statusFilter == 'Stable' ? null : 'Stable'),
                  ),
                  const SizedBox(width: 8),
                  _kpiPill(
                    label: 'Lab/Gas Alerts',
                    count: alertCasesN,
                    color: const Color(0xFFE11D48),
                    selected: _alertsOnly,
                    onTap: () => setState(() => _alertsOnly = !_alertsOnly),
                  ),
                  if (_statusFilter != null || _alertsOnly) ...[
                    const SizedBox(width: 8),
                    ActionChip(
                      avatar: const Icon(Icons.clear, size: 15),
                      label: const Text('Clear'),
                      onPressed: () => setState(() {
                        _statusFilter = null;
                        _alertsOnly = false;
                      }),
                    ),
                  ],
                ]),
              ),
            ],

            if (noDeptAssigned)
              Padding(
                padding: const EdgeInsets.only(top: 60),
                child: Center(
                  child: Text(
                    'No departments assigned to your account yet. Contact an admin to enable department access.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: mutedColor),
                  ),
                ),
              )
            else if (!patientStore.loaded)
              const Padding(
                padding: EdgeInsets.only(top: 60),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 60),
                child: Center(
                  child: Text(
                    (_statusFilter != null || _alertsOnly || q.isNotEmpty)
                        ? 'No cases match your current search or filter.'
                        : arch
                            ? 'No archived cases in $deptName.'
                            : 'No $unitWord in $deptName yet. Tap "New case" to add one.',
                    style: TextStyle(color: mutedColor),
                  ),
                ),
              )
            else if (_sort == _PatientSort.consultant) ...[
              for (final e in groups.entries) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 18, bottom: 8),
                  child: Text(
                    e.key,
                    style: TextStyle(
                      color: accent,
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                    ),
                  ),
                ),
                _compactGrid
                    ? responsiveWrap(
                        [for (final p in e.value) _PatientCard(p)],
                        maxCols: 3,
                      )
                    : responsiveWrap(
                        [for (final p in e.value) _PatientCard(p)],
                        maxCols: 2,
                      ),
              ],
            ] else ...[
              const SizedBox(height: 16),
              _compactGrid
                  ? responsiveWrap(
                      [for (final p in list) _PatientCard(p)],
                      maxCols: 3,
                    )
                  : responsiveWrap(
                      [for (final p in list) _PatientCard(p)],
                      maxCols: 2,
                    ),
            ],
          ],
        );
      },
    );
  }
}

class _PillTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _PillTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? MC.violet : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : MC.mutedOf(context),
          ),
        ),
      ),
    );
  }
}

class _PatientCard extends StatelessWidget {
  final Patient p;
  const _PatientCard(this.p);

  @override
  Widget build(BuildContext context) {
    final st = p.status;
    final c = statusColor(st);
    final accent = MC.accentOf(context);
    final softAccent = MC.softAccentOf(context);
    final muted = MC.mutedOf(context);
    final border = MC.borderOf(context);
    final bed = p.g('bed').trim();
    final ageSummary = computeNeonatalAge(p);
    final details = [
      if (p.g('age').isNotEmpty) 'Age ${p.g('age')}',
      if (ageSummary != null) 'PMA ${ageSummary.pmaFormatted}',
      if (p.g('weight').isNotEmpty) 'Wt ${p.g('weight')}',
    ].join(' · ');
    final alerts = patientClinicalAlerts(p);
    final criticalAlerts = alerts.where((a) => a.severity.isCritical).toList();
    final pendingTodos =
        p.records('todos').where((t) => t['done'] != true).length;
    final upd = timeAgo(p.g('updated'));
    final viewers = appState.usersOnPatient(p.id, excludeSelf: true);
    final unreadCount = appState.unreadCountForPatient(p);
    String lastEditor = '';
    var latestMetaAt = 0;
    for (final m in p.meta.values) {
      if (m.at > latestMetaAt && m.by.trim().isNotEmpty) {
        latestMetaAt = m.at;
        lastEditor = m.by.trim();
      }
    }

    return Card(
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 5, color: c),
            Expanded(
              child: InkWell(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PatientDetailPage(
                      patientId: p.id,
                      initialPatient: p,
                    ),
                  ),
                ).then((_) => patientStore.touch()),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Circular Bed badge (matching screenshot)
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: softAccent,
                          shape: BoxShape.circle,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              'Bed',
                              style: TextStyle(
                                fontSize: 10,
                                color: accent,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            Text(
                              bed.isEmpty ? '—' : bed,
                              style: TextStyle(
                                fontSize: 16,
                                color: MC.headingOf(context),
                                fontWeight: FontWeight.w800,
                                height: 1.05,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Row(children: [
                              Expanded(
                                child: Text(
                                  p.g('name'),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                              if (unreadCount > 0)
                                Container(
                                  width: 9,
                                  height: 9,
                                  decoration: const BoxDecoration(
                                    color: MC.violet,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                            ]),
                            const SizedBox(height: 5),
                            Wrap(spacing: 6, runSpacing: 4, children: [
                              if (p.g('mrn').trim().isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: muted.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    'MRN ${p.g('mrn')}',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                      color: MC.textOf(context),
                                    ),
                                  ),
                                ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: c.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.circle, size: 7, color: c),
                                    const SizedBox(width: 4),
                                    Text(
                                      st,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: c,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (pendingTodos > 0)
                                StatusChip(
                                  '$pendingTodos To Do',
                                  MC.violet,
                                  icon: Icons.checklist_rounded,
                                ),
                              if (criticalAlerts.isNotEmpty)
                                StatusChip(
                                  '${criticalAlerts.length} Crit',
                                  const Color(0xFFDC2626),
                                  icon: Icons.priority_high_rounded,
                                ),
                              if (viewers.isNotEmpty)
                                StatusChip(
                                  '${viewers.length} viewing',
                                  const Color(0xFF0EA5E9),
                                  icon: Icons.visibility_outlined,
                                ),
                            ]),
                            if (p.g('consultant').trim().isNotEmpty) ...[
                              const SizedBox(height: 5),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 9, vertical: 3),
                                decoration: BoxDecoration(
                                  color: softAccent,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.medical_services_outlined,
                                        size: 12, color: accent),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        p.g('consultant'),
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: accent,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            if (details.isNotEmpty) ...[
                              const SizedBox(height: 5),
                              Text(
                                details,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: MC.textOf(context),
                                ),
                              ),
                            ],
                            if (p.g('dx').trim().isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(
                                p.g('dx'),
                                style: TextStyle(
                                  color: accent,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                            if (upd.isNotEmpty || lastEditor.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                [
                                  if (upd.isNotEmpty) 'Updated $upd',
                                  if (lastEditor.isNotEmpty) lastEditor,
                                ].join(' · '),
                                style: TextStyle(color: muted, fontSize: 10.5),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // ---- Right vertical Share column (WhatsApp + Copy Link) ----
            Container(
              width: 48,
              decoration: BoxDecoration(
                border: Border(left: BorderSide(color: border)),
              ),
              child: Column(children: [
                Expanded(
                  child: InkWell(
                    onTap: () {
                      final opened = sharePatientOnWhatsApp(p);
                      if (!opened) {
                        Clipboard.setData(
                            ClipboardData(text: buildPatientShareSummary(p)));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content:
                                Text('Summary copied (WhatsApp link blocked).'),
                          ),
                        );
                      }
                    },
                    child: const Center(
                      child: Tooltip(
                        message: 'Share on WhatsApp',
                        child: Icon(
                          Icons.chat_rounded,
                          color: Color(0xFF16A34A),
                          size: 21,
                        ),
                      ),
                    ),
                  ),
                ),
                Divider(height: 1, color: border),
                Expanded(
                  child: InkWell(
                    onTap: () async {
                      await Clipboard.setData(
                          ClipboardData(text: buildPatientShareSummary(p)));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Copied endorsement summary for ${p.g('name')}',
                            ),
                          ),
                        );
                      }
                    },
                    child: Center(
                      child: Tooltip(
                        message: 'Copy shareable summary',
                        child: Icon(
                          Icons.link_rounded,
                          color: accent,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}
