import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/clinical/clinical_alerts.dart';
import '../../../core/clinical/clinical_calculators.dart';
import '../../../core/platform/web_platform.dart' as web_platform;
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
  String? _shiftFilter; // 'vent' | 'photo' | 'culture' | 'weight'
  _PatientSort _sort = _PatientSort.consultant;

  static String _todayIsoKey() {
    final d = DateTime.now();
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  static bool _isOnVent(Patient p) {
    final vt = p.g('vent_type').trim();
    return vt.isNotEmpty && vt != 'Room Air';
  }

  static bool _isOnPhoto(Patient p) {
    final pd = p.g('photo_devices').trim();
    return pd.isNotEmpty && pd != 'Off';
  }

  static bool _hasPendingCulture(Patient p) {
    for (final c in p.records('cultures')) {
      final st = (c['status'] ?? '').toString().trim().toLowerCase();
      final res = (c['result'] ?? '').toString().trim().toLowerCase();
      if (st == 'no growth' || res.contains('no growth')) continue;
      if (st == 'pending' || res.isEmpty || res == 'pending') return true;
    }
    return false;
  }

  static bool _missingTodayWeight(Patient p) =>
      !p.hasWeightForDate(_todayIsoKey());
  Timer? _clockTimer;
  DateTime _now = DateTime.now();
  bool _handledInitialDeepLink = false;
  late final Listenable _combined = Listenable.merge([patientStore, appState]);

  void _checkInitialPatientDeepLink() {
    if (_handledInitialDeepLink || !patientStore.loaded) return;
    final targetId = web_platform.getInitialPatientIdFromUrl();
    if (targetId.isEmpty) {
      _handledInitialDeepLink = true;
      return;
    }
    Patient? match;
    for (final p in patientStore.items) {
      if (p.id == targetId) {
        match = p;
        break;
      }
    }
    _handledInitialDeepLink = true;
    web_platform.clearPatientIdFromUrl();
    if (match != null && mounted) {
      final selected = match;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PatientDetailPage(
              patientId: selected.id,
              initialPatient: selected,
            ),
          ),
        );
      });
    }
  }

  @override
  void initState() {
    super.initState();
    if (!patientStore.loaded) patientStore.load();
    patientStore.addListener(_checkInitialPatientDeepLink);
    _clockTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      appState.sendMotivationalNotification();
      _checkInitialPatientDeepLink();
    });
  }

  @override
  void dispose() {
    patientStore.removeListener(_checkInitialPatientDeepLink);
    _clockTimer?.cancel();
    super.dispose();
  }

  String _formatLiveDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  String _formatLiveTime(DateTime d) {
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final m = d.minute.toString().padLeft(2, '0');
    final ampm = d.hour >= 12 ? 'PM' : 'AM';
    return '$h:$m $ampm';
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
    final admDate = TextEditingController(text: formatIsoDateTime(DateTime.now()));
    String status = 'Stable';
    String abo = '';
    const aboOptions = ['', 'A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];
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
              DropdownButtonFormField<String>(
                initialValue: abo,
                decoration: const InputDecoration(
                    labelText: 'ABO / Blood Group (Admission)'),
                items: [
                  for (final g in aboOptions)
                    DropdownMenuItem(
                      value: g,
                      child: Text(g.isEmpty ? 'Not recorded' : g),
                    ),
                ],
                onChanged: (v) => abo = v ?? '',
              ),
              const SizedBox(height: 10),
              DatePickerTextField(
                controller: birthDate,
                label: 'Birth Date & Time',
                hint: 'YYYY-MM-DD HH:MM',
                includeTime: true,
              ),
              const SizedBox(height: 10),
              DatePickerTextField(
                controller: admDate,
                label: 'Admission Date & Time',
                hint: 'YYYY-MM-DD HH:MM',
                includeTime: true,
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
    final admVal = admDate.text.trim();
    name.dispose();
    bed.dispose();
    mrn.dispose();
    doc.dispose();
    ga.dispose();
    weight.dispose();
    birthDate.dispose();
    admDate.dispose();

    if (ok == true && nameVal.isNotEmpty) {
      await patientStore.add({
        'name': nameVal,
        if (bedVal.isNotEmpty) 'bed': bedVal,
        'mrn': mrnVal,
        'consultant': docVal,
        'status': status,
        if (abo.isNotEmpty) 'abo': abo,
        if (gaVal.isNotEmpty) 'ga': gaVal,
        if (weightVal.isNotEmpty) 'weight': weightVal,
        if (birthVal.isNotEmpty) 'birth_date': birthVal,
        if (admVal.isNotEmpty) 'admission_date': admVal,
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
    required List<String> previewTasks,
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
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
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
                  padding:
                      const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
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
              if (previewTasks.isNotEmpty) ...[
                const Divider(height: 16),
                for (final line in previewTasks)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(children: [
                      Icon(Icons.check_box_outline_blank_rounded,
                          size: 15, color: MC.accentOf(context)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          line,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: MC.textOf(context),
                          ),
                        ),
                      ),
                    ]),
                  ),
              ],
            ],
          ),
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
        final previewTasks = <String>[];
        for (final p in activePatients) {
          final pendingList =
              p.records('todos').where((t) => t['done'] != true).toList();
          if (pendingList.isNotEmpty) {
            pendingTodosTotal += pendingList.length;
            babiesWithTodos++;
            for (final t in pendingList) {
              if (previewTasks.length < 2) {
                final task = (t['task'] ?? '').toString().trim();
                final bed = p.g('bed').trim();
                if (task.isNotEmpty) {
                  previewTasks.add(bed.isNotEmpty ? 'B$bed · $task' : task);
                }
              }
            }
          }
        }

        final list = deptPatients
            .where((p) => p.isArchived == arch)
            .where((p) => _statusFilter == null || p.status == _statusFilter)
            .where((p) => !_alertsOnly || patientClinicalAlerts(p).isNotEmpty)
            .where((p) => switch (_shiftFilter) {
                  'vent' => _isOnVent(p),
                  'photo' => _isOnPhoto(p),
                  'culture' => _hasPendingCulture(p),
                  'weight' => _missingTodayWeight(p),
                  _ => true,
                })
            .where((p) =>
                '${p.g('name')} ${p.g('bed')} ${p.g('mrn')} ${p.g('consultant')} ${p.g('dx')}'
                    .toLowerCase()
                    .contains(q))
            .toList();

        final onVentN = activePatients.where(_isOnVent).length;
        final onPhotoN = activePatients.where(_isOnPhoto).length;
        final pendingCultN = activePatients.where(_hasPendingCulture).length;
        final missingWtN = activePatients.where(_missingTodayWeight).length;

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

            // ---- Live Clock / Date + On Duty Toggle ----
            Card(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.access_time_rounded,
                          size: 17, color: accent),
                      const SizedBox(width: 6),
                      Text(
                        _formatLiveTime(_now),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                          color: MC.headingOf(context),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _formatLiveDate(_now),
                        style: TextStyle(
                          fontSize: 12,
                          color: mutedColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ]),
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(
                        appState.onDuty
                            ? Icons.notifications_active_rounded
                            : Icons.notifications_off_outlined,
                        size: 16,
                        color: appState.onDuty
                            ? const Color(0xFF16A34A)
                            : mutedColor,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'On Duty',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: appState.onDuty
                              ? const Color(0xFF16A34A)
                              : mutedColor,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: MC.softAccentOf(context),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () async {
                              if (!appState.onDuty) {
                                final perm = await appState
                                    .requestNotificationPermission();
                                await appState.setOnDuty(true);
                                if (perm == 'denied' && context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'On Duty is ON — enable browser notifications in phone settings for lock-screen alerts.',
                                      ),
                                    ),
                                  );
                                }
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: appState.onDuty
                                    ? const Color(0xFF16A34A)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Text(
                                'On',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: appState.onDuty
                                      ? Colors.white
                                      : mutedColor,
                                ),
                              ),
                            ),
                          ),
                          InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => appState.setOnDuty(false),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: !appState.onDuty
                                    ? const Color(0xFFDC2626)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Text(
                                'Off',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: !appState.onDuty
                                      ? Colors.white
                                      : mutedColor,
                                ),
                              ),
                            ),
                          ),
                        ]),
                      ),
                    ]),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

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
            if (appState.kindWordsEnabled) ...[
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: MC.softAccentOf(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: MC.accentOf(context).withValues(alpha: 0.16),
                  ),
                ),
                child: Row(children: [
                  Icon(Icons.nights_stay_outlined,
                      size: 18, color: MC.accentOf(context)),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      appState.currentMotivationalMessage,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: MC.headingOf(context),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ]),
              ),
            ],

            // ---- Aggregated To Do Banner Card ----
            const SizedBox(height: 12),
            _todoBanner(
              deptId: deptId,
              deptName: deptName,
              pendingTodos: pendingTodosTotal,
              babiesWithTodos: babiesWithTodos,
              unitWord: unitWord,
              previewTasks: previewTasks,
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
                  if (_statusFilter != null ||
                      _alertsOnly ||
                      _shiftFilter != null) ...[
                    const SizedBox(width: 8),
                    ActionChip(
                      avatar: const Icon(Icons.clear, size: 15),
                      label: const Text('Clear'),
                      onPressed: () => setState(() {
                        _statusFilter = null;
                        _alertsOnly = false;
                        _shiftFilter = null;
                      }),
                    ),
                  ],
                ]),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  _kpiPill(
                    label: 'On Vent',
                    count: onVentN,
                    color: const Color(0xFF0284C7),
                    selected: _shiftFilter == 'vent',
                    onTap: () => setState(() =>
                        _shiftFilter = _shiftFilter == 'vent' ? null : 'vent'),
                  ),
                  const SizedBox(width: 8),
                  _kpiPill(
                    label: 'On Photo',
                    count: onPhotoN,
                    color: const Color(0xFF0D9488),
                    selected: _shiftFilter == 'photo',
                    onTap: () => setState(() => _shiftFilter =
                        _shiftFilter == 'photo' ? null : 'photo'),
                  ),
                  const SizedBox(width: 8),
                  _kpiPill(
                    label: 'Pending Cultures',
                    count: pendingCultN,
                    color: const Color(0xFF7C3AED),
                    selected: _shiftFilter == 'culture',
                    onTap: () => setState(() => _shiftFilter =
                        _shiftFilter == 'culture' ? null : 'culture'),
                  ),
                  const SizedBox(width: 8),
                  _kpiPill(
                    label: 'Missing Weight',
                    count: missingWtN,
                    color: const Color(0xFFEA580C),
                    selected: _shiftFilter == 'weight',
                    onTap: () => setState(() => _shiftFilter =
                        _shiftFilter == 'weight' ? null : 'weight'),
                  ),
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
                padding: EdgeInsets.only(top: 16),
                child: _PatientListSkeleton(),
              )
            else if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 60),
                child: Center(
                  child: Text(
                    (_statusFilter != null ||
                            _alertsOnly ||
                            _shiftFilter != null ||
                            q.isNotEmpty)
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

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: c.withValues(alpha: st == 'Critical' ? 0.16 : 0.08),
            blurRadius: st == 'Critical' ? 12 : 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Card(
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: c.withValues(alpha: st == 'Critical' ? 0.45 : 0.22),
            width: st == 'Critical' ? 1.4 : 1.0,
          ),
        ),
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
                              if (p.g('abo').trim().isNotEmpty)
                                StatusChip(
                                  'ABO ${p.g('abo').trim()}',
                                  const Color(0xFFDC2626),
                                  icon: Icons.bloodtype_outlined,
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
      ),
    );
  }
}

class _PatientListSkeleton extends StatefulWidget {
  const _PatientListSkeleton();

  @override
  State<_PatientListSkeleton> createState() => _PatientListSkeletonState();
}

class _PatientListSkeletonState extends State<_PatientListSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 950),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final alpha = 0.08 + (_ctrl.value * 0.1);
        final bar = MC.accentOf(context).withValues(alpha: alpha);
        return Column(
          children: [
            for (var i = 0; i < 4; i++)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: MC.surfaceOf(context),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: MC.borderOf(context)),
                ),
                child: Row(children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(color: bar, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          height: 14,
                          width: 160,
                          decoration: BoxDecoration(
                            color: bar,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          height: 10,
                          width: 220,
                          decoration: BoxDecoration(
                            color: bar,
                            borderRadius: BorderRadius.circular(5),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          height: 10,
                          width: 120,
                          decoration: BoxDecoration(
                            color: bar,
                            borderRadius: BorderRadius.circular(5),
                          ),
                        ),
                      ],
                    ),
                  ),
                ]),
              ),
          ],
        );
      },
    );
  }
}
