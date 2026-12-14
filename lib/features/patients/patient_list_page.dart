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
import 'widgets/patient_common.dart';

enum _PatientSort { consultant, acuity, updated }

class PatientListPage extends StatefulWidget {
  const PatientListPage({super.key});

  @override
  State<PatientListPage> createState() => _PatientListPageState();
}

class _PatientListPageState extends State<PatientListPage> {
  String q = '';
  bool arch = false;
  String? _statusFilter; // null = All, or 'Critical'/'Watch'/'Stable'
  bool _alertsOnly = false;
  _PatientSort _sort = _PatientSort.consultant;
  late final Listenable _combined = Listenable.merge([patientStore, appState]);

  @override
  void initState() {
    super.initState();
    if (!patientStore.loaded) patientStore.load();
  }

  Future<void> _newCase() async {
    final name = TextEditingController();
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
              TextField(
                controller: name,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: isNicu ? 'Baby name *' : 'Patient name *',
                ),
              ),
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
    final mrnVal = mrn.text.trim();
    final docVal = doc.text.trim();
    final gaVal = ga.text.trim();
    final weightVal = weight.text.trim();
    final birthVal = birthDate.text.trim();
    name.dispose();
    mrn.dispose();
    doc.dispose();
    ga.dispose();
    weight.dispose();
    birthDate.dispose();

    if (ok == true && nameVal.isNotEmpty) {
      await patientStore.add({
        'name': nameVal,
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
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: selected ? 0.22 : 0.10),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: color.withValues(alpha: selected ? 0.85 : 0.30),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(
            '$count',
            style: TextStyle(
              color: color,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ]),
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

        final list = deptPatients
            .where((p) => p.isArchived == arch)
            .where((p) => _statusFilter == null || p.status == _statusFilter)
            .where(
                (p) => !_alertsOnly || patientClinicalAlerts(p).isNotEmpty)
            .where((p) =>
                '${p.g('name')} ${p.g('mrn')} ${p.g('consultant')} ${p.g('dx')}'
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
        final mutedColor = MC.mutedOf(context);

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
                  borderRadius: BorderRadius.circular(10),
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
                  color: const Color(0xFFD64545).withValues(alpha: 0.12),
                  border: Border.all(
                      color: const Color(0xFFD64545).withValues(alpha: 0.45)),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(children: [
                  const Icon(Icons.cloud_off, color: Color(0xFFD64545)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      patientStore.lastError!,
                      style: const TextStyle(color: Color(0xFFD64545)),
                    ),
                  ),
                ]),
              ),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                Text(
                  '$activeN $unitWord in $deptName',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: headingColor,
                  ),
                ),
                Wrap(spacing: 8, runSpacing: 6, children: [
                  if (activeN > 0)
                    OutlinedButton.icon(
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
                      icon: const Icon(Icons.copy_all_outlined, size: 17),
                      label: const Text('Copy Shift SBAR'),
                    ),
                  if (appState.canEditPatients && !noDeptAssigned)
                    FilledButton.icon(
                      onPressed: _newCase,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('New case'),
                    ),
                ]),
              ],
            ),
            if (!arch && activeN > 0) ...[
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  _kpiPill(
                    label: 'Critical',
                    count: criticalN,
                    color: const Color(0xFFD64545),
                    selected: _statusFilter == 'Critical',
                    onTap: () => setState(() => _statusFilter =
                        _statusFilter == 'Critical' ? null : 'Critical'),
                  ),
                  const SizedBox(width: 8),
                  _kpiPill(
                    label: 'Watch',
                    count: watchN,
                    color: const Color(0xFFE8A317),
                    selected: _statusFilter == 'Watch',
                    onTap: () => setState(() => _statusFilter =
                        _statusFilter == 'Watch' ? null : 'Watch'),
                  ),
                  const SizedBox(width: 8),
                  _kpiPill(
                    label: 'Stable',
                    count: stableN,
                    color: const Color(0xFF1FA37A),
                    selected: _statusFilter == 'Stable',
                    onTap: () => setState(() => _statusFilter =
                        _statusFilter == 'Stable' ? null : 'Stable'),
                  ),
                  const SizedBox(width: 8),
                  _kpiPill(
                    label: 'Lab/Gas Alerts',
                    count: alertCasesN,
                    color: const Color(0xFF7B5CF0),
                    selected: _alertsOnly,
                    onTap: () => setState(() => _alertsOnly = !_alertsOnly),
                  ),
                ]),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              onChanged: (v) => setState(() => q = v.trim().toLowerCase()),
              decoration: const InputDecoration(
                hintText: 'Search name, MRN, consultant, diagnosis',
                prefixIcon: Icon(Icons.search, size: 20),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Wrap(spacing: 8, runSpacing: 6, children: [
                  ChoiceChip(
                    label: Text('Active $activeN'),
                    selected: !arch,
                    onSelected: (_) => setState(() => arch = false),
                  ),
                  ChoiceChip(
                    label: Text('Archived $archN'),
                    selected: arch,
                    onSelected: (_) => setState(() {
                      arch = true;
                      _statusFilter = null;
                      _alertsOnly = false;
                    }),
                  ),
                  if (_statusFilter != null || _alertsOnly)
                    ActionChip(
                      avatar: const Icon(Icons.clear, size: 15),
                      label: const Text('Clear filters'),
                      onPressed: () => setState(() {
                        _statusFilter = null;
                        _alertsOnly = false;
                      }),
                    ),
                ]),
                SegmentedButton<_PatientSort>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: _PatientSort.consultant,
                      label: Text('Consultant'),
                    ),
                    ButtonSegment(
                      value: _PatientSort.acuity,
                      label: Text('Acuity'),
                    ),
                    ButtonSegment(
                      value: _PatientSort.updated,
                      label: Text('Recent'),
                    ),
                  ],
                  selected: {_sort},
                  onSelectionChanged: (s) => setState(() => _sort = s.first),
                ),
              ],
            ),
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
                  padding: const EdgeInsets.only(top: 20, bottom: 8),
                  child: Text(
                    e.key,
                    style: TextStyle(
                      color: headingColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                responsiveWrap([for (final p in e.value) _PatientCard(p)]),
              ],
            ] else ...[
              const SizedBox(height: 16),
              responsiveWrap([for (final p in list) _PatientCard(p)]),
            ],
          ],
        );
      },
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
    final muted = MC.mutedOf(context);
    final ageSummary = computeNeonatalAge(p);
    final line = [
      if (p.g('age').isNotEmpty) 'Age ${p.g('age')}',
      if (ageSummary != null) 'PMA ${ageSummary.pmaFormatted}',
      if (p.g('weight').isNotEmpty) 'Wt ${p.g('weight')}',
    ].join(' · ');
    final alerts = patientClinicalAlerts(p);
    final criticalAlerts = alerts.where((a) => a.severity.isCritical).toList();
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

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PatientDetailPage(
            patientId: p.id,
            initialPatient: p,
          ),
        ),
      ).then((_) => patientStore.touch()),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: IntrinsicHeight(
          child: Row(children: [
            Container(width: 4, color: c),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: accent.withValues(alpha: 0.12),
                        child: Icon(Icons.child_care, color: accent),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.g('name'),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                            Text(
                              'MRN ${p.g('mrn')}',
                              style: TextStyle(color: muted, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      StatusChip(st, c),
                    ]),
                    if (p.g('consultant').isNotEmpty ||
                        viewers.isNotEmpty ||
                        unreadCount > 0 ||
                        criticalAlerts.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(spacing: 6, runSpacing: 4, children: [
                        if (p.g('consultant').isNotEmpty)
                          StatusChip(p.g('consultant'), accent),
                        if (criticalAlerts.isNotEmpty)
                          StatusChip(
                            criticalAlerts.length == 1
                                ? criticalAlerts.first.displayText
                                : '${criticalAlerts.length} critical labs',
                            const Color(0xFFD64545),
                            icon: Icons.priority_high_rounded,
                          ),
                        if (unreadCount > 0)
                          StatusChip(
                            '$unreadCount new',
                            const Color(0xFF7B5CF0),
                            icon: Icons.fiber_manual_record,
                          ),
                        if (viewers.isNotEmpty)
                          StatusChip(
                            '${viewers.length} viewing',
                            const Color(0xFF1FA37A),
                            icon: Icons.visibility_outlined,
                          ),
                      ]),
                    ],
                    if (line.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(line, style: const TextStyle(fontSize: 12.5)),
                    ],
                    if (p.g('dx').isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        p.g('dx'),
                        style: TextStyle(
                          color: accent,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                    if (p.g('last_handover').isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Handover: ${p.g('last_handover')}',
                        style: const TextStyle(
                          color: Color(0xFF14B8A6),
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                    if (upd.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        lastEditor.isNotEmpty
                            ? 'Updated $upd by $lastEditor'
                            : 'Updated $upd',
                        style: TextStyle(color: muted, fontSize: 11),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
