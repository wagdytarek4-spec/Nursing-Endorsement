import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import '../../../core/clinical/clinical_alerts.dart';
import '../../../core/theme/medicus_theme.dart';
import '../../../models/patient.dart';
import '../../../models/shift_handover.dart';
import '../../../state/app_state.dart';
import '../../../state/patient_store.dart';
import '../patient_audit_log_page.dart';
import 'clinical_calculators_tab.dart';
import 'isbar_handover_tab.dart';
import 'patient_common.dart';
import 'patient_print_exporter.dart';

const List<String> commonLabs = [
  'Hb',
  'HCT',
  'PLT',
  'TLC',
  'CRP',
  'Procal',
  'Na',
  'K',
  'Ca',
  'Creat',
  'Urea',
  'TSB',
  'DSB',
  'ALT',
  'AST',
  'Albumin',
];

String _formatStamp(DateTime dt) =>
    '${dt.day.toString().padLeft(2, "0")}/${dt.month.toString().padLeft(2, "0")}/${dt.year} ${dt.hour.toString().padLeft(2, "0")}:${dt.minute.toString().padLeft(2, "0")}';

DateTime? _tryDate(String value) {
  final raw = value.trim();
  if (raw.isEmpty) return null;
  return DateTime.tryParse(raw) ?? DateTime.tryParse(raw.replaceFirst(' ', 'T'));
}

String medicationDuration(Map<String, dynamic> item) {
  final start = _tryDate((item['start'] ?? '').toString());
  if (start == null) return 'Duration not set';
  final stop = _tryDate((item['stop'] ?? '').toString());
  final end = stop ?? DateTime.now();
  final startDay = DateTime(start.year, start.month, start.day);
  final endDay = DateTime(end.year, end.month, end.day);
  final days = endDay.difference(startDay).inDays + 1;
  return '${days < 1 ? 1 : days} day(s)${stop == null ? ' · ongoing' : ' · completed'}';
}

bool isLongDurationOngoingMed(Map<String, dynamic> item) {
  final stop = (item['stop'] ?? '').toString().trim();
  if (stop.isNotEmpty) return false;
  final start = _tryDate((item['start'] ?? '').toString());
  if (start == null) return false;
  final now = DateTime.now();
  final days = DateTime(now.year, now.month, now.day)
          .difference(DateTime(start.year, start.month, start.day))
          .inDays +
      1;
  return days >= 7;
}

/// Renders the active tab body for [PatientDetailPage].
class PatientTabBody extends StatelessWidget {
  final Patient patient;
  final int tab;
  final bool readOnly;
  final ValueChanged<int> onOpenTab;

  const PatientTabBody({
    super.key,
    required this.patient,
    required this.tab,
    this.readOnly = false,
    required this.onOpenTab,
  });

  Patient get p => patient;

  void _updateDebounced(String key, String value) =>
      patientStore.updateField(p, key, value, immediate: false);

  void _updateImmediate(String key, String value) =>
      patientStore.updateField(p, key, value, immediate: true);

  void _flush() => patientStore.flushPatient(p.id);

  void _saveRecords(String key, List<Map<String, dynamic>> values) =>
      _updateImmediate(key, jsonEncode(values));

  Widget _txt(String s) => Text(
        s.isEmpty ? 'No data yet' : s,
        style: s.isEmpty ? const TextStyle(color: MC.muted) : null,
      );

  Widget _label(String value) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(value,
            style: const TextStyle(color: MC.muted, fontSize: 12)),
      );

  Widget _field(String k, String label, {int lines = 1, String? hint}) =>
      SyncedTextField(
        key: ValueKey('${p.id}_$k'),
        value: p.g(k),
        label: label,
        lines: lines,
        hint: hint,
        readOnly: readOnly,
        lastEditedBy: p.meta[k]?.by,
        onChanged: (v) => _updateDebounced(k, v),
        onFocusLost: _flush,
      );

  Widget _choice(String key, List<String> options, {bool multi = false}) {
    final current = p.g(key).split(',').where((e) => e.isNotEmpty).toList();
    return Wrap(spacing: 8, runSpacing: 4, children: [
      for (final option in options)
        ChoiceChip(
          label: Text(option),
          selected: current.contains(option),
          onSelected: readOnly
              ? null
              : (selected) {
                  if (multi) {
                    selected ? current.add(option) : current.remove(option);
                  } else {
                    current.clear();
                    if (selected) current.add(option);
                  }
                  _updateImmediate(key, current.join(','));
                },
        ),
    ]);
  }

  Widget _bullets(List<String> items) => items.isEmpty
      ? _txt('')
      : Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final item in items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text('•  $item'),
              ),
          ],
        );

  Widget _openCard(
    BuildContext context,
    String title,
    int to,
    Widget child,
  ) {
    final keys = patientTabFieldKeys[to] ?? const [];
    final hasUnread = appState.hasUnreadInKeys(p.id, p.meta, keys);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                child: Row(children: [
                  Flexible(
                    child: Text(
                      title,
                      style: TextStyle(
                        color: MC.headingOf(context),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (hasUnread) ...[
                    const SizedBox(width: 6),
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Color(0xFF7B5CF0),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ]),
              ),
              InkWell(
                onTap: () => onOpenTab(to),
                child: Text(
                  'Open',
                  style: TextStyle(color: MC.accentOf(context), fontSize: 12),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }

  Future<String?> _askText(BuildContext context, String title) async {
    final c = TextEditingController();
    final res = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: TextField(controller: c, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, c.text.trim()),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    c.dispose();
    return res;
  }

  Widget _listCard(BuildContext context, String title, String key) {
    final items = p.lines(key);
    return SectionCard(
      title: title,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (items.isEmpty) _txt(''),
        for (var i = 0; i < items.length; i++)
          Row(children: [
            const Icon(Icons.circle, size: 6, color: MC.muted),
            const SizedBox(width: 8),
            Expanded(child: Text(items[i])),
            if (!readOnly)
              IconButton(
                icon: const Icon(Icons.close, size: 16),
                onPressed: () {
                  final next = List<String>.from(items)..removeAt(i);
                  _updateImmediate(key, next.join('\n'));
                },
              ),
          ]),
        if (!readOnly)
          TextButton.icon(
            onPressed: () async {
              final v = await _askText(context, 'Add to $title');
              if (v != null && v.isNotEmpty) {
                _updateImmediate(key, [...items, v].join('\n'));
              }
            },
            icon: const Icon(Icons.add, size: 16),
            label: const Text('Add'),
          ),
      ]),
    );
  }

  // ================= Labs =================
  Widget _labRows(bool edit) {
    final items = p.lines('labs');
    if (!edit && items.isNotEmpty) {
      final dated = items
          .where((line) =>
              line.split('|').length > 2 && line.split('|')[2].trim().isNotEmpty)
          .toList();
      if (dated.isNotEmpty) {
        dated.sort((a, b) => a.split('|')[2].compareTo(b.split('|')[2]));
        final latestDate = dated.last.split('|')[2].trim();
        items.removeWhere((line) =>
            line.split('|').length > 2 &&
            line.split('|')[2].trim() != latestDate);
      }
    }
    if (items.isEmpty) return _txt('');
    return Column(children: [
      for (var i = 0; i < items.length; i++)
        Builder(builder: (_) {
          final parts = items[i].split('|');
          final testName = parts.first;
          final rawVal = parts.length > 1 ? parts[1] : '';
          final dateStr =
              parts.length > 2 ? parts[2] : 'Date not recorded';
          final flag = evaluateLabValue(testName, rawVal);
          final isCrit = flag != null && flag.severity.isCritical;
          final isAbn = flag != null && flag.severity.isAbnormal;
          final valColor = isCrit
              ? const Color(0xFFD64545)
              : isAbn
                  ? const Color(0xFFE8A317)
                  : null;
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Expanded(child: Text(testName)),
              Text(
                rawVal,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: valColor,
                ),
              ),
              if (isAbn) ...[
                const SizedBox(width: 6),
                Tooltip(
                  message: 'Screening ref: ${flag.referenceHint}',
                  child: StatusChip(
                    flag.severity.shortLabel,
                    isCrit
                        ? const Color(0xFFD64545)
                        : const Color(0xFFE8A317),
                  ),
                ),
              ],
              const SizedBox(width: 8),
              Text(
                dateStr,
                style: const TextStyle(color: MC.muted, fontSize: 11),
              ),
              if (edit && !readOnly)
                IconButton(
                  icon: const Icon(Icons.close, size: 16),
                  onPressed: () {
                    final next = List<String>.from(items)..removeAt(i);
                    _updateImmediate('labs', next.join('\n'));
                  },
                ),
            ]),
          );
        }),
    ]);
  }

  Widget _gasAlertChips() {
    final flags = evaluateBloodGas(p.g('gas'));
    if (flags.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(spacing: 6, runSpacing: 6, children: [
        for (final f in flags)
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
    );
  }

  Future<void> _addLab(BuildContext context) async {
    final date = TextEditingController(text: formatIsoDateTime(DateTime.now()));
    final ctrls = <String, TextEditingController>{
      for (final lab in commonLabs) lab: TextEditingController(),
    };
    final customName = TextEditingController();
    final customVal = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Add Labs (Batch Entry)'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DatePickerTextField(
                  controller: date,
                  label: 'Date / time performed',
                  includeTime: true,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Fill only the tests you have — leave others blank:',
                  style: TextStyle(fontSize: 12, color: MC.muted),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final lab in commonLabs)
                      SizedBox(
                        width: 110,
                        child: TextField(
                          controller: ctrls[lab],
                          decoration: InputDecoration(labelText: lab),
                        ),
                      ),
                  ],
                ),
                const Divider(height: 20),
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: customName,
                      decoration:
                          const InputDecoration(labelText: 'Other test name'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: customVal,
                      decoration: const InputDecoration(labelText: 'Value'),
                    ),
                  ),
                ]),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Save Labs'),
          ),
        ],
      ),
    );

    final dVal = date.text.trim();
    final newEntries = <String>[];
    if (ok == true) {
      for (final lab in commonLabs) {
        final v = ctrls[lab]!.text.trim();
        if (v.isNotEmpty) {
          newEntries.add('$lab|$v|$dVal');
        }
      }
      final cName = customName.text.trim();
      final cVal = customVal.text.trim();
      if (cName.isNotEmpty && cVal.isNotEmpty) {
        newEntries.add('$cName|$cVal|$dVal');
      }
    }

    date.dispose();
    for (final c in ctrls.values) {
      c.dispose();
    }
    customName.dispose();
    customVal.dispose();

    if (newEntries.isNotEmpty) {
      _updateImmediate('labs', [...p.lines('labs'), ...newEntries].join('\n'));
    }
  }

  Future<void> _openGasQuickEntry(BuildContext context) async {
    String sampleType = 'ABG';
    final ph = TextEditingController();
    final pco2 = TextEditingController();
    final hco3 = TextEditingController();
    final lac = TextEditingController();
    final spo2 = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, setD) => AlertDialog(
          title: const Text('Quick Blood Gas Entry'),
          content: SizedBox(
            width: 380,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(spacing: 8, children: [
                    for (final s in const ['ABG', 'VBG', 'CBG'])
                      ChoiceChip(
                        label: Text(s),
                        selected: sampleType == s,
                        onSelected: (_) => setD(() => sampleType = s),
                      ),
                  ]),
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    SizedBox(
                      width: 110,
                      child: TextField(
                        controller: ph,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: const InputDecoration(
                            labelText: 'pH', hintText: '7.35'),
                      ),
                    ),
                    SizedBox(
                      width: 110,
                      child: TextField(
                        controller: pco2,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: const InputDecoration(
                            labelText: 'pCO2', hintText: '42'),
                      ),
                    ),
                    SizedBox(
                      width: 110,
                      child: TextField(
                        controller: hco3,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: const InputDecoration(
                            labelText: 'HCO3', hintText: '22'),
                      ),
                    ),
                    SizedBox(
                      width: 110,
                      child: TextField(
                        controller: lac,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: const InputDecoration(
                            labelText: 'Lactate', hintText: '1.4'),
                      ),
                    ),
                    SizedBox(
                      width: 110,
                      child: TextField(
                        controller: spo2,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: const InputDecoration(
                            labelText: 'SpO2 (%)', hintText: '96'),
                      ),
                    ),
                  ]),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );

    final parts = <String>[
      if (ph.text.trim().isNotEmpty) 'pH ${ph.text.trim()}',
      if (pco2.text.trim().isNotEmpty) 'pCO2 ${pco2.text.trim()}',
      if (hco3.text.trim().isNotEmpty) 'HCO3 ${hco3.text.trim()}',
      if (lac.text.trim().isNotEmpty) 'Lac ${lac.text.trim()}',
      if (spo2.text.trim().isNotEmpty) 'SpO2 ${spo2.text.trim()}%',
    ];

    ph.dispose();
    pco2.dispose();
    hco3.dispose();
    lac.dispose();
    spo2.dispose();

    if (ok == true && parts.isNotEmpty) {
      _updateImmediate('gas', '$sampleType: ${parts.join(', ')}');
    }
  }

  static const _commonMeds = [
    'Ampicillin',
    'Gentamicin',
    'Cefotaxime',
    'Vancomycin',
    'Meropenem',
    'Caffeine',
    'Dopamine',
    'Dobutamine',
    'Furosemide',
  ];

  // ================= Medications =================
  Future<void> _upsertMedication(
    BuildContext context, {
    int? editIndex,
  }) async {
    final existingList = p.records('med_records');
    final existing =
        (editIndex != null && editIndex < existingList.length)
            ? existingList[editIndex]
            : null;

    String category =
        (existing?['category'] ?? 'Medication IV').toString();
    final name = TextEditingController(
      text: (existing?['name'] ?? '').toString(),
    );
    final start = TextEditingController(
      text: (existing?['start'] ?? formatIsoDate(DateTime.now())).toString(),
    );
    final stop = TextEditingController(
      text: (existing?['stop'] ?? '').toString(),
    );
    final notes = TextEditingController(
      text: (existing?['notes'] ?? '').toString(),
    );

    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(existing == null ? 'Add medication' : 'Edit medication'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (existing == null) ...[
                  Wrap(spacing: 6, runSpacing: 4, children: [
                    for (final m in _commonMeds)
                      ActionChip(
                        label: Text(m, style: const TextStyle(fontSize: 11.5)),
                        onPressed: () => name.text = m,
                      ),
                  ]),
                  const SizedBox(height: 10),
                ],
                DropdownButtonFormField<String>(
                  initialValue: const [
                    'Medication IV',
                    'Medication Oral',
                    'Nebulizer',
                    'Infusion',
                  ].contains(category)
                      ? category
                      : 'Medication IV',
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: const [
                    'Medication IV',
                    'Medication Oral',
                    'Nebulizer',
                    'Infusion',
                  ]
                      .map((x) => DropdownMenuItem(value: x, child: Text(x)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) category = v;
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: name,
                  decoration:
                      const InputDecoration(labelText: 'Medication name'),
                ),
                const SizedBox(height: 8),
                DatePickerTextField(
                  controller: start,
                  label: 'Start date (YYYY-MM-DD)',
                  isoDateOnly: true,
                ),
                const SizedBox(height: 8),
                DatePickerTextField(
                  controller: stop,
                  label: 'Stop date (blank if ongoing)',
                  isoDateOnly: true,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: notes,
                  decoration: const InputDecoration(labelText: 'Dose / notes'),
                  minLines: 2,
                  maxLines: 3,
                ),
              ],
            ),
          ),
        ),
        actions: [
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
    final nameVal = name.text.trim();
    final startVal = start.text.trim();
    final stopVal = stop.text.trim();
    final notesVal = notes.text.trim();
    name.dispose();
    start.dispose();
    stop.dispose();
    notes.dispose();
    if (ok == true && nameVal.isNotEmpty && startVal.isNotEmpty) {
      final items = p.records('med_records');
      final record = {
        'category': category,
        'name': nameVal,
        'start': startVal,
        'stop': stopVal,
        'notes': notesVal,
        'createdAt':
            existing?['createdAt'] ?? DateTime.now().millisecondsSinceEpoch,
      };
      if (editIndex != null && editIndex < items.length) {
        items[editIndex] = record;
      } else {
        items.add(record);
      }
      _saveRecords('med_records', items);
    }
  }

  Widget _medicationTab(BuildContext context) {
    final items = p.records('med_records');
    return Column(children: [
      SectionCard(
        title: 'Medication Records',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (items.isEmpty) _txt(''),
          for (var i = items.length - 1; i >= 0; i--)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  onTap: readOnly
                      ? null
                      : () => _upsertMedication(context, editIndex: i),
                  title: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('${items[i]['name'] ?? ''}'),
                      if (isLongDurationOngoingMed(items[i]))
                        const StatusChip(
                          '≥7d · Review duration',
                          Color(0xFFE8A317),
                          icon: Icons.schedule,
                        ),
                    ],
                  ),
                  subtitle: Text(
                    '${items[i]['category'] ?? ''} · Start: ${items[i]['start'] ?? '-'} · Stop: ${(items[i]['stop'] ?? '').toString().isEmpty ? 'Ongoing' : items[i]['stop']}\n${medicationDuration(items[i])}${(items[i]['notes'] ?? '').toString().isEmpty ? '' : '\n${items[i]['notes']}'}',
                  ),
                  isThreeLine: true,
                  trailing: readOnly
                      ? null
                      : PopupMenuButton<String>(
                          onSelected: (v) {
                            final next = p.records('med_records');
                            if (i >= next.length) return;
                            if (v == 'complete') {
                              next[i]['stop'] =
                                  DateTime.now().toString().substring(0, 10);
                              _saveRecords('med_records', next);
                            } else if (v == 'delete') {
                              next.removeAt(i);
                              _saveRecords('med_records', next);
                            }
                          },
                          itemBuilder: (_) => [
                            if ((items[i]['stop'] ?? '').toString().isEmpty)
                              const PopupMenuItem(
                                value: 'complete',
                                child: Text('Mark completed'),
                              ),
                            const PopupMenuItem(
                              value: 'delete',
                              child: Text('Delete'),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          if (!readOnly)
            TextButton.icon(
              onPressed: () => _upsertMedication(context),
              icon: const Icon(Icons.add),
              label: const Text('Add medication'),
            ),
        ]),
      ),
      const SizedBox(height: 12),
      if (p.lines('meds').isNotEmpty)
        _listCard(context, 'Previous medication notes', 'meds'),
      if (p.g('abx').trim().isNotEmpty)
        SectionCard(
          title: 'Previous antibiotic notes',
          child: _field('abx', 'Legacy notes', lines: 3),
        ),
    ]);
  }

  // ================= Ventilation =================
  Widget _ventTab() {
    final type = p.g('vent_type');
    final isVent = type == 'Ventilator';
    final isCpap = type == 'CPAP';
    final isNasal = type == 'Nasal Cannula' || type == 'High Flow';
    return SectionCard(
      title: 'Respiratory Support',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _label('Type of support'),
        _choice('vent_type', [
          'Ventilator',
          'CPAP',
          'High Flow',
          'Nasal Cannula',
          'Head Box',
          'Room Air',
        ]),
        const SizedBox(height: 14),
        if (isVent) ...[
          _field('vent_mode', 'Mode', hint: 'e.g. SIMV / AC / PSV'),
          _field('vent_pip', 'PIP'),
          _field('vent_peep', 'PEEP'),
          _field('vent_fio2', 'FiO2 (%)'),
          _field('vent_rate', 'Rate / min'),
        ] else if (isCpap) ...[
          _field('vent_peep', 'PEEP'),
          _field('vent_fio2', 'FiO2 (%)'),
        ] else if (isNasal) ...[
          _field('vent_flow', 'Flow (L/min)'),
          _field('vent_fio2', 'FiO2 (%)'),
        ] else if (type == 'Head Box') ...[
          _field('vent_fio2', 'FiO2 (%)'),
        ] else if (type == 'Room Air') ...[
          const Text('Room air — no supplemental oxygen.'),
        ] else ...[
          const Text(
            'Select the current respiratory support to show its relevant settings.',
          ),
        ],
        const SizedBox(height: 8),
        _field('vent_notes', 'Notes', lines: 3),
      ]),
    );
  }

  static const _commonConnections = [
    'UVC',
    'UAC',
    'PICC',
    'ETT',
    'NGT / Ryle',
    'Peripheral IV',
    'Chest Tube',
    'Foley Catheter',
  ];

  // ================= Connections =================
  Future<void> _upsertConnection(
    BuildContext context, {
    int? editIndex,
  }) async {
    final existingList = p.records('connections');
    final existing =
        (editIndex != null && editIndex < existingList.length)
            ? existingList[editIndex]
            : null;

    final type = TextEditingController(
      text: (existing?['type'] ?? '').toString(),
    );
    final size = TextEditingController(
      text: (existing?['size'] ?? '').toString(),
    );
    final secured = TextEditingController(
      text: (existing?['secured'] ?? '').toString(),
    );
    final date = TextEditingController(
      text: (existing?['date'] ?? formatShortDate(DateTime.now())).toString(),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(existing == null
            ? 'Add connection / line'
            : 'Edit connection / line'),
        content: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (existing == null) ...[
                  Wrap(spacing: 6, runSpacing: 4, children: [
                    for (final c in _commonConnections)
                      ActionChip(
                        label: Text(c, style: const TextStyle(fontSize: 11.5)),
                        onPressed: () => type.text = c,
                      ),
                  ]),
                  const SizedBox(height: 10),
                ],
                TextField(
                  controller: type,
                  decoration: const InputDecoration(
                      labelText: 'Connection type (any type)'),
                ),
                const SizedBox(height: 8),
                TextField(
                    controller: size,
                    decoration: const InputDecoration(labelText: 'Size')),
                const SizedBox(height: 8),
                TextField(
                  controller: secured,
                  decoration:
                      const InputDecoration(labelText: 'Secured / fixed at'),
                ),
                const SizedBox(height: 8),
                DatePickerTextField(
                  controller: date,
                  label: 'Insertion date',
                ),
              ],
            ),
          ),
        ),
        actions: [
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
    final typeVal = type.text.trim();
    final sizeVal = size.text.trim();
    final secVal = secured.text.trim();
    final dateVal = date.text.trim();
    type.dispose();
    size.dispose();
    secured.dispose();
    date.dispose();
    if (ok == true && typeVal.isNotEmpty) {
      final items = p.records('connections');
      final record = {
        'type': typeVal,
        'size': sizeVal,
        'secured': secVal,
        'date': dateVal,
        'createdAt':
            existing?['createdAt'] ?? DateTime.now().millisecondsSinceEpoch,
      };
      if (editIndex != null && editIndex < items.length) {
        items[editIndex] = record;
      } else {
        items.add(record);
      }
      _saveRecords('connections', items);
    }
  }

  Widget _connectionTab(BuildContext context) {
    final items = p.records('connections');
    return SectionCard(
      title: 'Connections / Lines',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (items.isEmpty) _txt(''),
        for (var i = 0; i < items.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              child: ListTile(
                onTap: readOnly
                    ? null
                    : () => _upsertConnection(context, editIndex: i),
                title: Text((items[i]['type'] ?? '').toString()),
                subtitle: Text(
                  'Size: ${items[i]['size'] ?? '-'}   |   Secured at: ${items[i]['secured'] ?? '-'}   |   Insertion date: ${items[i]['date'] ?? '-'}',
                ),
                trailing: readOnly
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () {
                          final next = p.records('connections')..removeAt(i);
                          _saveRecords('connections', next);
                        },
                      ),
              ),
            ),
          ),
        if (!readOnly)
          TextButton.icon(
            onPressed: () => _upsertConnection(context),
            icon: const Icon(Icons.add),
            label: const Text('Add connection'),
          ),
      ]),
    );
  }

  // ================= Feeding =================
  Widget _feedTab() => SectionCard(
        title: 'Feeding',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _label('Feeding status / route'),
          _choice(
            'feed_route',
            ['NPO', 'Oral feeding', 'Ryle tube', 'Gastric tube'],
          ),
          const SizedBox(height: 14),
          _field('feed_milk', 'Milk type', hint: 'Breast milk / Formula / ...'),
          if (!readOnly) ...[
            Wrap(spacing: 6, runSpacing: 4, children: [
              for (final m in const [
                'EBM',
                'Preterm Formula',
                'Standard Formula',
                'Fortified EBM',
                'TPN',
              ])
                ActionChip(
                  label: Text(m, style: const TextStyle(fontSize: 11.5)),
                  onPressed: () => _updateImmediate('feed_milk', m),
                ),
            ]),
            const SizedBox(height: 10),
          ],
          _field('feed_amount', 'Quantity', hint: 'e.g. 15 ml'),
          _field('feed_freq', 'Interval', hint: 'e.g. every 3 hours'),
          if (!readOnly) ...[
            Wrap(spacing: 6, runSpacing: 4, children: [
              for (final f in const ['q2h', 'q3h', 'q4h', 'Continuous'])
                ActionChip(
                  label: Text(f, style: const TextStyle(fontSize: 11.5)),
                  onPressed: () => _updateImmediate('feed_freq', f),
                ),
            ]),
            const SizedBox(height: 10),
          ],
          _field('feed_notes', 'Notes', lines: 3),
        ]),
      );

  // ================= Imaging =================
  Future<void> _addImaging(BuildContext context) async {
    String kind = 'Echo';
    final date = TextEditingController(
      text: DateTime.now().toString().substring(0, 16),
    );
    final result = TextEditingController();
    final notes = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Add imaging'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              initialValue: kind,
              decoration: const InputDecoration(labelText: 'Study'),
              items: const [
                'Echo',
                'Transfontanelle',
                'Renal',
                'CT',
                'Ultrasound',
                'Other',
              ]
                  .map((x) => DropdownMenuItem(value: x, child: Text(x)))
                  .toList(),
              onChanged: (v) {
                if (v != null) kind = v;
              },
            ),
            const SizedBox(height: 8),
            TextField(
              controller: date,
              decoration: const InputDecoration(labelText: 'Date / time'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: result,
              decoration: const InputDecoration(labelText: 'Findings / result'),
              minLines: 2,
              maxLines: 4,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: notes,
              decoration: const InputDecoration(labelText: 'Notes'),
              minLines: 2,
              maxLines: 3,
            ),
          ]),
        ),
        actions: [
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
    final dateVal = date.text.trim();
    final resVal = result.text.trim();
    final notesVal = notes.text.trim();
    date.dispose();
    result.dispose();
    notes.dispose();
    if (ok == true && (resVal.isNotEmpty || kind.isNotEmpty)) {
      final items = p.records('imaging_records')
        ..add({
          'type': kind,
          'date': dateVal,
          'result': resVal,
          'notes': notesVal,
          'createdAt': DateTime.now().millisecondsSinceEpoch,
        });
      _saveRecords('imaging_records', items);
    }
  }

  Widget _imagingTab(BuildContext context) {
    final items = p.records('imaging_records');
    return SectionCard(
      title: 'Imaging',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (items.isEmpty) _txt(''),
        for (var i = items.length - 1; i >= 0; i--)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              child: ListTile(
                title: Text('${items[i]['type'] ?? 'Study'}'),
                subtitle: Text(
                  '${items[i]['date'] ?? ''}\n${items[i]['result'] ?? ''}${(items[i]['notes'] ?? '').toString().isEmpty ? '' : '\nNotes: ${items[i]['notes']}'}',
                ),
                isThreeLine: true,
                trailing: readOnly
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () {
                          final next = p.records('imaging_records')..removeAt(i);
                          _saveRecords('imaging_records', next);
                        },
                      ),
              ),
            ),
          ),
        if (!readOnly)
          TextButton.icon(
            onPressed: () => _addImaging(context),
            icon: const Icon(Icons.add),
            label: const Text('Add imaging study'),
          ),
        if (p.g('imaging').trim().isNotEmpty) ...[
          const Divider(),
          const Text('Previous notes',
              style: TextStyle(fontWeight: FontWeight.w700)),
          _field('imaging', 'Legacy imaging notes', lines: 4),
        ],
      ]),
    );
  }

  // ================= Cultures =================
  Future<void> _addCulture(BuildContext context) async {
    String type = 'Blood';
    final date = TextEditingController(
      text: DateTime.now().toString().substring(0, 16),
    );
    final result = TextEditingController();
    final notes = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Add culture'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              initialValue: type,
              decoration: const InputDecoration(labelText: 'Culture type'),
              items: const [
                'Blood',
                'Urine',
                'CSF',
                'Tracheal aspirate',
                'Other',
              ]
                  .map((x) => DropdownMenuItem(value: x, child: Text(x)))
                  .toList(),
              onChanged: (v) {
                if (v != null) type = v;
              },
            ),
            const SizedBox(height: 8),
            TextField(
              controller: date,
              decoration:
                  const InputDecoration(labelText: 'Collection date / time'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: result,
              decoration: const InputDecoration(labelText: 'Result'),
              minLines: 2,
              maxLines: 4,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: notes,
              decoration: const InputDecoration(labelText: 'Notes'),
              minLines: 2,
              maxLines: 3,
            ),
          ]),
        ),
        actions: [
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
    final dateVal = date.text.trim();
    final resVal = result.text.trim();
    final notesVal = notes.text.trim();
    date.dispose();
    result.dispose();
    notes.dispose();
    if (ok == true) {
      final items = p.records('cultures')
        ..add({
          'type': type,
          'date': dateVal,
          'result': resVal,
          'notes': notesVal,
          'createdAt': DateTime.now().millisecondsSinceEpoch,
        });
      _saveRecords('cultures', items);
    }
  }

  Widget _cultureTab(BuildContext context) {
    final items = p.records('cultures');
    return SectionCard(
      title: 'Cultures',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (items.isEmpty) _txt(''),
        for (var i = items.length - 1; i >= 0; i--)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              child: ListTile(
                title: Text('${items[i]['type'] ?? 'Culture'} culture'),
                subtitle: Text(
                  '${items[i]['date'] ?? ''}\n${items[i]['result'] ?? 'Pending'}${(items[i]['notes'] ?? '').toString().isEmpty ? '' : '\nNotes: ${items[i]['notes']}'}',
                ),
                isThreeLine: true,
                trailing: readOnly
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () {
                          final next = p.records('cultures')..removeAt(i);
                          _saveRecords('cultures', next);
                        },
                      ),
              ),
            ),
          ),
        if (!readOnly)
          TextButton.icon(
            onPressed: () => _addCulture(context),
            icon: const Icon(Icons.add),
            label: const Text('Add culture'),
          ),
        if (p.g('abx').trim().isNotEmpty) ...[
          const Divider(),
          const Text('Previous antibiotic / culture notes',
              style: TextStyle(fontWeight: FontWeight.w700)),
          _field('abx', 'Legacy notes', lines: 3),
        ],
      ]),
    );
  }

  // ================= Blood Products =================
  Future<void> _addBloodProduct(BuildContext context) async {
    String type = 'PRBCs';
    final date = TextEditingController(
      text: DateTime.now().toString().substring(0, 16),
    );
    final volume = TextEditingController();
    final notes = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Add blood product'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              initialValue: type,
              decoration: const InputDecoration(labelText: 'Product'),
              items: const ['PRBCs', 'FFP', 'Platelets', 'Other']
                  .map((x) => DropdownMenuItem(value: x, child: Text(x)))
                  .toList(),
              onChanged: (v) {
                if (v != null) type = v;
              },
            ),
            const SizedBox(height: 8),
            TextField(
              controller: date,
              decoration: const InputDecoration(labelText: 'Date / time'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: volume,
              decoration: const InputDecoration(labelText: 'Volume (ml)'),
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: notes,
              decoration: const InputDecoration(labelText: 'Notes'),
              minLines: 2,
              maxLines: 3,
            ),
          ]),
        ),
        actions: [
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
    final dateVal = date.text.trim();
    final volVal = volume.text.trim();
    final notesVal = notes.text.trim();
    date.dispose();
    volume.dispose();
    notes.dispose();
    if (ok == true) {
      final items = p.records('blood_products')
        ..add({
          'type': type,
          'date': dateVal,
          'volume': volVal,
          'notes': notesVal,
          'createdAt': DateTime.now().millisecondsSinceEpoch,
        });
      _saveRecords('blood_products', items);
    }
  }

  Widget _bloodProductsTab(BuildContext context) {
    final items = p.records('blood_products');
    return SectionCard(
      title: 'Blood Products',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (items.isEmpty) _txt(''),
        for (var i = items.length - 1; i >= 0; i--)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              child: ListTile(
                title: Text(
                    '${items[i]['type'] ?? 'Product'} — ${items[i]['volume'] ?? '-'} ml'),
                subtitle: Text(
                  '${items[i]['date'] ?? ''}${(items[i]['notes'] ?? '').toString().isEmpty ? '' : '\n${items[i]['notes']}'}',
                ),
                trailing: readOnly
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () {
                          final next = p.records('blood_products')..removeAt(i);
                          _saveRecords('blood_products', next);
                        },
                      ),
              ),
            ),
          ),
        if (!readOnly)
          TextButton.icon(
            onPressed: () => _addBloodProduct(context),
            icon: const Icon(Icons.add),
            label: const Text('Add blood product'),
          ),
      ]),
    );
  }

  // ================= Timeline =================
  Widget _timelineTab(BuildContext context) {
    final entries = <Map<String, dynamic>>[];
    void addRecords(
      String key,
      String label,
      String Function(Map<String, dynamic>) detail,
    ) {
      for (final r in p.records(key)) {
        entries.add({
          'label': label,
          'detail': detail(r),
          'date': (r['date'] ?? r['timestamp'] ?? '').toString(),
          'sort': (r['createdAt'] is num ? r['createdAt'] as num : 0),
        });
      }
    }

    addRecords('events', 'Event',
        (r) => '${r['event'] ?? ''} ${r['action'] ?? ''}'.trim());
    addRecords('follow_ups', 'Follow Up', (r) => (r['note'] ?? '').toString());
    addRecords(
      'connections',
      'Connection',
      (r) => '${r['type'] ?? ''} — ${r['size'] ?? ''} — Fixed at ${r['secured'] ?? ''}',
    );
    addRecords('imaging_records', 'Imaging',
        (r) => '${r['type'] ?? ''}: ${r['result'] ?? ''}');
    addRecords('cultures', 'Culture',
        (r) => '${r['type'] ?? ''}: ${r['result'] ?? 'Pending'}');
    addRecords('blood_products', 'Blood Product',
        (r) => '${r['type'] ?? ''} — ${r['volume'] ?? ''} ml');
    for (final line in p.lines('labs')) {
      final parts = line.split('|');
      entries.add({
        'label': 'Lab',
        'detail': '${parts.first}: ${parts.length > 1 ? parts[1] : ''}',
        'date': parts.length > 2 ? parts[2] : '',
        'sort': 0,
      });
    }
    entries.sort((a, b) => (b['sort'] as num).compareTo(a['sort'] as num));

    return SectionCard(
      title: 'Patient Timeline',
      trailing: TextButton.icon(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PatientAuditLogPage(
              patientId: p.id,
              patientName: p.g('name'),
            ),
          ),
        ),
        icon: const Icon(Icons.history_edu_outlined, size: 16),
        label: const Text('Full Audit Trail'),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (p.g('admission_date').isNotEmpty)
          ListTile(
            leading: const Icon(Icons.login, color: MC.blue),
            title: const Text('Admission'),
            subtitle: Text(p.g('admission_date')),
          ),
        if (entries.isEmpty) _txt('No timeline entries yet.'),
        for (final e in entries)
          ListTile(
            dense: true,
            leading: const Icon(Icons.circle, size: 9, color: MC.blue),
            title: Text(e['label'] as String),
            subtitle: Text('${e['date']}\n${e['detail']}'),
          ),
      ]),
    );
  }

  // ================= Events =================
  Future<void> _addEvent(BuildContext context) async {
    final event = TextEditingController();
    final date = TextEditingController(
      text: DateTime.now().toString().substring(0, 16),
    );
    final action = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Add event'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: event,
              decoration:
                  const InputDecoration(labelText: 'Event / observation'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: date,
              decoration: const InputDecoration(labelText: 'Date / time'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: action,
              decoration: const InputDecoration(labelText: 'Action taken'),
              maxLines: 2,
            ),
          ]),
        ),
        actions: [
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
    final eventVal = event.text.trim();
    final dateVal = date.text.trim();
    final actionVal = action.text.trim();
    event.dispose();
    date.dispose();
    action.dispose();
    if (ok == true && eventVal.isNotEmpty) {
      final items = p.records('events')
        ..add({
          'event': eventVal,
          'date': dateVal,
          'action': actionVal,
          'createdAt': DateTime.now().millisecondsSinceEpoch,
        });
      _saveRecords('events', items);
    }
  }

  Widget _eventTab(BuildContext context) {
    final items = p.records('events');
    return SectionCard(
      title: 'Events',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (items.isEmpty) _txt(''),
        for (var i = items.length - 1; i >= 0; i--)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              child: ListTile(
                title: Text((items[i]['event'] ?? '').toString()),
                subtitle: Text(
                  '${items[i]['date'] ?? ''}\nAction: ${items[i]['action'] ?? '-'}',
                ),
                isThreeLine: true,
                trailing: readOnly
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () {
                          final next = p.records('events')..removeAt(i);
                          _saveRecords('events', next);
                        },
                      ),
              ),
            ),
          ),
        if (!readOnly)
          TextButton.icon(
            onPressed: () => _addEvent(context),
            icon: const Icon(Icons.add),
            label: const Text('Add event'),
          ),
      ]),
    );
  }

  // ================= Follow Up (with Due Time & Reminder Support) =================
  Future<void> _addFollowUp(BuildContext context) async {
    final note = TextEditingController();
    DateTime? dueDateTime;
    int remindBeforeMin = 30;

    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, setD) => AlertDialog(
          title: const Text('Add follow-up'),
          content: SizedBox(
            width: 400,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: note,
                    autofocus: true,
                    minLines: 3,
                    maxLines: 6,
                    decoration: const InputDecoration(
                      labelText: 'Follow-up note',
                      hintText: 'Write the patient follow-up...',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final now = DateTime.now();
                          final pickedDate = await showDatePicker(
                            context: d,
                            initialDate: dueDateTime ?? now,
                            firstDate: now.subtract(const Duration(days: 1)),
                            lastDate: now.add(const Duration(days: 365)),
                          );
                          if (pickedDate == null || !d.mounted) return;
                          final pickedTime = await showTimePicker(
                            context: d,
                            initialTime: dueDateTime != null
                                ? TimeOfDay.fromDateTime(dueDateTime!)
                                : TimeOfDay.fromDateTime(
                                    now.add(const Duration(hours: 1)),
                                  ),
                          );
                          if (pickedTime == null) return;
                          setD(() {
                            dueDateTime = DateTime(
                              pickedDate.year,
                              pickedDate.month,
                              pickedDate.day,
                              pickedTime.hour,
                              pickedTime.minute,
                            );
                          });
                        },
                        icon: const Icon(Icons.alarm_add_outlined, size: 18),
                        label: Text(
                          dueDateTime == null
                              ? 'Set reminder time (optional)'
                              : 'Due: ${_formatStamp(dueDateTime!)}',
                        ),
                      ),
                    ),
                    if (dueDateTime != null)
                      IconButton(
                        tooltip: 'Clear reminder',
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => setD(() => dueDateTime = null),
                      ),
                  ]),
                  if (dueDateTime != null) ...[
                    const SizedBox(height: 10),
                    DropdownButtonFormField<int>(
                      initialValue: remindBeforeMin,
                      decoration:
                          const InputDecoration(labelText: 'Remind before'),
                      items: const [
                        DropdownMenuItem(value: 0, child: Text('At due time')),
                        DropdownMenuItem(
                            value: 15, child: Text('15 minutes before')),
                        DropdownMenuItem(
                            value: 30, child: Text('30 minutes before')),
                        DropdownMenuItem(
                            value: 60, child: Text('1 hour before')),
                        DropdownMenuItem(
                            value: -1, child: Text('No notification')),
                      ],
                      onChanged: (v) {
                        if (v != null) setD(() => remindBeforeMin = v);
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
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
      ),
    );
    final noteVal = note.text.trim();
    note.dispose();
    if (ok == true && noteVal.isNotEmpty) {
      final now = DateTime.now();
      final item = <String, dynamic>{
        'id': 'fu_${now.millisecondsSinceEpoch}',
        'note': noteVal,
        'timestamp': _formatStamp(now),
        'createdAt': now.millisecondsSinceEpoch,
        'by': appState.currentUserName,
        'done': false,
        if (dueDateTime != null) 'dueAtMs': dueDateTime!.millisecondsSinceEpoch,
        if (dueDateTime != null) 'remindBeforeMin': remindBeforeMin,
      };
      final items = p.records('follow_ups')..add(item);
      _saveRecords('follow_ups', items);
    }
  }

  Widget _followUpTab(BuildContext context) {
    final items = p.records('follow_ups');
    // Sort newest first while keeping index mapping cleanly by storing sorted list on save.
    items.sort(
      (a, b) =>
          ((b['createdAt'] ?? 0) as num).compareTo((a['createdAt'] ?? 0) as num),
    );
    final nowMs = DateTime.now().millisecondsSinceEpoch;

    return SectionCard(
      title: 'Follow Up',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (items.isEmpty) _txt(''),
        for (var i = 0; i < items.length; i++)
          Builder(builder: (_) {
            final item = items[i];
            final done = item['done'] == true;
            final dueRaw = item['dueAtMs'];
            final dueAtMs = dueRaw is num ? dueRaw.toInt() : null;
            final overdue = !done && dueAtMs != null && nowMs >= dueAtMs;
            final by = (item['by'] ?? '').toString().trim();

            final subtitleParts = <String>[
              if ((item['timestamp'] ?? '').toString().isNotEmpty)
                (item['timestamp'] ?? '').toString(),
              if (by.isNotEmpty) 'by $by',
              if (dueAtMs != null)
                'Due: ${_formatStamp(DateTime.fromMillisecondsSinceEpoch(dueAtMs))}',
            ];

            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  leading: Checkbox(
                    value: done,
                    onChanged: readOnly
                        ? null
                        : (checked) {
                            items[i]['done'] = checked == true;
                            _saveRecords('follow_ups', items);
                          },
                  ),
                  title: Text(
                    (item['note'] ?? '').toString(),
                    style: TextStyle(
                      decoration: done ? TextDecoration.lineThrough : null,
                      color: done ? MC.mutedOf(context) : null,
                      fontWeight: overdue ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (subtitleParts.isNotEmpty)
                        Text(
                          subtitleParts.join(' · '),
                          style: const TextStyle(fontSize: 12),
                        ),
                      if (overdue)
                        const Padding(
                          padding: EdgeInsets.only(top: 2),
                          child: StatusChip(
                            'Overdue',
                            Color(0xFFD64545),
                            icon: Icons.warning_amber_rounded,
                          ),
                        ),
                    ],
                  ),
                  trailing: readOnly
                      ? null
                      : IconButton(
                          tooltip: 'Delete follow-up',
                          icon: const Icon(Icons.close, color: Colors.red),
                          onPressed: () {
                            items.removeAt(i);
                            _saveRecords('follow_ups', items);
                          },
                        ),
                ),
              ),
            );
          }),
        if (!readOnly)
          TextButton.icon(
            onPressed: () => _addFollowUp(context),
            icon: const Icon(Icons.add),
            label: const Text('Add follow-up'),
          ),
      ]),
    );
  }

  // ================= Summary =================
  String _noteSection(String key) {
    final k = key.toLowerCase();
    if (k.startsWith('vent')) return 'Ventilation';
    if (k.startsWith('feed')) return 'Feeding';
    if (k.startsWith('med')) return 'Medications';
    if (k.startsWith('culture')) return 'Culture';
    if (k.startsWith('imaging')) return 'Imaging';
    if (k.startsWith('blood')) return 'Blood Products';
    if (k.startsWith('connection')) return 'Connections';
    return 'Other';
  }

  Map<String, List<String>> _summaryNoteGroups() {
    final groups = <String, List<String>>{};
    void add(String section, String label, String value) {
      final clean = value.trim();
      if (clean.isEmpty) return;
      groups.putIfAbsent(section, () => []).add('$label: $clean');
    }

    for (final entry in p.data.entries) {
      final key = entry.key;
      if (key.toLowerCase().contains('note') &&
          key.toLowerCase() != 'follow_ups') {
        final label = key
            .replaceAll(RegExp(r'([a-z])([A-Z])'), r'$1 $2')
            .replaceAll('_', ' ')
            .trim();
        add(_noteSection(key), label.isEmpty ? 'Notes' : label, entry.value);
      }
    }

    for (final item in p.records('med_records')) {
      add('Medications', (item['name'] ?? 'Medication').toString(),
          (item['notes'] ?? '').toString());
    }
    for (final item in p.records('imaging_records')) {
      add('Imaging', (item['type'] ?? 'Imaging').toString(),
          (item['notes'] ?? '').toString());
    }
    for (final item in p.records('cultures')) {
      add('Culture', '${item['type'] ?? 'Culture'} culture',
          (item['notes'] ?? '').toString());
    }
    for (final item in p.records('blood_products')) {
      add('Blood Products', (item['type'] ?? 'Blood product').toString(),
          (item['notes'] ?? '').toString());
    }
    return groups;
  }

  Widget _summaryNotesCard() {
    final groups = _summaryNoteGroups();
    if (groups.isEmpty) return const SizedBox.shrink();
    return SectionCard(
      title: 'Section Notes',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final entry in groups.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.key,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: MC.blue,
                    ),
                  ),
                  const SizedBox(height: 4),
                  for (final note in entry.value)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Text('• $note'),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _summary(BuildContext context) {
    final followUps = p.records('follow_ups');
    final activeFollowUps = followUps.where((f) => f['done'] != true).toList();
    final followUpText = activeFollowUps.isNotEmpty
        ? (activeFollowUps.last['note'] ?? '').toString()
        : (followUps.isEmpty
            ? 'No follow-ups yet'
            : 'All ${followUps.length} follow-up(s) completed');

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      responsiveWrap([
        _openCard(
          context,
          'Ventilation',
          9,
          _txt([
            p.g('vent_type'),
            p.g('vent_mode'),
            if (p.g('vent_pip').isNotEmpty) 'PIP ${p.g('vent_pip')}',
            if (p.g('vent_peep').isNotEmpty) 'PEEP ${p.g('vent_peep')}',
            if (p.g('vent_fio2').isNotEmpty) 'FiO2 ${p.g('vent_fio2')}',
            if (p.g('vent_flow').isNotEmpty) 'Flow ${p.g('vent_flow')}',
          ].where((e) => e.isNotEmpty).join(' · ')),
        ),
        _openCard(
          context,
          'Connections',
          10,
          _bullets(p
              .records('connections')
              .map((r) =>
                  '${r['type'] ?? ''} — Size ${r['size'] ?? '-'} — Fixed at ${r['secured'] ?? '-'}')
              .toList()),
        ),
        _openCard(
          context,
          'Feeding',
          11,
          _txt([
            p.g('feed_route'),
            p.g('feed_milk'),
            p.g('feed_amount'),
            p.g('feed_freq'),
          ].where((e) => e.isNotEmpty).join(' · ')),
        ),
        _openCard(context, 'Events', 12,
            _txt('${p.records('events').length} events')),
        _openCard(context, 'Follow Up', 13, _txt(followUpText)),
        _openCard(
          context,
          'Medications',
          8,
          _bullets([
            ...p
                .records('med_records')
                .map((r) =>
                    '${r['name']} (${r['category']}) · ${medicationDuration(r)}'),
            ...p.lines('meds'),
          ]),
        ),
        _openCard(context, 'Latest labs', 3, _labRows(false)),
        _openCard(
          context,
          'Latest gas',
          3,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _txt(p.g('gas')),
              _gasAlertChips(),
            ],
          ),
        ),
        _openCard(
          context,
          'ISBAR Handover',
          14,
          _txt(p.g('last_handover').isEmpty
              ? 'No signed shift handover yet'
              : p.g('last_handover')),
        ),
        _openCard(
          context,
          'Fluid Balance (I/O)',
          15,
          _txt(p.records('io_records').isEmpty
              ? 'Open calculators & I/O balance'
              : (p.records('io_records').last['summary'] ?? '').toString()),
        ),
        _openCard(context, 'Imaging', 4,
            _txt('${p.records('imaging_records').length} studies')),
        _openCard(context, 'Cultures', 5,
            _txt('${p.records('cultures').length} cultures')),
        _openCard(context, 'Blood Products', 6,
            _txt('${p.records('blood_products').length} records')),
        _openCard(context, 'Patient Timeline', 7,
            _txt('View chronological patient events')),
      ], maxCols: 2),
      const SizedBox(height: 12),
      _summaryNotesCard(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return switch (tab) {
      0 => _summary(context),
      1 => SectionCard(
          title: 'History',
          child: _field('history', 'Birth details, maternal history...',
              lines: 8),
        ),
      2 => SectionCard(
          title: 'Rounds',
          child: _field('rounds', 'Daily rounds notes', lines: 8),
        ),
      3 => Column(children: [
          SectionCard(
            title: 'Labs',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _labRows(true),
                if (!readOnly)
                  TextButton.icon(
                    onPressed: () => _addLab(context),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Add lab'),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Gas',
            trailing: readOnly
                ? null
                : TextButton.icon(
                    onPressed: () => _openGasQuickEntry(context),
                    icon: const Icon(Icons.bolt_outlined, size: 16),
                    label: const Text('Quick Gas Entry'),
                  ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _field('gas', 'Gas results (e.g. pH 7.35, pCO2 42, HCO3 22, Lac 1.4)',
                    lines: 3),
                _gasAlertChips(),
              ],
            ),
          ),
        ]),
      4 => _imagingTab(context),
      5 => _cultureTab(context),
      6 => _bloodProductsTab(context),
      7 => _timelineTab(context),
      8 => _medicationTab(context),
      9 => _ventTab(),
      10 => _connectionTab(context),
      11 => _feedTab(),
      12 => _eventTab(context),
      13 => _followUpTab(context),
      14 => IsbarHandoverTab(patient: p, readOnly: readOnly),
      15 => ClinicalCalculatorsTab(patient: p, readOnly: readOnly),
      _ => _ExportPrintCard(patient: p),
    };
  }
}

class _ExportPrintCard extends StatefulWidget {
  final Patient patient;
  const _ExportPrintCard({required this.patient});

  @override
  State<_ExportPrintCard> createState() => _ExportPrintCardState();
}

class _ExportPrintCardState extends State<_ExportPrintCard> {
  late final TextEditingController _chargeCtrl =
      TextEditingController(text: appState.currentUserName);
  String _shift = shiftOptions.first;

  @override
  void dispose() {
    _chargeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.patient;
    final deptName = appState.departmentName(p.deptId);
    return SectionCard(
      title: 'Export & Print Endorsement Sheet',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Print a formatted A4 landscape shift endorsement sheet for this patient or all active patients in $deptName. In the browser print dialog, choose "Save as PDF".',
          ),
          const SizedBox(height: 12),
          responsiveWrap([
            TextField(
              controller: _chargeCtrl,
              decoration:
                  const InputDecoration(labelText: 'Charge Nurse / Handed By'),
            ),
            DropdownButtonFormField<String>(
              initialValue: _shift,
              decoration: const InputDecoration(labelText: 'Shift'),
              items: [
                for (final s in shiftOptions)
                  DropdownMenuItem(value: s, child: Text(s)),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _shift = v);
              },
            ),
          ], maxCols: 2),
          const SizedBox(height: 14),
          Wrap(spacing: 10, runSpacing: 10, children: [
            FilledButton.icon(
              onPressed: () => exportPatientsForPrint(
                context,
                patients: [p],
                departmentId: p.deptId,
                chargeNurse: _chargeCtrl.text.trim(),
                shift: _shift,
              ),
              icon: const Icon(Icons.person_outline),
              label: const Text('Print this patient'),
            ),
            OutlinedButton.icon(
              onPressed: () {
                final deptActive = patientStore
                    .forDepartment(p.deptId)
                    .where((x) => !x.isArchived)
                    .toList();
                exportPatientsForPrint(
                  context,
                  patients: deptActive,
                  departmentId: p.deptId,
                  chargeNurse: _chargeCtrl.text.trim(),
                  shift: _shift,
                );
              },
              icon: const Icon(Icons.groups_outlined),
              label: Text('Print all in $deptName'),
            ),
          ]),
        ],
      ),
    );
  }
}
