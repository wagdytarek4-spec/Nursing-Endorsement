import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import '../../../core/ai/gemini_scanner.dart';
import '../../../core/platform/web_platform.dart' as web_platform;
import '../../../core/theme/medicus_theme.dart';
import '../../../models/patient.dart';
import '../../../state/app_state.dart';
import '../../../state/patient_store.dart';
import 'patient_common.dart';

String _todayIso() {
  final d = DateTime.now();
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

String _shortStamp(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

DateTime? _parseAnyDate(String raw) {
  final clean = raw.trim();
  if (clean.isEmpty) return null;
  return DateTime.tryParse(clean) ??
      DateTime.tryParse(clean.replaceFirst(' ', 'T')) ??
      parsePatientDate(clean);
}

int _medDayCount(Map<String, dynamic> m) {
  final start = _parseAnyDate((m['start'] ?? '').toString());
  if (start == null) return 1;
  final stop = _parseAnyDate((m['stop'] ?? '').toString());
  final end = stop ?? DateTime.now();
  final d = DateTime(end.year, end.month, end.day)
          .difference(DateTime(start.year, start.month, start.day))
          .inDays +
      1;
  return d < 1 ? 1 : d;
}

String _shortDmy(String raw) {
  final dt = _parseAnyDate(raw);
  if (dt == null) return raw.trim();
  return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year.toString().substring(2)}';
}

Widget _pillSectionHeader({
  required BuildContext context,
  required IconData icon,
  required Color iconColor,
  required String title,
  VoidCallback? onAdd,
  String addLabel = '+ Add',
}) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(children: [
      Container(
        padding: const EdgeInsets.fromLTRB(5, 4, 14, 4),
        decoration: BoxDecoration(
          color: MC.softAccentOf(context),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color.lerp(iconColor, Colors.white, 0.24)!,
                  iconColor,
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(
                  color: iconColor.withValues(alpha: 0.28),
                  blurRadius: 5,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Icon(icon, color: Colors.white, size: 17),
          ),
          const SizedBox(width: 9),
          Text(
            title,
            style: TextStyle(
              color: MC.headingOf(context),
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
            ),
          ),
        ]),
      ),
      const Spacer(),
      if (onAdd != null)
        OutlinedButton(
          onPressed: onAdd,
          style: OutlinedButton.styleFrom(
            foregroundColor: MC.accentOf(context),
            side: BorderSide(color: MC.accentOf(context).withValues(alpha: 0.45)),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
          ),
          child: Text(addLabel,
              style:
                  const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
        ),
    ]),
  );
}

Widget _emptyDashCard(BuildContext context, String text) => Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: MC.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: MC.borderOf(context),
          style: BorderStyle.solid,
        ),
      ),
      child: Text(
        text,
        style: TextStyle(color: MC.mutedOf(context), fontSize: 13),
      ),
    );

Widget _inlineEditorBox(BuildContext context, {required String title, required Widget child}) =>
    Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: MC.softAccentOf(context).withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: MC.accentOf(context).withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13,
              color: MC.headingOf(context),
            ),
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );

// ================= 1. Grouped Medications Tab =================
class GroupedMedicationsTab extends StatefulWidget {
  final Patient patient;
  final bool readOnly;
  final VoidCallback? onOpenCalculators;

  const GroupedMedicationsTab({
    super.key,
    required this.patient,
    this.readOnly = false,
    this.onOpenCalculators,
  });

  @override
  State<GroupedMedicationsTab> createState() => _GroupedMedicationsTabState();
}

class _GroupedMedicationsTabState extends State<GroupedMedicationsTab> {
  static const _groups = [
    ('Antibiotics', 'Antibiotic', 'No antibiotics.'),
    ('Oral medications', 'Oral', 'No oral medications.'),
    ('Nebulizers', 'Sessions', 'No nebulizers.'),
    ('Inotropes', 'Inotrope', 'No inotropes.'),
    ('Other medications', 'Other', 'No other medications.'),
    ('Fluids & TPN', 'Fluids & TPN', 'No IV fluids or TPN.'),
  ];
  static const _routes = ['IV', 'Oral', 'Nebulizer', 'Infusion', 'TPN'];
  static const _quickAbx = [
    'Unasyn',
    'Garamycin',
    'Vancomycin',
    'Maxipime',
    'Dalacin',
    'Linezolid',
    'Ampicillin',
    'Gentamicin',
    'Cefotaxime',
    'Meropenem',
    'Flagyl',
    'Unictam',
  ];
  static const _quickOral = [
    'Gastric',
    'Gaviscon',
    'Nexium',
    'Vidrop',
  ];
  static const _quickSessions = [
    'Pulmicort',
    'Atrovent',
    'Farcolin',
    'Magnesium',
  ];
  static const _quickInotropes = [
    'Dopamine',
    'Dobutrex',
    'Noradrenaline',
    'Adrenaline',
    'Primacor',
    'Dormicum',
    'Fentanyl',
    'Precedex',
  ];
  static const _quickFluids = [
    'TPN',
    'Neoment',
    'Pediament',
    'D10W',
    'D5W',
    '0.9% NaCl',
    'Ringer',
    'Intralipid',
    'Aminoven',
  ];

  List<String> _quickListForGroup(String groupKey) => switch (groupKey) {
        'Antibiotic' => _quickAbx,
        'Oral' => _quickOral,
        'Sessions' => _quickSessions,
        'Inotrope' => _quickInotropes,
        'Fluids & TPN' => _quickFluids,
        _ => const [],
      };

  String? _openGroup;
  int? _editIndex;
  final _name = TextEditingController();
  final _dose = TextEditingController();
  final _start = TextEditingController();
  final _stop = TextEditingController();
  String _route = 'IV';

  Patient get p => widget.patient;

  @override
  void dispose() {
    _name.dispose();
    _dose.dispose();
    _start.dispose();
    _stop.dispose();
    super.dispose();
  }

  String _classifyGroup(Map<String, dynamic> m) {
    final g = (m['group'] ?? '').toString().trim();
    if (g == 'Antibiotic' ||
        g == 'Oral' ||
        g == 'Sessions' ||
        g == 'Inotrope' ||
        g == 'Other' ||
        g == 'Fluids & TPN') {
      return g;
    }
    final name = (m['name'] ?? '').toString().toLowerCase();
    final cat = (m['category'] ?? '').toString().toLowerCase();
    if (_quickAbx.any((a) => name.contains(a.toLowerCase())) ||
        name.contains('cillin') ||
        name.contains('mycin') ||
        name.contains('cef') ||
        name.contains('penem')) {
      return 'Antibiotic';
    }
    if (_quickSessions.any((s) => name.contains(s.toLowerCase())) ||
        cat.contains('neb')) {
      return 'Sessions';
    }
    if (_quickOral.any((o) => name.contains(o.toLowerCase())) ||
        cat.contains('oral')) {
      return 'Oral';
    }
    if (_quickInotropes.any((i) => name.contains(i.toLowerCase())) ||
        name.contains('dopa') ||
        name.contains('dobut') ||
        name.contains('adren') ||
        name.contains('epin') ||
        name.contains('milrinone') ||
        name.contains('norep')) {
      return 'Inotrope';
    }
    if (name.contains('tpn') ||
        name.contains('neoment') ||
        name.contains('pediament') ||
        name.contains('d10') ||
        name.contains('d5') ||
        name.contains('fluid') ||
        name.contains('saline') ||
        cat.contains('tpn')) {
      return 'Fluids & TPN';
    }
    return 'Other';
  }

  void _openForm(String groupKey, {int? editIndex}) {
    final items = p.records('med_records');
    final existing =
        (editIndex != null && editIndex < items.length) ? items[editIndex] : null;
    setState(() {
      _openGroup = groupKey;
      _editIndex = editIndex;
      _name.text = (existing?['name'] ?? '').toString();
      _dose.text = (existing?['notes'] ?? '').toString();
      _start.text = (existing?['start'] ?? _todayIso()).toString();
      _stop.text = (existing?['stop'] ?? '').toString();
      final rawRoute = (existing?['route'] ?? '').toString();
      if (_routes.contains(rawRoute)) {
        _route = rawRoute;
      } else {
        _route = switch (groupKey) {
          'Oral' => 'Oral',
          'Sessions' => 'Nebulizer',
          'Inotrope' => 'Infusion',
          'Fluids & TPN' => 'TPN',
          _ => 'IV',
        };
      }
    });
  }

  void _closeForm() => setState(() {
        _openGroup = null;
        _editIndex = null;
      });

  void _save(String groupKey) {
    final nameVal = _name.text.trim();
    if (nameVal.isEmpty) return;
    final items = p.records('med_records');
    final existing = (_editIndex != null && _editIndex! < items.length)
        ? items[_editIndex!]
        : null;
    final rec = <String, dynamic>{
      'name': nameVal,
      'group': groupKey,
      'route': _route,
      'category': '$groupKey ($_route)',
      'start': _start.text.trim(),
      'stop': _stop.text.trim(),
      'notes': _dose.text.trim(),
      'reviewedAt': _shortDmy(_todayIso()),
      'by': appState.currentUserName,
      'createdAt':
          existing?['createdAt'] ?? DateTime.now().millisecondsSinceEpoch,
    };
    if (_editIndex != null && _editIndex! < items.length) {
      items[_editIndex!] = rec;
    } else {
      items.add(rec);
    }
    patientStore.updateField(p, 'med_records', jsonEncode(items),
        immediate: true);
    _closeForm();
  }

  void _stopMed(int index) {
    final items = p.records('med_records');
    if (index >= items.length) return;
    items[index]['stop'] = _todayIso();
    items[index]['by'] = appState.currentUserName;
    patientStore.updateField(p, 'med_records', jsonEncode(items),
        immediate: true);
  }

  void _restartMed(int index) {
    final items = p.records('med_records');
    if (index >= items.length) return;
    items[index]['stop'] = '';
    items[index]['reviewedAt'] = _shortDmy(_todayIso());
    patientStore.updateField(p, 'med_records', jsonEncode(items),
        immediate: true);
  }

  void _deleteMed(int index) {
    final items = p.records('med_records');
    if (index >= items.length) return;
    items.removeAt(index);
    patientStore.updateField(p, 'med_records', jsonEncode(items),
        immediate: true);
  }

  Widget _activeMedCard(int idx, Map<String, dynamic> m) {
    final days = _medDayCount(m);
    final dose = (m['notes'] ?? '').toString().trim();
    final reviewed = (m['reviewedAt'] ?? '').toString().trim();
    final by = (m['by'] ?? '').toString().trim();
    final start = (m['start'] ?? '').toString().trim();
    final accent = MC.accentOf(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: IntrinsicHeight(
          child: Row(children: [
            Container(width: 4.5, color: accent),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Expanded(
                        child: Text(
                          '${m['name'] ?? ''}',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: MC.softAccentOf(context),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          'Day $days',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: accent,
                          ),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            dose.isEmpty ? 'dose not entered' : dose,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: dose.isEmpty
                                  ? accent
                                  : MC.textOf(context),
                            ),
                          ),
                        ),
                        Text(
                          [
                            if (reviewed.isNotEmpty) 'Reviewed $reviewed',
                            if (start.isNotEmpty && reviewed.isEmpty)
                              'Start ${_shortDmy(start)}',
                            if (by.isNotEmpty) by,
                          ].join(' · '),
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontSize: 11,
                            color: MC.mutedOf(context),
                          ),
                        ),
                      ],
                    ),
                    if (!widget.readOnly) ...[
                      const SizedBox(height: 6),
                      Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                        TextButton.icon(
                          onPressed: () =>
                              _openForm(_classifyGroup(m), editIndex: idx),
                          icon: const Icon(Icons.edit_outlined, size: 15),
                          label: const Text('Edit'),
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                        ),
                        TextButton(
                          onPressed: () => _stopMed(idx),
                          style: TextButton.styleFrom(
                            foregroundColor: MC.headingOf(context),
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          child: const Text('Stop',
                              style: TextStyle(fontWeight: FontWeight.w700)),
                        ),
                        IconButton(
                          tooltip: 'Delete',
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.delete_outline,
                              size: 17, color: Colors.red),
                          onPressed: () => _deleteMed(idx),
                        ),
                      ]),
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

  Widget _buildInlineForm(String groupKey) {
    return _inlineEditorBox(
      context,
      title: _editIndex == null ? 'Add $groupKey' : 'Edit $groupKey',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (_quickListForGroup(groupKey).isNotEmpty && _editIndex == null) ...[
          Wrap(spacing: 6, runSpacing: 4, children: [
            for (final item in _quickListForGroup(groupKey))
              ActionChip(
                label: Text(item, style: const TextStyle(fontSize: 11.5)),
                onPressed: () => setState(() => _name.text = item),
              ),
          ]),
          const SizedBox(height: 8),
        ],
        Row(children: [
          Expanded(
            flex: 2,
            child: TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Medication name'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue: _route,
              decoration: const InputDecoration(labelText: 'Route'),
              items: _routes
                  .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _route = v);
              },
            ),
          ),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: DatePickerTextField(
              controller: _start,
              label: 'Start date',
              isoDateOnly: true,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: DatePickerTextField(
              controller: _stop,
              label: 'Stop date (blank = active)',
              isoDateOnly: true,
            ),
          ),
        ]),
        const SizedBox(height: 8),
        TextField(
          controller: _dose,
          decoration: const InputDecoration(labelText: 'Dose / frequency / notes'),
        ),
        const SizedBox(height: 10),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          TextButton(onPressed: _closeForm, child: const Text('Cancel')),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: () => _save(groupKey),
            child: const Text('Save'),
          ),
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = p.records('med_records');
    final historyEntries = <(int, Map<String, dynamic>)>[];
    final activeByGroup = <String, List<(int, Map<String, dynamic>)>>{
      for (final g in _groups) g.$2: [],
    };
    for (var i = 0; i < all.length; i++) {
      final stop = (all[i]['stop'] ?? '').toString().trim();
      if (stop.isNotEmpty) {
        historyEntries.add((i, all[i]));
      } else {
        activeByGroup[_classifyGroup(all[i])]!.add((i, all[i]));
      }
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (title, key, emptyMsg) in _groups) ...[
        _pillSectionHeader(
          context: context,
          icon: Icons.medication_outlined,
          iconColor: const Color(0xFF16A34A),
          title: title,
          onAdd: widget.readOnly ? null : () => _openForm(key),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: _openGroup == key
              ? _buildInlineForm(key)
              : const SizedBox.shrink(),
        ),
        if (activeByGroup[key]!.isEmpty)
          _emptyDashCard(context, emptyMsg)
        else
          for (final (idx, m) in activeByGroup[key]!) _activeMedCard(idx, m),
        if (key == 'Fluids & TPN' && widget.onOpenCalculators != null) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 10, runSpacing: 8, children: [
            OutlinedButton(
              onPressed: widget.onOpenCalculators,
              child: const Text('Calculate fluids & GIR'),
            ),
            OutlinedButton(
              onPressed: widget.onOpenCalculators,
              child: const Text('Dose calculator'),
            ),
          ]),
        ],
        const SizedBox(height: 16),
      ],
      _pillSectionHeader(
        context: context,
        icon: Icons.medication_outlined,
        iconColor: const Color(0xFF16A34A),
        title: 'Medication history',
      ),
      if (historyEntries.isEmpty)
        _emptyDashCard(context, 'Stopped medications move here with their dates.')
      else
        for (final (idx, m) in historyEntries.reversed)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              dense: true,
              title: Text(
                '${m['name'] ?? ''}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                '${_shortDmy((m['start'] ?? '').toString())} → ${_shortDmy((m['stop'] ?? '').toString())} (${_medDayCount(m)}d)',
              ),
              trailing: widget.readOnly
                  ? null
                  : Row(mainAxisSize: MainAxisSize.min, children: [
                      TextButton(
                        onPressed: () => _restartMed(idx),
                        child: const Text('Restart'),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline,
                            size: 17, color: Colors.red),
                        onPressed: () => _deleteMed(idx),
                      ),
                    ]),
            ),
          ),
      const SizedBox(height: 12),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(
          'Antibiotic review: NICE NG195 / QS75 — reassess IV antibiotics at 36 h for early-onset and 48 h for late-onset infection; Day 1 = start date.',
          style: TextStyle(fontSize: 11.5, color: MC.mutedOf(context)),
        ),
      ),
    ]);
  }
}

// ================= 2. Grouped Imaging Tab (matching screenshot #3) =================
class GroupedImagingTab extends StatefulWidget {
  final Patient patient;
  final bool readOnly;
  final Widget? legacyNotes;
  const GroupedImagingTab({
    super.key,
    required this.patient,
    this.readOnly = false,
    this.legacyNotes,
  });

  @override
  State<GroupedImagingTab> createState() => _GroupedImagingTabState();
}

class _GroupedImagingTabState extends State<GroupedImagingTab> {
  static const _groups = [
    'X-ray',
    'Echo',
    'Cranial U/S',
    'Abd. U/S',
    'Hip U/S',
    'Other',
  ];

  String? _openGroup;
  int? _editIndex;
  bool _scanning = false;
  String? _scanBanner;
  final _consultant = TextEditingController();
  final _date = TextEditingController();
  final _result = TextEditingController();
  final _notes = TextEditingController();

  Patient get p => widget.patient;

  @override
  void dispose() {
    _consultant.dispose();
    _date.dispose();
    _result.dispose();
    _notes.dispose();
    super.dispose();
  }

  String _normalizeGroup(String rawType) {
    final t = rawType.toLowerCase();
    if (t.contains('x-ray') || t.contains('xray') || t.contains('cxr')) {
      return 'X-ray';
    }
    if (t.contains('echo')) return 'Echo';
    if (t.contains('cranial') || t.contains('transfont')) return 'Cranial U/S';
    if (t.contains('abd') || t.contains('renal')) return 'Abd. U/S';
    if (t.contains('hip')) return 'Hip U/S';
    return 'Other';
  }

  Future<void> _scanReport({bool preferCamera = false}) async {
    if (widget.readOnly || _scanning) return;
    if (!appState.hasGeminiApiKey) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Open Account settings and add your Gemini API key first to scan imaging reports.',
          ),
        ),
      );
      return;
    }
    final img = await web_platform.pickImageBase64(preferCamera: preferCamera);
    if (img == null || !mounted) return;
    setState(() {
      _scanning = true;
      _scanBanner = null;
    });
    try {
      final res = await scanImagingPhoto(
        apiKey: appState.geminiApiKey,
        image: img,
      );
      if (!mounted) return;
      final grp = _normalizeGroup(res.type);
      setState(() {
        _openGroup = grp;
        _editIndex = null;
        _consultant.text = res.consultant ?? '';
        _date.text = res.date ?? DateTime.now().toString().substring(0, 16);
        _result.text = res.result;
        _notes.clear();
        _scanBanner =
            'Extracted $grp report from photo. Please review before tapping Save.';
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Scan failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  void _openForm(String group, {int? editIndex}) {
    _scanBanner = null;
    final items = p.records('imaging_records');
    final existing =
        (editIndex != null && editIndex < items.length) ? items[editIndex] : null;
    setState(() {
      _openGroup = group;
      _editIndex = editIndex;
      _consultant.text = (existing?['consultant'] ?? '').toString();
      _date.text = (existing?['date'] ??
              DateTime.now().toString().substring(0, 16))
          .toString();
      _result.text = (existing?['result'] ?? '').toString();
      _notes.text = (existing?['notes'] ?? '').toString();
    });
  }

  void _closeForm() => setState(() {
        _openGroup = null;
        _editIndex = null;
      });

  void _save(String group) {
    final items = p.records('imaging_records');
    final existing = (_editIndex != null && _editIndex! < items.length)
        ? items[_editIndex!]
        : null;
    final rec = <String, dynamic>{
      'type': group,
      'consultant': _consultant.text.trim(),
      'date': _date.text.trim(),
      'result': _result.text.trim(),
      'notes': _notes.text.trim(),
      'by': appState.currentUserName,
      'createdAt':
          existing?['createdAt'] ?? DateTime.now().millisecondsSinceEpoch,
    };
    if (_editIndex != null && _editIndex! < items.length) {
      items[_editIndex!] = rec;
    } else {
      items.add(rec);
    }
    patientStore.updateField(p, 'imaging_records', jsonEncode(items),
        immediate: true);
    _closeForm();
  }

  void _delete(int idx) {
    final items = p.records('imaging_records');
    if (idx >= items.length) return;
    items.removeAt(idx);
    patientStore.updateField(p, 'imaging_records', jsonEncode(items),
        immediate: true);
  }

  @override
  Widget build(BuildContext context) {
    final all = p.records('imaging_records');
    final grouped = <String, List<(int, Map<String, dynamic>)>>{
      for (final g in _groups) g: [],
    };
    for (var i = 0; i < all.length; i++) {
      grouped[_normalizeGroup((all[i]['type'] ?? '').toString())]!.add((i, all[i]));
    }
    final border = MC.borderOf(context);
    final headerBg = MC.softAccentOf(context);

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (!widget.readOnly) ...[
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: _scanning
                      ? null
                      : () => _scanReport(preferCamera: true),
                  icon: _scanning
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.camera_alt_outlined, size: 17),
                  label: Text(_scanning ? 'Reading report...' : 'Scan Report'),
                ),
                OutlinedButton.icon(
                  onPressed: _scanning
                      ? null
                      : () => _scanReport(preferCamera: false),
                  icon: const Icon(Icons.photo_library_outlined, size: 17),
                  label: const Text('From Photo'),
                ),
              ],
            ),
          ),
        ),
        if (_scanBanner != null) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFD97706).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: const Color(0xFFD97706).withValues(alpha: 0.4),
              ),
            ),
            child: Row(children: [
              const Icon(Icons.fact_check_outlined,
                  size: 18, color: Color(0xFFD97706)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _scanBanner!,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ]),
          ),
        ],
        const SizedBox(height: 12),
      ],
      for (final group in _groups) ...[
        _pillSectionHeader(
          context: context,
          icon: Icons.image_outlined,
          iconColor: const Color(0xFF0EA5E9),
          title: group,
          onAdd: widget.readOnly ? null : () => _openForm(group),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: _openGroup == group
              ? _inlineEditorBox(
                  context,
                  title: _editIndex == null ? 'Add $group' : 'Edit $group',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Expanded(
                          child: TextField(
                            controller: _consultant,
                            decoration: const InputDecoration(
                              labelText: 'Consultant name',
                              hintText: 'Dr. ...',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DatePickerTextField(
                            controller: _date,
                            label: 'Date / time',
                            includeTime: true,
                          ),
                        ),
                      ]),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _result,
                        minLines: 2,
                        maxLines: 4,
                        decoration: const InputDecoration(
                            labelText: 'Findings / result'),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _notes,
                        decoration: const InputDecoration(labelText: 'Notes'),
                      ),
                      const SizedBox(height: 10),
                      Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                        TextButton(
                            onPressed: _closeForm,
                            child: const Text('Cancel')),
                        const SizedBox(width: 8),
                        FilledButton(
                            onPressed: () => _save(group),
                            child: const Text('Save')),
                      ]),
                    ],
                  ),
                )
              : const SizedBox.shrink(),
        ),
        if (grouped[group]!.isEmpty)
          _emptyDashCard(context, 'No $group recorded.')
        else
          Card(
            clipBehavior: Clip.antiAlias,
            child: Table(
              border: TableBorder.symmetric(
                inside: BorderSide(color: border),
              ),
              columnWidths: {
                0: const FlexColumnWidth(1.2),
                1: const FlexColumnWidth(2.4),
                if (!widget.readOnly) 2: const FixedColumnWidth(72),
              },
              children: [
                TableRow(
                  decoration: BoxDecoration(color: headerBg),
                  children: [
                    const Padding(
                      padding: EdgeInsets.all(8),
                      child: Text('Date / time',
                          style: TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 11.5)),
                    ),
                    const Padding(
                      padding: EdgeInsets.all(8),
                      child: Text('Findings & Consultant',
                          style: TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 11.5)),
                    ),
                    if (!widget.readOnly) const SizedBox(),
                  ],
                ),
                for (final (idx, r) in grouped[group]!.reversed)
                  TableRow(children: [
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(
                        (r['date'] ?? '').toString(),
                        style: const TextStyle(fontSize: 11.5),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (r['result'] ?? '').toString(),
                            style: const TextStyle(fontSize: 12),
                          ),
                          if ((r['consultant'] ?? '')
                              .toString()
                              .trim()
                              .isNotEmpty)
                            Text(
                              'Consultant: ${r['consultant']}',
                              style: TextStyle(
                                fontSize: 11,
                                color: MC.accentOf(context),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (!widget.readOnly)
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          icon: const Icon(Icons.edit_outlined, size: 16),
                          onPressed: () => _openForm(group, editIndex: idx),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          icon: const Icon(Icons.delete_outline,
                              size: 16, color: Colors.red),
                          onPressed: () => _delete(idx),
                        ),
                      ]),
                  ]),
              ],
            ),
          ),
        const SizedBox(height: 14),
      ],
      ?widget.legacyNotes,
    ]);
  }
}

// ================= 3. Today's Weight Card with Yesterday & Birth Diff =================
class DailyWeightCard extends StatefulWidget {
  final Patient patient;
  final bool readOnly;
  const DailyWeightCard({
    super.key,
    required this.patient,
    this.readOnly = false,
  });

  @override
  State<DailyWeightCard> createState() => _DailyWeightCardState();
}

class _DailyWeightCardState extends State<DailyWeightCard> {
  bool _formOpen = false;
  bool _showHistory = false;
  final _wtCtrl = TextEditingController();
  final _bwCtrl = TextEditingController();
  final _dateCtrl = TextEditingController();

  Patient get p => widget.patient;

  @override
  void dispose() {
    _wtCtrl.dispose();
    _bwCtrl.dispose();
    _dateCtrl.dispose();
    super.dispose();
  }

  void _openForm() {
    setState(() {
      _formOpen = !_formOpen;
      _wtCtrl.text = p.latestWeightG != null
          ? p.latestWeightG!.round().toString()
          : '';
      _bwCtrl.text = p.g('birth_weight');
      _dateCtrl.text = _todayIso();
    });
  }

  void _saveWeight() {
    final gVal = double.tryParse(
        _wtCtrl.text.trim().replaceAll(RegExp(r'[^0-9.]'), ''));
    if (gVal == null || gVal <= 0) return;
    final day = _dateCtrl.text.trim().isEmpty ? _todayIso() : _dateCtrl.text.trim();
    final log = p.weightLog;
    final existingIdx = log.indexWhere((e) => (e['date'] ?? '').toString() == day);
    final entry = <String, dynamic>{
      'date': day,
      'weightG': gVal.round(),
      'by': appState.currentUserName,
      'at': DateTime.now().millisecondsSinceEpoch,
    };
    if (existingIdx >= 0) {
      log[existingIdx] = entry;
    } else {
      log.add(entry);
    }
    patientStore.updateField(p, 'weight_log', jsonEncode(log), immediate: true);
    patientStore.updateField(p, 'weight', '${gVal.round()} g', immediate: true);
    final bwVal = _bwCtrl.text.trim();
    if (bwVal.isNotEmpty) {
      patientStore.updateField(p, 'birth_weight', bwVal, immediate: true);
    }
    setState(() => _formOpen = false);
  }

  Widget _diffBadge(String label, double? diff) {
    if (diff == null) return const SizedBox.shrink();
    final rounded = diff.round();
    final color = rounded > 0
        ? const Color(0xFF16A34A)
        : rounded < 0
            ? const Color(0xFFDC2626)
            : MC.mutedOf(context);
    final sign = rounded > 0 ? '+' : '';
    return Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Text(label, style: TextStyle(fontSize: 10.5, color: MC.mutedOf(context))),
      Text(
        '$sign$rounded g',
        style: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final latestG = p.latestWeightG;
    final log = p.weightLog;
    final latestDate = log.isNotEmpty ? (log.first['date'] ?? '').toString() : '';
    final diffPrev = p.weightDiffFromPrevious;
    final diffBirth = p.weightDiffFromBirth;
    final hasToday = p.hasWeightForDate(_todayIso());

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          latestG != null ? '${latestG.round()}' : '—',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: MC.textOf(context),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text('g',
                            style: TextStyle(
                                fontSize: 13, color: MC.mutedOf(context))),
                      ],
                    ),
                    Text(
                      latestDate.isNotEmpty
                          ? _shortDmy(latestDate)
                          : (hasToday ? 'Today' : 'No daily weight yet'),
                      style:
                          TextStyle(fontSize: 11, color: MC.mutedOf(context)),
                    ),
                  ],
                ),
              ),
              if (diffPrev != null) ...[
                _diffBadge('vs prev', diffPrev),
                const SizedBox(width: 12),
              ],
              if (diffBirth != null) ...[
                _diffBadge('vs birth', diffBirth),
                const SizedBox(width: 12),
              ],
              if (!widget.readOnly)
                FilledButton.icon(
                  onPressed: _openForm,
                  icon: const Icon(Icons.add, size: 17),
                  label: const Text("Today's weight"),
                  style: FilledButton.styleFrom(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  ),
                ),
            ]),
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: _formOpen
                  ? _inlineEditorBox(
                      context,
                      title: 'Record daily weight (grams)',
                      child: Column(children: [
                        Row(children: [
                          Expanded(
                            child: TextField(
                              controller: _wtCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Weight (g)',
                                hintText: 'e.g. 2430',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _bwCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Birth weight (g)',
                                hintText: 'optional',
                              ),
                            ),
                          ),
                        ]),
                        const SizedBox(height: 8),
                        DatePickerTextField(
                          controller: _dateCtrl,
                          label: 'Date',
                          isoDateOnly: true,
                        ),
                        const SizedBox(height: 10),
                        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                          TextButton(
                            onPressed: () => setState(() => _formOpen = false),
                            child: const Text('Cancel'),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: _saveWeight,
                            child: const Text('Save Weight'),
                          ),
                        ]),
                      ]),
                    )
                  : const SizedBox.shrink(),
            ),
            if (log.length >= 2) ...[
              const SizedBox(height: 12),
              _WeightTrendChart(log: log),
            ],
            if (log.isNotEmpty) ...[
              const SizedBox(height: 6),
              InkWell(
                onTap: () => setState(() => _showHistory = !_showHistory),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    _showHistory
                        ? 'Hide weight history'
                        : 'Show weight history (${log.length})',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: MC.accentOf(context),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              if (_showHistory)
                for (var i = 0; i < log.length; i++)
                  Builder(builder: (_) {
                    final cur = (log[i]['weightG'] as num?)?.round() ?? 0;
                    final prev = (i + 1 < log.length)
                        ? (log[i + 1]['weightG'] as num?)?.round()
                        : null;
                    final delta = prev != null ? cur - prev : null;
                    final deltaText = delta == null
                        ? ''
                        : ' (${delta > 0 ? '+' : ''}$delta g)';
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text('$cur g$deltaText',
                          style: const TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 13)),
                      subtitle: Text(
                        '${_shortDmy((log[i]['date'] ?? '').toString())} · ${log[i]['by'] ?? ''}',
                        style: const TextStyle(fontSize: 11),
                      ),
                      trailing: widget.readOnly
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.delete_outline,
                                  size: 16, color: Colors.red),
                              onPressed: () {
                                final next = List<Map<String, dynamic>>.from(log)
                                  ..removeAt(i);
                                patientStore.updateField(
                                  p,
                                  'weight_log',
                                  jsonEncode(next),
                                  immediate: true,
                                );
                              },
                            ),
                    );
                  }),
            ],
          ],
        ),
      ),
    );
  }
}

// ================= 4. Problem List Card (matching screenshot #5) =================
class InlineProblemListCard extends StatefulWidget {
  final Patient patient;
  final bool readOnly;
  const InlineProblemListCard({
    super.key,
    required this.patient,
    this.readOnly = false,
  });

  @override
  State<InlineProblemListCard> createState() => _InlineProblemListCardState();
}

class _InlineProblemListCardState extends State<InlineProblemListCard> {
  static const _quick = ['RDS', 'Sepsis', 'Jaundice', 'PDA', 'Apnea', 'BPD', 'NEC'];
  bool _open = false;
  final _ctrl = TextEditingController();

  Patient get p => widget.patient;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _add(String raw) {
    final val = raw.trim();
    if (val.isEmpty) return;
    final items = p.lines('problems');
    if (!items.any((x) => x.toLowerCase() == val.toLowerCase())) {
      patientStore.updateField(
        p,
        'problems',
        [...items, val].join('\n'),
        immediate: true,
      );
    }
    _ctrl.clear();
    setState(() => _open = false);
  }

  @override
  Widget build(BuildContext context) {
    final items = p.lines('problems');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                child: Text(
                  'Problem list',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: MC.accentOf(context),
                  ),
                ),
              ),
              if (!widget.readOnly)
                InkWell(
                  onTap: () => setState(() => _open = !_open),
                  child: Text(
                    _open ? 'Close' : '+ Add',
                    style: TextStyle(
                      color: MC.accentOf(context),
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
            ]),
            const SizedBox(height: 8),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              child: _open
                  ? Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(spacing: 6, runSpacing: 4, children: [
                            for (final q in _quick)
                              ActionChip(
                                label: Text(q,
                                    style: const TextStyle(fontSize: 11.5)),
                                onPressed: () => _add(q),
                              ),
                          ]),
                          const SizedBox(height: 8),
                          Row(children: [
                            Expanded(
                              child: TextField(
                                controller: _ctrl,
                                decoration: const InputDecoration(
                                  hintText: 'Add problem...',
                                ),
                                onSubmitted: _add,
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              onPressed: () => _add(_ctrl.text),
                              child: const Text('Add'),
                            ),
                          ]),
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            if (items.isEmpty)
              _emptyDashCard(
                  context, 'No problems listed. Add RDS, sepsis, jaundice...')
            else
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (var i = 0; i < items.length; i++)
                  InputChip(
                    label: Text(items[i]),
                    backgroundColor: MC.softAccentOf(context),
                    onDeleted: widget.readOnly
                        ? null
                        : () {
                            final next = List<String>.from(items)..removeAt(i);
                            patientStore.updateField(
                              p,
                              'problems',
                              next.join('\n'),
                              immediate: true,
                            );
                          },
                  ),
              ]),
          ],
        ),
      ),
    );
  }
}

// ================= 5. Consultant Rounds (merged into To Do tab) =================
class InlineConsultantRoundsSection extends StatefulWidget {
  final Patient patient;
  final bool readOnly;
  const InlineConsultantRoundsSection({
    super.key,
    required this.patient,
    this.readOnly = false,
  });

  @override
  State<InlineConsultantRoundsSection> createState() =>
      _InlineConsultantRoundsSectionState();
}

class _InlineConsultantRoundsSectionState
    extends State<InlineConsultantRoundsSection> {
  bool _formOpen = false;
  int? _editIdx;
  final _consultant = TextEditingController();
  final _note = TextEditingController();

  Patient get p => widget.patient;

  @override
  void dispose() {
    _consultant.dispose();
    _note.dispose();
    super.dispose();
  }

  void _openForm({int? editIdx}) {
    final items = p.records('consultant_rounds');
    final ex =
        (editIdx != null && editIdx < items.length) ? items[editIdx] : null;
    setState(() {
      _formOpen = true;
      _editIdx = editIdx;
      _consultant.text =
          (ex?['consultant'] ?? p.g('consultant')).toString();
      _note.text = (ex?['note'] ?? '').toString();
    });
  }

  void _save() {
    final noteVal = _note.text.trim();
    if (noteVal.isEmpty) return;
    final items = p.records('consultant_rounds');
    final ex = (_editIdx != null && _editIdx! < items.length)
        ? items[_editIdx!]
        : null;
    final now = DateTime.now();
    final rec = <String, dynamic>{
      'consultant': _consultant.text.trim(),
      'note': noteVal,
      'timestamp': ex?['timestamp'] ?? _shortStamp(now),
      'by': appState.currentUserName,
      'createdAt': ex?['createdAt'] ?? now.millisecondsSinceEpoch,
    };
    if (_editIdx != null && _editIdx! < items.length) {
      items[_editIdx!] = rec;
    } else {
      items.add(rec);
    }
    patientStore.updateField(p, 'consultant_rounds', jsonEncode(items),
        immediate: true);
    setState(() {
      _formOpen = false;
      _editIdx = null;
    });
  }

  void _convertToTodo(int roundIndex) {
    final rounds = p.records('consultant_rounds');
    if (roundIndex < 0 || roundIndex >= rounds.length) return;
    final round = rounds[roundIndex];
    final note = (round['note'] ?? '').toString().trim();
    if (note.isEmpty) return;
    final consultant = (round['consultant'] ?? '').toString().trim();
    final now = DateTime.now();
    final todos = p.records('todos');
    todos.add({
      'id': 'todo_${now.millisecondsSinceEpoch}',
      'task': consultant.isNotEmpty ? '[$consultant] $note' : note,
      'priority': 'Normal',
      'due': '',
      'done': false,
      'fromRound': true,
      'timestamp': _shortStamp(now),
      'createdAt': now.millisecondsSinceEpoch,
      'by': appState.currentUserName,
    });
    rounds[roundIndex]['convertedToTodo'] = true;
    patientStore.updateFields(
      p,
      {
        'todos': jsonEncode(todos),
        'consultant_rounds': jsonEncode(rounds),
      },
      immediate: true,
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Converted consultant round to To-Do task.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = p.records('consultant_rounds');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _pillSectionHeader(
        context: context,
        icon: Icons.medical_services_outlined,
        iconColor: const Color(0xFF2563EB),
        title: 'Consultant Rounds',
        onAdd: widget.readOnly ? null : () => _openForm(),
      ),
      AnimatedSize(
        duration: const Duration(milliseconds: 220),
        child: _formOpen
            ? _inlineEditorBox(
                context,
                title: _editIdx == null
                    ? 'Add consultant round note'
                    : 'Edit consultant round note',
                child: Column(children: [
                  TextField(
                    controller: _consultant,
                    decoration: const InputDecoration(
                      labelText: 'Consultant name',
                      hintText: 'Dr. ...',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _note,
                    minLines: 2,
                    maxLines: 5,
                    decoration: const InputDecoration(
                      labelText: 'Round plan / order',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                    TextButton(
                      onPressed: () => setState(() => _formOpen = false),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _save,
                      child: const Text('Save'),
                    ),
                  ]),
                ]),
              )
            : const SizedBox.shrink(),
      ),
      if (items.isEmpty)
        _emptyDashCard(context, 'No consultant round orders yet.')
      else
        for (var i = items.length - 1; i >= 0; i--)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: InkWell(
                        onTap: widget.readOnly
                            ? null
                            : () => _openForm(editIdx: i),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              (items[i]['note'] ?? '').toString(),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              [
                                if ((items[i]['consultant'] ?? '')
                                    .toString()
                                    .isNotEmpty)
                                  '${items[i]['consultant']}',
                                if ((items[i]['timestamp'] ?? '')
                                    .toString()
                                    .isNotEmpty)
                                  '${items[i]['timestamp']}',
                                if ((items[i]['by'] ?? '')
                                    .toString()
                                    .isNotEmpty)
                                  'by ${items[i]['by']}',
                              ].join(' · '),
                              style: TextStyle(
                                  fontSize: 12, color: MC.mutedOf(context)),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (!widget.readOnly)
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(
                          icon: const Icon(Icons.edit_outlined, size: 17),
                          onPressed: () => _openForm(editIdx: i),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline,
                              size: 17, color: Colors.red),
                          onPressed: () {
                            final next = p.records('consultant_rounds')
                              ..removeAt(i);
                            patientStore.updateField(
                              p,
                              'consultant_rounds',
                              jsonEncode(next),
                              immediate: true,
                            );
                          },
                        ),
                      ]),
                  ]),
                  if (!widget.readOnly) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: items[i]['convertedToTodo'] == true
                          ? Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFF16A34A)
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.check_circle_outline,
                                      size: 15, color: Color(0xFF16A34A)),
                                  SizedBox(width: 5),
                                  Text(
                                    'Added to To-Do',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF16A34A),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : OutlinedButton.icon(
                              onPressed: () => _convertToTodo(i),
                              icon: const Icon(Icons.add_task_rounded, size: 16),
                              label: const Text('Convert to To-Do task'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: MC.accentOf(context),
                                side: BorderSide(
                                  color: MC.accentOf(context)
                                      .withValues(alpha: 0.45),
                                ),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 6),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(20),
                                ),
                              ),
                            ),
                    ),
                  ],
                ],
              ),
            ),
          ),
    ]);
  }
}

class _WeightTrendChart extends StatelessWidget {
  final List<Map<String, dynamic>> log;
  const _WeightTrendChart({required this.log});

  String _fmtG(double g) {
    final n = g.round();
    final s = n.abs().toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return '${n < 0 ? '-' : ''}$buf g';
  }

  @override
  Widget build(BuildContext context) {
    // Oldest -> newest for left-to-right trend chart
    final ordered = log.reversed.toList();
    final isDark = MC.isDark(context);
    final bg = isDark ? const Color(0xFF131B2E) : const Color(0xFFFAF9FE);
    final latest = (ordered.last['weightG'] is num)
        ? (ordered.last['weightG'] as num).toDouble()
        : 0.0;
    final prev = (ordered[ordered.length - 2]['weightG'] is num)
        ? (ordered[ordered.length - 2]['weightG'] as num).toDouble()
        : latest;
    final delta = (latest - prev).round();
    final deltaColor = delta >= 0
        ? const Color(0xFF16A34A)
        : const Color(0xFFDC2626);
    final deltaText = delta >= 0 ? '+${_fmtG(delta.toDouble())}' : _fmtG(delta.toDouble());

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: MC.borderOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                'Daily Weight',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: MC.headingOf(context),
                ),
              ),
              const SizedBox(height: 1),
              Text(
                'Trend: $deltaText (latest)',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: deltaColor,
                ),
              ),
            ]),
            const Spacer(),
            const Icon(Icons.circle, size: 7, color: Color(0xFF16A34A)),
            const SizedBox(width: 4),
            Text('Gain',
                style: TextStyle(fontSize: 10.5, color: MC.mutedOf(context))),
            const SizedBox(width: 9),
            const Icon(Icons.circle, size: 7, color: Color(0xFFDC2626)),
            const SizedBox(width: 4),
            Text('Loss',
                style: TextStyle(fontSize: 10.5, color: MC.mutedOf(context))),
          ]),
          const SizedBox(height: 8),
          SizedBox(
            height: 145,
            width: double.infinity,
            child: CustomPaint(
              painter: _WeightChartPainter(
                points: ordered,
                labelColor: MC.textOf(context),
                labelBg: MC.surfaceOf(context),
                mutedColor: MC.mutedOf(context),
                gridColor: MC.borderOf(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WeightChartPainter extends CustomPainter {
  final List<Map<String, dynamic>> points;
  final Color labelColor;
  final Color labelBg;
  final Color mutedColor;
  final Color gridColor;

  _WeightChartPainter({
    required this.points,
    required this.labelColor,
    required this.labelBg,
    required this.mutedColor,
    required this.gridColor,
  });

  String _fmtShortG(double g) {
    final n = g.round();
    final s = n.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return '${buf}g';
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final values = points
        .map((e) => (e['weightG'] is num ? (e['weightG'] as num).toDouble() : 0.0))
        .toList();
    var minV = values.reduce((a, b) => a < b ? a : b);
    var maxV = values.reduce((a, b) => a > b ? a : b);
    if ((maxV - minV).abs() < 10) {
      minV -= 20;
      maxV += 20;
    } else {
      final pad = (maxV - minV) * 0.25;
      minV -= pad;
      maxV += pad;
    }

    const leftPad = 24.0;
    const rightPad = 24.0;
    const topPad = 28.0;
    const bottomPad = 24.0;
    final chartW = size.width - leftPad - rightPad;
    final chartH = size.height - topPad - bottomPad;
    final baseY = topPad + chartH;

    // Soft dashed horizontal grid lines
    final gridPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.7)
      ..strokeWidth = 0.8;
    for (var g = 0; g <= 3; g++) {
      final y = topPad + (chartH * g / 3);
      canvas.drawLine(Offset(leftPad, y), Offset(size.width - rightPad, y), gridPaint);
    }

    Offset posFor(int i) {
      final x = leftPad + (chartW * i / (values.length - 1));
      final norm = (values[i] - minV) / (maxV - minV);
      final y = topPad + chartH - (norm * chartH);
      return Offset(x, y);
    }

    const gainColor = Color(0xFF16A34A);
    const lossColor = Color(0xFFDC2626);

    // Smooth cubic Bézier curve segments + translucent vertical area fills
    for (var i = 1; i < values.length; i++) {
      final p1 = posFor(i - 1);
      final p2 = posFor(i);
      final cx = (p1.dx + p2.dx) / 2;
      final segColor = values[i] >= values[i - 1] ? gainColor : lossColor;

      final areaPath = Path()
        ..moveTo(p1.dx, baseY)
        ..lineTo(p1.dx, p1.dy)
        ..cubicTo(cx, p1.dy, cx, p2.dy, p2.dx, p2.dy)
        ..lineTo(p2.dx, baseY)
        ..close();

      final areaPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            segColor.withValues(alpha: 0.22),
            segColor.withValues(alpha: 0.01),
          ],
        ).createShader(Rect.fromLTWH(p1.dx, topPad, p2.dx - p1.dx, chartH));
      canvas.drawPath(areaPath, areaPaint);

      final curvePath = Path()
        ..moveTo(p1.dx, p1.dy)
        ..cubicTo(cx, p1.dy, cx, p2.dy, p2.dx, p2.dy);
      final linePaint = Paint()
        ..color = segColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8
        ..strokeCap = StrokeCap.round;
      canvas.drawPath(curvePath, linePaint);
    }

    // Crisp dots, pill value badges, and short DD/MM dates
    for (var i = 0; i < values.length; i++) {
      final pt = posFor(i);
      final dotColor = i == 0
          ? const Color(0xFF7C3AED)
          : (values[i] >= values[i - 1] ? gainColor : lossColor);
      canvas.drawCircle(pt, 5.5, Paint()..color = Colors.white);
      canvas.drawCircle(pt, 3.8, Paint()..color = dotColor);

      // Pill label above point
      final valPainter = TextPainter(
        text: TextSpan(
          text: _fmtShortG(values[i]),
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
            color: labelColor,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final pillW = valPainter.width + 10;
      final pillH = valPainter.height + 4;
      final rawLeft = pt.dx - pillW / 2;
      final pillLeft = rawLeft.clamp(2.0, size.width - pillW - 2.0);
      final pillTop = (pt.dy - pillH - 8).clamp(0.0, baseY - pillH);
      final rrect = RRect.fromRectAndRadius(
        Rect.fromLTWH(pillLeft, pillTop, pillW, pillH),
        const Radius.circular(6),
      );
      canvas.drawRRect(rrect, Paint()..color = labelBg);
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = gridColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8,
      );
      valPainter.paint(canvas, Offset(pillLeft + 5, pillTop + 2));

      // Short date below axis
      final rawDate = (points[i]['date'] ?? '').toString();
      final parts = rawDate.split('-');
      final shortDate = parts.length == 3 ? '${parts[2]}/${parts[1]}' : rawDate;
      final datePainter = TextPainter(
        text: TextSpan(
          text: shortDate,
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w500,
            color: mutedColor,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      datePainter.paint(
        canvas,
        Offset(pt.dx - datePainter.width / 2, baseY + 6),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WeightChartPainter oldDelegate) => true;
}
