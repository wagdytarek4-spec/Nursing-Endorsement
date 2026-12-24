import 'package:material_ui/material_ui.dart';
import '../../../core/clinical/clinical_alerts.dart';
import '../../../core/theme/medicus_theme.dart';
import '../../../models/patient.dart';
import '../../../models/shift_handover.dart';
import '../../../state/app_state.dart';
import '../../../state/patient_store.dart';
import '../patient_audit_log_page.dart';
import 'clinical_calculators_tab.dart';
import 'grouped_sections.dart';
import 'inline_record_sections.dart';
import 'isbar_handover_tab.dart';
import 'lab_sheet_section.dart';
import 'patient_common.dart';
import 'patient_print_exporter.dart';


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

  Widget _editDeleteButtons({
    required VoidCallback onEdit,
    required VoidCallback onDelete,
    Widget? extra,
    String editTooltip = 'Edit',
    String deleteTooltip = 'Delete',
  }) =>
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ?extra,
          IconButton(
            tooltip: editTooltip,
            icon: const Icon(Icons.edit_outlined, size: 18),
            onPressed: onEdit,
          ),
          IconButton(
            tooltip: deleteTooltip,
            icon: const Icon(Icons.delete_outline,
                size: 18, color: Colors.red),
            onPressed: onDelete,
          ),
        ],
      );

  Future<String?> _askText(BuildContext context, String title,
      {String initial = '', String confirmLabel = 'Add'}) async {
    final c = TextEditingController(text: initial);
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
            child: Text(confirmLabel),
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
              _editDeleteButtons(
                onEdit: () async {
                  final v = await _askText(
                    context,
                    'Edit $title',
                    initial: items[i],
                    confirmLabel: 'Save',
                  );
                  if (v != null && v.isNotEmpty) {
                    final next = List<String>.from(items);
                    next[i] = v;
                    _updateImmediate(key, next.join('\n'));
                  }
                },
                onDelete: () {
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
              line.split('|').length > 2 &&
              extractLabDayKey(line.split('|')[2]) != 'Undated')
          .toList();
      if (dated.isNotEmpty) {
        dated.sort((a, b) => extractLabDayKey(a.split('|')[2])
            .compareTo(extractLabDayKey(b.split('|')[2])));
        final latestDay = extractLabDayKey(dated.last.split('|')[2]);
        items.removeWhere((line) =>
            line.split('|').length > 2 &&
            extractLabDayKey(line.split('|')[2]) != latestDay);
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

  // ================= Ventilation =================
  Widget _ventTab() {
    final type = p.g('vent_type');
    final isVent = type == 'Ventilator';
    final isCpap = type == 'CPAP';
    final isNasal = type == 'Nasal Cannula';
    final isHighFlow = type == 'High Flow';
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
          'Incubator',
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
        ] else if (isHighFlow) ...[
          _field('vent_flow', 'Flow (L/min)'),
          _field('vent_fio2', 'FiO2 (%)'),
        ] else if (isNasal) ...[
          _field('vent_flow', 'Flow (L/min)'),
        ] else if (type == 'Head Box') ...[
          _field('vent_fio2', 'FiO2 (%)'),
        ] else if (type == 'Incubator') ...[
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

  // ================= Phototherapy (Connection tab) =================
  Widget _phototherapyCard(BuildContext context) {
    final devices = p.g('photo_devices');
    final curve = p.g('photo_curve');
    final isActive = devices.isNotEmpty && devices != 'Off';
    return SectionCard(
      title: 'Phototherapy (Photo)',
      trailing: isActive
          ? StatusChip(
              devices,
              const Color(0xFF0284C7),
              icon: Icons.light_mode_outlined,
            )
          : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _label('Number of devices / lights'),
        _choice('photo_devices', [
          'Off',
          '1 (Single)',
          '2 (Double)',
          '3 (Triple)',
          'Intensive',
        ]),
        const SizedBox(height: 12),
        _field(
          'photo_tsb',
          'Current Bilirubin / TSB (mg/dL)',
          hint: 'e.g. 14.2',
        ),
        const SizedBox(height: 6),
        _label('Phototherapy curve / threshold'),
        _choice('photo_curve', [
          'Below curve',
          'On photo curve',
          'Above photo curve',
          'Near exchange',
          'Exchange threshold',
        ]),
        if (curve.contains('Above') ||
            curve.contains('exchange') ||
            curve.contains('Exchange')) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: const Color(0xFFF59E0B).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.4),
              ),
            ),
            child: const Row(children: [
              Icon(Icons.warning_amber_rounded,
                  size: 16, color: Color(0xFFD97706)),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Re-check TSB closely and verify NICE jaundice chart.',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                ),
              ),
            ]),
          ),
        ],
        const SizedBox(height: 10),
        _field(
          'photo_notes',
          'Curve details / eye cover / hydration notes',
          hint: 'e.g. Start 12/12 08:00, photo line = 12, exchange = 18',
          lines: 2,
        ),
      ]),
    );
  }

  // ================= Feeding =================
  Widget _feedTab(BuildContext context) => Column(children: [
        SectionCard(
          title: 'Feeding',
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _label('Feeding status / route'),
            _choice(
              'feed_route',
              ['NPO', 'Oral feeding', 'Ryle tube', 'Gastric tube'],
            ),
            const SizedBox(height: 14),
            _field('feed_milk', 'Milk type',
                hint: 'Breast milk / Pre Nan / Formula / ...'),
            if (!readOnly) ...[
              Wrap(spacing: 6, runSpacing: 5, children: [
                for (final m in const [
                  'EBM',
                  'Fortified EBM',
                  'Pre Nan',
                  'Pre S-26',
                  'Bebelac Premature',
                  'Aptamil Premature',
                  'Nan 1',
                  'S-26 Gold',
                  'Bebelac 1',
                  'Aptamil 1',
                  'Hero Baby',
                  'LF (Lactose-Free)',
                  'HA',
                  'Pepti-Junior',
                  'Neocate',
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
        ),
        const SizedBox(height: 14),
        SectionCard(
          title: 'Feeding Advancement Plan',
          trailing: const StatusChip(
            'Escalation',
            Color(0xFFEA580C),
            icon: Icons.trending_up_rounded,
          ),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _field(
              'feed_plan_step',
              'Increase by (volume)',
              hint: 'e.g. +2 ml / +5 ml per feed',
            ),
            if (!readOnly) ...[
              Wrap(spacing: 6, runSpacing: 4, children: [
                for (final s in const ['+1 ml', '+2 ml', '+3 ml', '+5 ml', '+10 ml'])
                  ActionChip(
                    label: Text(s, style: const TextStyle(fontSize: 11.5)),
                    onPressed: () => _updateImmediate('feed_plan_step', s),
                  ),
              ]),
              const SizedBox(height: 10),
            ],
            _field(
              'feed_plan_every',
              'Every how often',
              hint: 'e.g. Every feed / Every 2 feeds / Daily',
            ),
            if (!readOnly) ...[
              Wrap(spacing: 6, runSpacing: 4, children: [
                for (final e in const [
                  'Every feed',
                  'Every 2 feeds',
                  'q12h',
                  'Daily',
                ])
                  ActionChip(
                    label: Text(e, style: const TextStyle(fontSize: 11.5)),
                    onPressed: () => _updateImmediate('feed_plan_every', e),
                  ),
              ]),
              const SizedBox(height: 10),
            ],
            _field(
              'feed_plan_target',
              'Target volume',
              hint: 'e.g. 30 ml/feed or 150 ml/kg/day',
            ),
            _field(
              'feed_plan_notes',
              'Plan criteria / hold rules',
              hint: 'e.g. Check residuals & abdominal girth before advancing',
              lines: 2,
            ),
            const SizedBox(height: 6),
            Text(
              'Note: TPN is managed under Medications → Fluids & TPN.',
              style: TextStyle(
                fontSize: 11.5,
                color: MC.mutedOf(context),
                fontStyle: FontStyle.italic,
              ),
            ),
          ]),
        ),
      ]);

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

  Widget _quickHighlightTile({
    required BuildContext context,
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required String pill,
    required int targetTab,
  }) {
    final muted = MC.mutedOf(context);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => onOpenTab(targetTab),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: color.withValues(alpha: MC.isDark(context) ? 0.22 : 0.13),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                pill,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _summary(BuildContext context) {
    final photoDev = p.g('photo_devices').trim();
    final photoTsb = p.g('photo_tsb').trim();
    final photoCurve = p.g('photo_curve').trim();
    final photoActive = photoDev.isNotEmpty && photoDev != 'Off';

    final feedMilk = p.g('feed_milk').trim();
    final feedAmt = p.g('feed_amount').trim();
    final feedFreq = p.g('feed_freq').trim();
    final feedRoute = p.g('feed_route').trim();
    final planStep = p.g('feed_plan_step').trim();
    final planEvery = p.g('feed_plan_every').trim();
    final planTarget = p.g('feed_plan_target').trim();
    final feedPill = [feedMilk, feedAmt, feedFreq]
        .where((e) => e.isNotEmpty)
        .join(' ');
    final planSummary = [
      if (feedRoute.isNotEmpty) feedRoute,
      if (planStep.isNotEmpty) planStep,
      if (planEvery.isNotEmpty) planEvery,
      if (planTarget.isNotEmpty) 'Target $planTarget',
    ].join(' · ');

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      DailyWeightCard(patient: p, readOnly: readOnly),
      const SizedBox(height: 10),
      _quickHighlightTile(
        context: context,
        icon: Icons.wb_sunny_outlined,
        color: const Color(0xFF0284C7),
        title: 'Phototherapy',
        subtitle: [
          if (photoTsb.isNotEmpty) 'TSB: $photoTsb mg/dL',
          if (photoCurve.isNotEmpty) photoCurve,
          if (photoTsb.isEmpty && photoCurve.isEmpty)
            'Tap to record Photo devices & TSB curve',
        ].join(' · '),
        pill: photoActive ? photoDev : 'Off',
        targetTab: 10,
      ),
      const SizedBox(height: 8),
      _quickHighlightTile(
        context: context,
        icon: Icons.local_drink_outlined,
        color: const Color(0xFFEA580C),
        title: 'Feeding Plan',
        subtitle: planSummary.isNotEmpty
            ? planSummary
            : 'Tap to set milk, route & advancement plan',
        pill: feedPill.isNotEmpty ? feedPill : 'Not set',
        targetTab: 11,
      ),
      const SizedBox(height: 12),
      InlineProblemListCard(patient: p, readOnly: readOnly),
      const SizedBox(height: 12),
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
        _openCard(
          context,
          'To Do',
          17,
          Builder(builder: (_) {
            final pending = p
                .records('todos')
                .where((t) => t['done'] != true)
                .toList();
            if (pending.isEmpty) return _txt('No pending To Do tasks');
            return _bullets([
              for (final t in pending.take(4))
                '${(t['priority'] ?? 'Normal') == 'Normal' ? '' : '[${t['priority']}] '}${t['task'] ?? ''}',
              if (pending.length > 4) '...and ${pending.length - 4} more',
            ]);
          }),
        ),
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
          LabSheetSection(patient: p, readOnly: readOnly),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Blood Gases',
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
          const SizedBox(height: 12),
          InlineCultureSection(
            patient: p,
            readOnly: readOnly,
            legacyNotes: p.g('abx').trim().isEmpty
                ? null
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Divider(),
                      const Text('Previous antibiotic / culture notes',
                          style: TextStyle(fontWeight: FontWeight.w700)),
                      _field('abx', 'Legacy notes', lines: 3),
                    ],
                  ),
          ),
          const SizedBox(height: 12),
          InlineBloodProductSection(patient: p, readOnly: readOnly),
        ]),
      4 => GroupedImagingTab(
          patient: p,
          readOnly: readOnly,
          legacyNotes: p.g('imaging').trim().isEmpty
              ? null
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Divider(),
                    const Text('Previous notes',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                    _field('imaging', 'Legacy imaging notes', lines: 4),
                  ],
                ),
        ),
      5 => InlineCultureSection(
          patient: p,
          readOnly: readOnly,
          legacyNotes: p.g('abx').trim().isEmpty
              ? null
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Divider(),
                    const Text('Previous antibiotic / culture notes',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                    _field('abx', 'Legacy notes', lines: 3),
                  ],
                ),
        ),
      6 => InlineBloodProductSection(patient: p, readOnly: readOnly),
      7 => _timelineTab(context),
      8 => Column(children: [
          GroupedMedicationsTab(
            patient: p,
            readOnly: readOnly,
            onOpenCalculators: () => onOpenTab(15),
          ),
          if (p.lines('meds').isNotEmpty) ...[
            const SizedBox(height: 12),
            _listCard(context, 'Previous medication notes', 'meds'),
          ],
          if (p.g('abx').trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            SectionCard(
              title: 'Previous antibiotic notes',
              child: _field('abx', 'Legacy notes', lines: 3),
            ),
          ],
        ]),
      9 => _ventTab(),
      10 => Column(children: [
          InlineConnectionSection(patient: p, readOnly: readOnly),
          const SizedBox(height: 14),
          _phototherapyCard(context),
        ]),
      11 => _feedTab(context),
      12 => InlineEventSection(patient: p, readOnly: readOnly),
      13 => InlineFollowUpSection(patient: p, readOnly: readOnly),
      14 => IsbarHandoverTab(patient: p, readOnly: readOnly),
      15 => ClinicalCalculatorsTab(patient: p, readOnly: readOnly),
      17 => Column(children: [
          InlineToDoSection(patient: p, readOnly: readOnly),
          const SizedBox(height: 14),
          InlineConsultantRoundsSection(patient: p, readOnly: readOnly),
        ]),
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
