import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import '../../../core/clinical/clinical_calculators.dart';
import '../../../core/theme/medicus_theme.dart';
import '../../../models/patient.dart';
import '../../../state/app_state.dart';
import '../../../state/patient_store.dart';
import 'patient_common.dart';

String _formatFuStamp(DateTime dt) =>
    '${dt.day.toString().padLeft(2, "0")}/${dt.month.toString().padLeft(2, "0")}/${dt.year} ${dt.hour.toString().padLeft(2, "0")}:${dt.minute.toString().padLeft(2, "0")}';

DateTime? _tryMedDate(String value) {
  final raw = value.trim();
  if (raw.isEmpty) return null;
  return DateTime.tryParse(raw) ?? DateTime.tryParse(raw.replaceFirst(' ', 'T'));
}

String _medDurationText(Map<String, dynamic> item) {
  final start = _tryMedDate((item['start'] ?? '').toString());
  if (start == null) return 'Duration not set';
  final stop = _tryMedDate((item['stop'] ?? '').toString());
  final end = stop ?? DateTime.now();
  final days = DateTime(end.year, end.month, end.day)
          .difference(DateTime(start.year, start.month, start.day))
          .inDays +
      1;
  return '${days < 1 ? 1 : days} day(s)${stop == null ? ' · ongoing' : ' · completed'}';
}

bool _isLongMed(Map<String, dynamic> item) {
  final stop = (item['stop'] ?? '').toString().trim();
  if (stop.isNotEmpty) return false;
  final start = _tryMedDate((item['start'] ?? '').toString());
  if (start == null) return false;
  final now = DateTime.now();
  final days = DateTime(now.year, now.month, now.day)
          .difference(DateTime(start.year, start.month, start.day))
          .inDays +
      1;
  return days >= 7;
}

Widget _inlinePanel(BuildContext context, {required String title, required Widget child}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 10, bottom: 10),
    child: Material(
      color: isDark ? const Color(0xFF162238) : const Color(0xFFF4F8FC),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: MC.accentOf(context).withValues(alpha: 0.35),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
                color: MC.headingOf(context),
              ),
            ),
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    ),
  );
}

Widget _rowActions({
  required VoidCallback onEdit,
  required VoidCallback onDelete,
  Widget? extra,
}) =>
    Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ?extra,
        IconButton(
          tooltip: 'Edit',
          icon: const Icon(Icons.edit_outlined, size: 18),
          onPressed: onEdit,
        ),
        IconButton(
          tooltip: 'Delete',
          icon: const Icon(Icons.delete_outline, size: 18, color: Colors.red),
          onPressed: onDelete,
        ),
      ],
    );

void _saveRecs(Patient p, String key, List<Map<String, dynamic>> values) {
  patientStore.updateField(p, key, jsonEncode(values), immediate: true);
}

// ================= Medications =================
class InlineMedicationSection extends StatefulWidget {
  final Patient patient;
  final bool readOnly;
  const InlineMedicationSection({
    super.key,
    required this.patient,
    this.readOnly = false,
  });

  @override
  State<InlineMedicationSection> createState() =>
      _InlineMedicationSectionState();
}

class _InlineMedicationSectionState extends State<InlineMedicationSection> {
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
  static const _categories = [
    'Medication IV',
    'Medication Oral',
    'Nebulizer',
    'Infusion',
  ];

  bool _formOpen = false;
  int? _editIndex;
  String _category = 'Medication IV';
  final _name = TextEditingController();
  final _start = TextEditingController();
  final _stop = TextEditingController();
  final _notes = TextEditingController();

  Patient get p => widget.patient;

  @override
  void dispose() {
    _name.dispose();
    _start.dispose();
    _stop.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _openForm({int? editIndex}) {
    final items = p.records('med_records');
    final existing =
        (editIndex != null && editIndex < items.length) ? items[editIndex] : null;
    final prevCat = (existing?['category'] ?? '').toString();
    setState(() {
      _formOpen = true;
      _editIndex = editIndex;
      _category = _categories.contains(prevCat) ? prevCat : 'Medication IV';
      _name.text = (existing?['name'] ?? '').toString();
      _start.text =
          (existing?['start'] ?? formatIsoDate(DateTime.now())).toString();
      _stop.text = (existing?['stop'] ?? '').toString();
      _notes.text = (existing?['notes'] ?? '').toString();
    });
  }

  void _closeForm() => setState(() {
        _formOpen = false;
        _editIndex = null;
      });

  void _save() {
    final nameVal = _name.text.trim();
    if (nameVal.isEmpty) return;
    final items = p.records('med_records');
    final existing = (_editIndex != null && _editIndex! < items.length)
        ? items[_editIndex!]
        : null;
    final record = <String, dynamic>{
      'category': _category,
      'name': nameVal,
      'start': _start.text.trim(),
      'stop': _stop.text.trim(),
      'notes': _notes.text.trim(),
      'createdAt':
          existing?['createdAt'] ?? DateTime.now().millisecondsSinceEpoch,
    };
    if (_editIndex != null && _editIndex! < items.length) {
      items[_editIndex!] = record;
    } else {
      items.add(record);
    }
    _saveRecs(p, 'med_records', items);
    _closeForm();
  }

  @override
  Widget build(BuildContext context) {
    final items = p.records('med_records');
    return SectionCard(
      title: 'Medication Records',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (items.isEmpty && !_formOpen)
            const Text('No data yet', style: TextStyle(color: MC.muted)),
          for (var i = items.length - 1; i >= 0; i--)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  onTap: widget.readOnly ? null : () => _openForm(editIndex: i),
                  title: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('${items[i]['name'] ?? ''}'),
                      if (_isLongMed(items[i]))
                        const StatusChip(
                          '≥7d · Review duration',
                          Color(0xFFE8A317),
                          icon: Icons.schedule,
                        ),
                    ],
                  ),
                  subtitle: Text(
                    '${items[i]['category'] ?? ''} · Start: ${items[i]['start'] ?? '-'} · Stop: ${(items[i]['stop'] ?? '').toString().isEmpty ? 'Ongoing' : items[i]['stop']}\n${_medDurationText(items[i])}${(items[i]['notes'] ?? '').toString().isEmpty ? '' : '\n${items[i]['notes']}'}',
                  ),
                  isThreeLine: true,
                  trailing: widget.readOnly
                      ? null
                      : _rowActions(
                          extra: (items[i]['stop'] ?? '').toString().isEmpty
                              ? IconButton(
                                  tooltip: 'Mark completed',
                                  icon: const Icon(
                                    Icons.check_circle_outline,
                                    size: 18,
                                    color: Color(0xFF1FA37A),
                                  ),
                                  onPressed: () {
                                    final next = p.records('med_records');
                                    if (i >= next.length) return;
                                    next[i]['stop'] = DateTime.now()
                                        .toString()
                                        .substring(0, 10);
                                    _saveRecs(p, 'med_records', next);
                                  },
                                )
                              : null,
                          onEdit: () => _openForm(editIndex: i),
                          onDelete: () {
                            final next = p.records('med_records');
                            if (i >= next.length) return;
                            next.removeAt(i);
                            _saveRecs(p, 'med_records', next);
                          },
                        ),
                ),
              ),
            ),
          if (!widget.readOnly)
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: _formOpen
                  ? _inlinePanel(
                      context,
                      title: _editIndex == null
                          ? 'Add medication'
                          : 'Edit medication',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_editIndex == null) ...[
                            Wrap(spacing: 6, runSpacing: 4, children: [
                              for (final m in _commonMeds)
                                ActionChip(
                                  label: Text(m,
                                      style: const TextStyle(fontSize: 11.5)),
                                  onPressed: () =>
                                      setState(() => _name.text = m),
                                ),
                            ]),
                            const SizedBox(height: 10),
                          ],
                          DropdownButtonFormField<String>(
                            initialValue: _category,
                            decoration:
                                const InputDecoration(labelText: 'Category'),
                            items: _categories
                                .map((x) => DropdownMenuItem(
                                    value: x, child: Text(x)))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setState(() => _category = v);
                            },
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _name,
                            decoration: const InputDecoration(
                                labelText: 'Medication name'),
                          ),
                          const SizedBox(height: 8),
                          Row(children: [
                            Expanded(
                              child: DatePickerTextField(
                                controller: _start,
                                label: 'Start date (YYYY-MM-DD)',
                                isoDateOnly: true,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: DatePickerTextField(
                                controller: _stop,
                                label: 'Stop date (optional)',
                                isoDateOnly: true,
                              ),
                            ),
                          ]),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _notes,
                            decoration: const InputDecoration(
                                labelText: 'Dose / notes'),
                            minLines: 2,
                            maxLines: 3,
                          ),
                          const SizedBox(height: 10),
                          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                            TextButton(
                              onPressed: _closeForm,
                              child: const Text('Cancel'),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              onPressed: _save,
                              child: const Text('Save'),
                            ),
                          ]),
                        ],
                      ),
                    )
                  : TextButton.icon(
                      onPressed: () => _openForm(),
                      icon: const Icon(Icons.add),
                      label: const Text('Add medication'),
                    ),
            ),
        ],
      ),
    );
  }
}

// ================= Connections =================
class InlineConnectionSection extends StatefulWidget {
  final Patient patient;
  final bool readOnly;
  const InlineConnectionSection({
    super.key,
    required this.patient,
    this.readOnly = false,
  });

  @override
  State<InlineConnectionSection> createState() =>
      _InlineConnectionSectionState();
}

class _InlineConnectionSectionState extends State<InlineConnectionSection> {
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

  bool _formOpen = false;
  int? _editIndex;
  final _type = TextEditingController();
  final _size = TextEditingController();
  final _secured = TextEditingController();
  final _date = TextEditingController();

  Patient get p => widget.patient;

  @override
  void dispose() {
    _type.dispose();
    _size.dispose();
    _secured.dispose();
    _date.dispose();
    super.dispose();
  }

  void _openForm({int? editIndex}) {
    final items = p.records('connections');
    final existing =
        (editIndex != null && editIndex < items.length) ? items[editIndex] : null;
    setState(() {
      _formOpen = true;
      _editIndex = editIndex;
      _type.text = (existing?['type'] ?? '').toString();
      _size.text = (existing?['size'] ?? '').toString();
      _secured.text = (existing?['secured'] ?? '').toString();
      _date.text =
          (existing?['date'] ?? formatShortDate(DateTime.now())).toString();
    });
  }

  void _closeForm() => setState(() {
        _formOpen = false;
        _editIndex = null;
      });

  void _save() {
    final typeVal = _type.text.trim();
    if (typeVal.isEmpty) return;
    final items = p.records('connections');
    final existing = (_editIndex != null && _editIndex! < items.length)
        ? items[_editIndex!]
        : null;
    final record = <String, dynamic>{
      'type': typeVal,
      'size': _size.text.trim(),
      'secured': _secured.text.trim(),
      'date': _date.text.trim(),
      'createdAt':
          existing?['createdAt'] ?? DateTime.now().millisecondsSinceEpoch,
    };
    if (_editIndex != null && _editIndex! < items.length) {
      items[_editIndex!] = record;
    } else {
      items.add(record);
    }
    _saveRecs(p, 'connections', items);
    _closeForm();
  }

  @override
  Widget build(BuildContext context) {
    final items = p.records('connections');
    return SectionCard(
      title: 'Connections / Lines',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (items.isEmpty && !_formOpen)
            const Text('No data yet', style: TextStyle(color: MC.muted)),
          for (var i = 0; i < items.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  onTap: widget.readOnly ? null : () => _openForm(editIndex: i),
                  title: Text((items[i]['type'] ?? '').toString()),
                  subtitle: Text(
                    'Size: ${items[i]['size'] ?? '-'}   |   Secured at: ${items[i]['secured'] ?? '-'}   |   Insertion date: ${items[i]['date'] ?? '-'}',
                  ),
                  trailing: widget.readOnly
                      ? null
                      : _rowActions(
                          onEdit: () => _openForm(editIndex: i),
                          onDelete: () {
                            final next = p.records('connections')..removeAt(i);
                            _saveRecs(p, 'connections', next);
                          },
                        ),
                ),
              ),
            ),
          if (!widget.readOnly)
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: _formOpen
                  ? _inlinePanel(
                      context,
                      title: _editIndex == null
                          ? 'Add connection / line'
                          : 'Edit connection / line',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_editIndex == null) ...[
                            Wrap(spacing: 6, runSpacing: 4, children: [
                              for (final c in _commonConnections)
                                ActionChip(
                                  label: Text(c,
                                      style: const TextStyle(fontSize: 11.5)),
                                  onPressed: () =>
                                      setState(() => _type.text = c),
                                ),
                            ]),
                            const SizedBox(height: 10),
                          ],
                          TextField(
                            controller: _type,
                            decoration: const InputDecoration(
                                labelText: 'Connection type (any type)'),
                          ),
                          const SizedBox(height: 8),
                          Row(children: [
                            Expanded(
                              child: TextField(
                                controller: _size,
                                decoration:
                                    const InputDecoration(labelText: 'Size'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _secured,
                                decoration: const InputDecoration(
                                    labelText: 'Secured / fixed at'),
                              ),
                            ),
                          ]),
                          const SizedBox(height: 8),
                          DatePickerTextField(
                            controller: _date,
                            label: 'Insertion date',
                          ),
                          const SizedBox(height: 10),
                          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                            TextButton(
                              onPressed: _closeForm,
                              child: const Text('Cancel'),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              onPressed: _save,
                              child: const Text('Save'),
                            ),
                          ]),
                        ],
                      ),
                    )
                  : TextButton.icon(
                      onPressed: () => _openForm(),
                      icon: const Icon(Icons.add),
                      label: const Text('Add connection'),
                    ),
            ),
        ],
      ),
    );
  }
}

// ================= Imaging (with Consultant name!) =================
class InlineImagingSection extends StatefulWidget {
  final Patient patient;
  final bool readOnly;
  final Widget? legacyNotes;
  const InlineImagingSection({
    super.key,
    required this.patient,
    this.readOnly = false,
    this.legacyNotes,
  });

  @override
  State<InlineImagingSection> createState() => _InlineImagingSectionState();
}

class _InlineImagingSectionState extends State<InlineImagingSection> {
  static const _options = [
    'Echo',
    'Transfontanelle',
    'Renal',
    'CT',
    'Ultrasound',
    'Other',
  ];

  bool _formOpen = false;
  int? _editIndex;
  String _kind = 'Echo';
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

  void _openForm({int? editIndex}) {
    final items = p.records('imaging_records');
    final existing =
        (editIndex != null && editIndex < items.length) ? items[editIndex] : null;
    final prevKind = (existing?['type'] ?? '').toString();
    setState(() {
      _formOpen = true;
      _editIndex = editIndex;
      _kind = _options.contains(prevKind) ? prevKind : 'Echo';
      _consultant.text = (existing?['consultant'] ?? '').toString();
      _date.text = (existing?['date'] ??
              DateTime.now().toString().substring(0, 16))
          .toString();
      _result.text = (existing?['result'] ?? '').toString();
      _notes.text = (existing?['notes'] ?? '').toString();
    });
  }

  void _closeForm() => setState(() {
        _formOpen = false;
        _editIndex = null;
      });

  void _save() {
    final items = p.records('imaging_records');
    final existing = (_editIndex != null && _editIndex! < items.length)
        ? items[_editIndex!]
        : null;
    final record = <String, dynamic>{
      'type': _kind,
      'consultant': _consultant.text.trim(),
      'date': _date.text.trim(),
      'result': _result.text.trim(),
      'notes': _notes.text.trim(),
      'createdAt':
          existing?['createdAt'] ?? DateTime.now().millisecondsSinceEpoch,
    };
    if (_editIndex != null && _editIndex! < items.length) {
      items[_editIndex!] = record;
    } else {
      items.add(record);
    }
    _saveRecs(p, 'imaging_records', items);
    _closeForm();
  }

  @override
  Widget build(BuildContext context) {
    final items = p.records('imaging_records');
    return SectionCard(
      title: 'Imaging',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (items.isEmpty && !_formOpen)
            const Text('No data yet', style: TextStyle(color: MC.muted)),
          for (var i = items.length - 1; i >= 0; i--)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  onTap: widget.readOnly ? null : () => _openForm(editIndex: i),
                  title: Text('${items[i]['type'] ?? 'Study'}'),
                  subtitle: Text([
                    if ((items[i]['date'] ?? '').toString().trim().isNotEmpty)
                      '${items[i]['date']}',
                    if ((items[i]['consultant'] ?? '')
                        .toString()
                        .trim()
                        .isNotEmpty)
                      'Consultant: ${items[i]['consultant']}',
                    if ((items[i]['result'] ?? '').toString().trim().isNotEmpty)
                      '${items[i]['result']}',
                    if ((items[i]['notes'] ?? '').toString().trim().isNotEmpty)
                      'Notes: ${items[i]['notes']}',
                  ].join('\n')),
                  isThreeLine: true,
                  trailing: widget.readOnly
                      ? null
                      : _rowActions(
                          onEdit: () => _openForm(editIndex: i),
                          onDelete: () {
                            final next = p.records('imaging_records')
                              ..removeAt(i);
                            _saveRecs(p, 'imaging_records', next);
                          },
                        ),
                ),
              ),
            ),
          if (!widget.readOnly)
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: _formOpen
                  ? _inlinePanel(
                      context,
                      title: _editIndex == null ? 'Add imaging' : 'Edit imaging',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: _kind,
                                decoration:
                                    const InputDecoration(labelText: 'Study'),
                                items: _options
                                    .map((x) => DropdownMenuItem(
                                        value: x, child: Text(x)))
                                    .toList(),
                                onChanged: (v) {
                                  if (v != null) setState(() => _kind = v);
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _consultant,
                                decoration: const InputDecoration(
                                  labelText: 'Consultant name',
                                  hintText: 'Dr. ...',
                                ),
                              ),
                            ),
                          ]),
                          const SizedBox(height: 8),
                          DatePickerTextField(
                            controller: _date,
                            label: 'Date / time',
                            includeTime: true,
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _result,
                            decoration: const InputDecoration(
                                labelText: 'Findings / result'),
                            minLines: 2,
                            maxLines: 4,
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _notes,
                            decoration:
                                const InputDecoration(labelText: 'Notes'),
                            minLines: 2,
                            maxLines: 3,
                          ),
                          const SizedBox(height: 10),
                          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                            TextButton(
                              onPressed: _closeForm,
                              child: const Text('Cancel'),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              onPressed: _save,
                              child: const Text('Save'),
                            ),
                          ]),
                        ],
                      ),
                    )
                  : TextButton.icon(
                      onPressed: () => _openForm(),
                      icon: const Icon(Icons.add),
                      label: const Text('Add imaging study'),
                    ),
            ),
          ?widget.legacyNotes,
        ],
      ),
    );
  }
}

// ================= Cultures =================
class InlineCultureSection extends StatefulWidget {
  final Patient patient;
  final bool readOnly;
  final Widget? legacyNotes;
  const InlineCultureSection({
    super.key,
    required this.patient,
    this.readOnly = false,
    this.legacyNotes,
  });

  @override
  State<InlineCultureSection> createState() => _InlineCultureSectionState();
}

class _InlineCultureSectionState extends State<InlineCultureSection> {
  static const _options = [
    'Blood',
    'Urine',
    'CSF',
    'Tracheal aspirate',
    'Chest Tube',
    'Stool',
    'CVL',
    'UVC',
    'Other',
  ];
  static const _commonResults = [
    'No Growth',
    'Pending',
    'E. coli',
    'Klebsiella pneumoniae',
    'Pseudomonas aeruginosa',
    'Acinetobacter baumannii',
    'Staphylococcus aureus (MSSA)',
    'MRSA',
    'CONS (Coagulase-negative Staph)',
    'Group B Streptococcus (GBS)',
    'Enterococcus spp.',
    'Candida albicans',
    'Contaminated / Repeat',
  ];

  static int? _daysSinceCollection(String rawDate) {
    final dt = AppState.parseDueMs(rawDate);
    if (dt == null) return null;
    final col = DateTime.fromMillisecondsSinceEpoch(dt);
    final now = DateTime.now();
    final diff = DateTime(now.year, now.month, now.day)
        .difference(DateTime(col.year, col.month, col.day))
        .inDays;
    return diff < 0 ? 0 : diff + 1; // Day 1 = collection day
  }

  static const _sources = [
    'Peripheral',
    'CVC / UVC',
    'ET Aspirate',
    'Urine',
    'CSF',
    'Chest Tube',
    'Stool',
  ];
  static const _statuses = ['Pending', 'No Growth', 'Growth'];

  bool _formOpen = false;
  int? _editIndex;
  String _type = 'Blood';
  String _source = 'Peripheral';
  String _status = 'Pending';
  final _date = TextEditingController();
  final _result = TextEditingController();
  final _notes = TextEditingController();

  Patient get p => widget.patient;

  @override
  void dispose() {
    _date.dispose();
    _result.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _openForm({int? editIndex}) {
    final items = p.records('cultures');
    final existing =
        (editIndex != null && editIndex < items.length) ? items[editIndex] : null;
    final prevType = (existing?['type'] ?? '').toString();
    final prevRes = (existing?['result'] ?? '').toString().trim();
    final prevStatus = (existing?['status'] ?? '').toString().trim();
    String inferredStatus = prevStatus;
    if (inferredStatus.isEmpty) {
      if (prevRes.toLowerCase().contains('no growth')) {
        inferredStatus = 'No Growth';
      } else if (prevRes.isEmpty || prevRes.toLowerCase() == 'pending') {
        inferredStatus = 'Pending';
      } else {
        inferredStatus = 'Growth';
      }
    }
    setState(() {
      _formOpen = true;
      _editIndex = editIndex;
      _type = _options.contains(prevType) ? prevType : 'Blood';
      _source = (existing?['source'] ?? 'Peripheral').toString();
      _status = _statuses.contains(inferredStatus) ? inferredStatus : 'Pending';
      _date.text = (existing?['date'] ??
              DateTime.now().toString().substring(0, 16))
          .toString();
      _result.text = prevRes;
      _notes.text = (existing?['notes'] ?? '').toString();
    });
  }

  void _closeForm() => setState(() {
        _formOpen = false;
        _editIndex = null;
      });

  void _save() {
    final items = p.records('cultures');
    final existing = (_editIndex != null && _editIndex! < items.length)
        ? items[_editIndex!]
        : null;
    final rawRes = _result.text.trim();
    final effectiveResult = rawRes.isNotEmpty
        ? rawRes
        : (_status == 'No Growth' ? 'No Growth' : 'Pending');
    final record = <String, dynamic>{
      'type': _type,
      'source': _source,
      'status': _status,
      'date': _date.text.trim(),
      'result': effectiveResult,
      'notes': _notes.text.trim(),
      'by': existing?['by'] ?? appState.currentUserName,
      'createdAt':
          existing?['createdAt'] ?? DateTime.now().millisecondsSinceEpoch,
    };
    if (_editIndex != null && _editIndex! < items.length) {
      items[_editIndex!] = record;
    } else {
      items.add(record);
    }
    _saveRecs(p, 'cultures', items);
    _closeForm();
  }

  @override
  Widget build(BuildContext context) {
    final items = p.records('cultures');
    return SectionCard(
      title: 'Cultures',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (items.isEmpty && !_formOpen)
            const Text('No data yet', style: TextStyle(color: MC.muted)),
          for (var i = items.length - 1; i >= 0; i--)
            Builder(builder: (_) {
              final c = items[i];
              final res = (c['result'] ?? 'Pending').toString().trim();
              final isNoGrowth = res.toLowerCase().contains('no growth') ||
                  c['status'] == 'No Growth';
              final isPending = !isNoGrowth &&
                  (res.isEmpty ||
                      res.toLowerCase() == 'pending' ||
                      c['status'] == 'Pending');
              final dayCount = _daysSinceCollection((c['date'] ?? '').toString());
              final source = (c['source'] ?? '').toString().trim();
              final statusColor = isNoGrowth
                  ? const Color(0xFF16A34A)
                  : isPending
                      ? const Color(0xFFD97706)
                      : const Color(0xFFDC2626);
              final statusLabel = isNoGrowth
                  ? 'No Growth (Normal)'
                  : isPending
                      ? 'Pending'
                      : res;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: MC.surfaceOf(context),
                  borderRadius: BorderRadius.circular(14),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: widget.readOnly ? null : () => _openForm(editIndex: i),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: MC.borderOf(context)),
                      ),
                      foregroundDecoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border(
                          left: BorderSide(color: statusColor, width: 4),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      '${c['type'] ?? 'Culture'} culture',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w800),
                                    ),
                                    if (dayCount != null)
                                      StatusChip(
                                        'Day $dayCount',
                                        MC.accentOf(context),
                                        icon: Icons.calendar_today,
                                      ),
                                    if (source.isNotEmpty)
                                      StatusChip(source, const Color(0xFF0284C7)),
                                    StatusChip(
                                      isNoGrowth
                                          ? 'Normal'
                                          : isPending
                                              ? 'Pending'
                                              : 'Growth',
                                      statusColor,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  '${c['date'] ?? ''} · Result: $statusLabel',
                                  style: TextStyle(
                                      fontSize: 12, color: MC.textOf(context)),
                                ),
                                if ((c['notes'] ?? '')
                                    .toString()
                                    .trim()
                                    .isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    'Notes: ${c['notes']}',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: MC.mutedOf(context),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (!widget.readOnly)
                            _rowActions(
                              onEdit: () => _openForm(editIndex: i),
                              onDelete: () {
                                final next = p.records('cultures')..removeAt(i);
                                _saveRecs(p, 'cultures', next);
                              },
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          if (!widget.readOnly)
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: _formOpen
                  ? _inlinePanel(
                      context,
                      title: _editIndex == null ? 'Add Culture' : 'Edit Culture',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          DropdownButtonFormField<String>(
                            initialValue: _type,
                            decoration: const InputDecoration(
                                labelText: 'Culture Type *'),
                            items: _options
                                .map((x) => DropdownMenuItem(
                                    value: x, child: Text(x)))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setState(() => _type = v);
                            },
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Source / Site *',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: MC.headingOf(context),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(spacing: 6, runSpacing: 5, children: [
                            for (final src in _sources)
                              ChoiceChip(
                                label: Text(src,
                                    style: const TextStyle(fontSize: 11.5)),
                                selected: _source == src,
                                selectedColor: MC
                                    .accentOf(context)
                                    .withValues(alpha: 0.16),
                                onSelected: (_) =>
                                    setState(() => _source = src),
                              ),
                          ]),
                          const SizedBox(height: 10),
                          DatePickerTextField(
                            controller: _date,
                            label: 'Collection Date & Time *',
                            includeTime: true,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Result / Status *',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: MC.headingOf(context),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(spacing: 6, runSpacing: 5, children: [
                            for (final st in _statuses)
                              ChoiceChip(
                                label: Text(
                                  st == 'No Growth'
                                      ? 'No Growth (Normal)'
                                      : st == 'Growth'
                                          ? 'Positive / Growth'
                                          : 'Pending',
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                selected: _status == st,
                                selectedColor: (st == 'No Growth'
                                        ? const Color(0xFF16A34A)
                                        : st == 'Growth'
                                            ? const Color(0xFFDC2626)
                                            : const Color(0xFFD97706))
                                    .withValues(alpha: 0.16),
                                onSelected: (_) => setState(() {
                                  _status = st;
                                  if (st == 'No Growth') {
                                    _result.text = 'No Growth';
                                  } else if (st == 'Pending' &&
                                      _result.text.trim() == 'No Growth') {
                                    _result.text = 'Pending';
                                  }
                                }),
                              ),
                          ]),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _result,
                            decoration: InputDecoration(
                              labelText: 'Result Details (select or type)',
                              hintText: 'No Growth (Normal) or organism',
                              suffixIcon: PopupMenuButton<String>(
                                tooltip: 'Common culture results',
                                icon: const Icon(
                                    Icons.arrow_drop_down_circle_outlined),
                                onSelected: (val) => setState(() {
                                  _result.text = val;
                                  if (val == 'No Growth') {
                                    _status = 'No Growth';
                                  } else if (val == 'Pending') {
                                    _status = 'Pending';
                                  } else {
                                    _status = 'Growth';
                                  }
                                }),
                                itemBuilder: (_) => [
                                  for (final r in _commonResults)
                                    PopupMenuItem(
                                      value: r,
                                      child: Row(children: [
                                        Icon(
                                          r == 'No Growth'
                                              ? Icons.check_circle_outline
                                              : r == 'Pending'
                                                  ? Icons.hourglass_bottom
                                                  : Icons.biotech_outlined,
                                          size: 16,
                                          color: r == 'No Growth'
                                              ? const Color(0xFF16A34A)
                                              : r == 'Pending'
                                                  ? const Color(0xFFD97706)
                                                  : const Color(0xFFDC2626),
                                        ),
                                        const SizedBox(width: 8),
                                        Flexible(
                                          child: Text(
                                            r == 'No Growth'
                                                ? 'No Growth (Normal)'
                                                : r,
                                          ),
                                        ),
                                      ]),
                                    ),
                                ],
                              ),
                            ),
                            minLines: 1,
                            maxLines: 3,
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _notes,
                            decoration: const InputDecoration(
                              labelText: 'Notes / Clinical Indication',
                              hintText:
                                  'e.g. Ordered due to temp instability / maternal PROM',
                            ),
                            minLines: 2,
                            maxLines: 3,
                          ),
                          const SizedBox(height: 10),
                          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                            TextButton(
                              onPressed: _closeForm,
                              child: const Text('Cancel'),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              onPressed: _save,
                              child: const Text('Save'),
                            ),
                          ]),
                        ],
                      ),
                    )
                  : TextButton.icon(
                      onPressed: () => _openForm(),
                      icon: const Icon(Icons.add),
                      label: const Text('Add culture'),
                    ),
            ),
          ?widget.legacyNotes,
        ],
      ),
    );
  }
}

// ================= Blood Products =================
class InlineBloodProductSection extends StatefulWidget {
  final Patient patient;
  final bool readOnly;
  const InlineBloodProductSection({
    super.key,
    required this.patient,
    this.readOnly = false,
  });

  @override
  State<InlineBloodProductSection> createState() =>
      _InlineBloodProductSectionState();
}

class _InlineBloodProductSectionState extends State<InlineBloodProductSection> {
  static const _options = ['PRBCs', 'FFP', 'Platelets', 'CRYO', 'Other'];

  bool _formOpen = false;
  int? _editIndex;
  String _type = 'PRBCs';
  bool _crossmatched = true;
  bool _irradiated = false;
  final _date = TextEditingController();
  final _volume = TextEditingController();
  final _duration = TextEditingController();
  final _bagNumber = TextEditingController();
  final _notes = TextEditingController();

  Patient get p => widget.patient;

  @override
  void dispose() {
    _date.dispose();
    _volume.dispose();
    _duration.dispose();
    _bagNumber.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _openForm({int? editIndex}) {
    final items = p.records('blood_products');
    final existing =
        (editIndex != null && editIndex < items.length) ? items[editIndex] : null;
    final prevType = (existing?['type'] ?? '').toString();
    setState(() {
      _formOpen = true;
      _editIndex = editIndex;
      _type = _options.contains(prevType) ? prevType : 'PRBCs';
      _crossmatched = existing?['crossmatched'] != false;
      _irradiated = existing?['irradiated'] == true;
      _date.text = (existing?['date'] ??
              DateTime.now().toString().substring(0, 16))
          .toString();
      _volume.text = (existing?['volume'] ?? '').toString();
      _duration.text = (existing?['duration'] ?? '').toString();
      _bagNumber.text = (existing?['bagNumber'] ?? '').toString();
      _notes.text = (existing?['notes'] ?? '').toString();
    });
  }

  void _closeForm() => setState(() {
        _formOpen = false;
        _editIndex = null;
      });

  void _save() {
    final items = p.records('blood_products');
    final existing = (_editIndex != null && _editIndex! < items.length)
        ? items[_editIndex!]
        : null;
    final record = <String, dynamic>{
      'type': _type,
      'date': _date.text.trim(),
      'volume': _volume.text.trim(),
      'duration': _duration.text.trim(),
      'bagNumber': _bagNumber.text.trim(),
      'crossmatched': _crossmatched,
      'irradiated': _irradiated,
      'notes': _notes.text.trim(),
      'by': existing?['by'] ?? appState.currentUserName,
      'createdAt':
          existing?['createdAt'] ?? DateTime.now().millisecondsSinceEpoch,
    };
    if (_editIndex != null && _editIndex! < items.length) {
      items[_editIndex!] = record;
    } else {
      items.add(record);
    }
    _saveRecs(p, 'blood_products', items);
    _closeForm();
  }

  @override
  Widget build(BuildContext context) {
    final items = p.records('blood_products');
    final wtKg = parseWeightKg(p.g('weight'));
    final volNum = double.tryParse(
        _volume.text.trim().replaceAll(RegExp(r'[^0-9.]'), ''));
    final perKgText = (wtKg != null && wtKg > 0 && volNum != null && volNum > 0)
        ? '~${(volNum / wtKg).toStringAsFixed(1)} mL/kg for ${(wtKg * 1000).round()}g'
        : null;

    return SectionCard(
      title: 'Blood Products',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (items.isEmpty && !_formOpen)
            const Text('No data yet', style: TextStyle(color: MC.muted)),
          for (var i = items.length - 1; i >= 0; i--)
            Builder(builder: (_) {
              final bp = items[i];
              final bag = (bp['bagNumber'] ?? '').toString().trim();
              final dur = (bp['duration'] ?? '').toString().trim();
              final xm = bp['crossmatched'] == true;
              final irr = bp['irradiated'] == true;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: MC.surfaceOf(context),
                  borderRadius: BorderRadius.circular(14),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: widget.readOnly ? null : () => _openForm(editIndex: i),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: MC.borderOf(context)),
                      ),
                      foregroundDecoration: const BoxDecoration(
                        borderRadius: BorderRadius.all(Radius.circular(14)),
                        border: Border(
                          left: BorderSide(color: Color(0xFFDC2626), width: 4),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(spacing: 6, runSpacing: 4, children: [
                                  Text(
                                    '${bp['type'] ?? 'Product'} — ${bp['volume'] ?? '-'} mL',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800),
                                  ),
                                  if (xm)
                                    const StatusChip(
                                      'Crossmatched',
                                      Color(0xFF0284C7),
                                    ),
                                  if (irr)
                                    const StatusChip(
                                      'Irradiated',
                                      Color(0xFF7C3AED),
                                    ),
                                ]),
                                const SizedBox(height: 4),
                                Text(
                                  [
                                    if ((bp['date'] ?? '')
                                        .toString()
                                        .trim()
                                        .isNotEmpty)
                                      '${bp['date']}',
                                    if (dur.isNotEmpty) dur,
                                    if (bag.isNotEmpty) 'Bag: $bag',
                                  ].join(' · '),
                                  style: TextStyle(
                                      fontSize: 12, color: MC.textOf(context)),
                                ),
                                if ((bp['notes'] ?? '')
                                    .toString()
                                    .trim()
                                    .isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    '${bp['notes']}',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: MC.mutedOf(context),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (!widget.readOnly)
                            _rowActions(
                              onEdit: () => _openForm(editIndex: i),
                              onDelete: () {
                                final next = p.records('blood_products')
                                  ..removeAt(i);
                                _saveRecs(p, 'blood_products', next);
                              },
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          if (!widget.readOnly)
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: _formOpen
                  ? _inlinePanel(
                      context,
                      title: _editIndex == null
                          ? 'Add Blood Product'
                          : 'Edit Blood Product',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          DropdownButtonFormField<String>(
                            initialValue: _type,
                            decoration: const InputDecoration(
                                labelText: 'Product Type *'),
                            items: _options
                                .map((x) => DropdownMenuItem(
                                    value: x, child: Text(x)))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setState(() => _type = v);
                            },
                          ),
                          const SizedBox(height: 8),
                          DatePickerTextField(
                            controller: _date,
                            label: 'Date & Time Administered *',
                            includeTime: true,
                          ),
                          const SizedBox(height: 8),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    TextField(
                                      controller: _volume,
                                      decoration: const InputDecoration(
                                          labelText: 'Volume (mL) *',
                                          hintText: 'e.g. 15'),
                                      keyboardType: TextInputType.number,
                                      onChanged: (_) => setState(() {}),
                                    ),
                                    if (perKgText != null)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 3),
                                        child: Text(
                                          perKgText,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: MC.accentOf(context),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: _duration,
                                  decoration: const InputDecoration(
                                    labelText: 'Duration / Rate',
                                    hintText: 'e.g. Over 3 hrs',
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _bagNumber,
                            decoration: const InputDecoration(
                              labelText: 'Unit / Bag Number',
                              hintText: 'e.g. Bag # PR-88421',
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(spacing: 8, children: [
                            FilterChip(
                              label: const Text('Crossmatched',
                                  style: TextStyle(fontSize: 11.5)),
                              selected: _crossmatched,
                              onSelected: (v) =>
                                  setState(() => _crossmatched = v),
                            ),
                            FilterChip(
                              label: const Text('Irradiated',
                                  style: TextStyle(fontSize: 11.5)),
                              selected: _irradiated,
                              onSelected: (v) =>
                                  setState(() => _irradiated = v),
                            ),
                          ]),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _notes,
                            decoration: const InputDecoration(
                              labelText: 'Notes / Transfusion Checks',
                              hintText:
                                  'Pre-transfusion vitals checked. Double nurse verification complete.',
                            ),
                            minLines: 2,
                            maxLines: 3,
                          ),
                          const SizedBox(height: 10),
                          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                            TextButton(
                              onPressed: _closeForm,
                              child: const Text('Cancel'),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.icon(
                              onPressed: _save,
                              icon: const Icon(Icons.check_rounded, size: 17),
                              label: const Text('Save Product'),
                            ),
                          ]),
                        ],
                      ),
                    )
                  : TextButton.icon(
                      onPressed: () => _openForm(),
                      icon: const Icon(Icons.add),
                      label: const Text('Add blood product'),
                    ),
            ),
        ],
      ),
    );
  }
}

// ================= Events =================
class InlineEventSection extends StatefulWidget {
  final Patient patient;
  final bool readOnly;
  const InlineEventSection({
    super.key,
    required this.patient,
    this.readOnly = false,
  });

  @override
  State<InlineEventSection> createState() => _InlineEventSectionState();
}

class _InlineEventSectionState extends State<InlineEventSection> {
  static const _eventTypes = [
    ('Apnea / Brady', Icons.air_rounded, Color(0xFF0284C7)),
    ('Desaturation', Icons.water_drop_outlined, Color(0xFFDC2626)),
    ('Feeding Issue', Icons.local_drink_outlined, Color(0xFFEA580C)),
    ('Procedure', Icons.vaccines_outlined, Color(0xFF7C3AED)),
    ('Medication', Icons.medication_outlined, Color(0xFF059669)),
    ('Seizure', Icons.bolt_rounded, Color(0xFFD97706)),
    ('Other', Icons.edit_note_rounded, Color(0xFF64748B)),
  ];
  static const _severities = ['Mild', 'Moderate', 'Severe / Critical'];

  bool _formOpen = false;
  int? _editIndex;
  String _category = 'Other';
  String _severity = 'Mild';
  bool _notifyConsultant = false;
  bool _pinHandover = true;
  final _event = TextEditingController();
  final _date = TextEditingController();
  final _action = TextEditingController();

  Patient get p => widget.patient;

  Color _severityColor(String sev) => switch (sev) {
        'Severe / Critical' => const Color(0xFFDC2626),
        'Moderate' => const Color(0xFFD97706),
        _ => const Color(0xFF16A34A),
      };

  @override
  void dispose() {
    _event.dispose();
    _date.dispose();
    _action.dispose();
    super.dispose();
  }

  void _openForm({int? editIndex}) {
    final items = p.records('events');
    final existing =
        (editIndex != null && editIndex < items.length) ? items[editIndex] : null;
    setState(() {
      _formOpen = true;
      _editIndex = editIndex;
      _category = (existing?['category'] ?? 'Other').toString();
      _severity = (existing?['severity'] ?? 'Mild').toString();
      _notifyConsultant = existing?['notifyConsultant'] == true;
      _pinHandover = existing?['pinHandover'] != false;
      _event.text = (existing?['event'] ?? '').toString();
      _date.text = (existing?['date'] ??
              DateTime.now().toString().substring(0, 16))
          .toString();
      _action.text = (existing?['action'] ?? '').toString();
    });
  }

  void _closeForm() => setState(() {
        _formOpen = false;
        _editIndex = null;
      });

  void _save() {
    final eventVal = _event.text.trim();
    if (eventVal.isEmpty) return;
    final items = p.records('events');
    final existing = (_editIndex != null && _editIndex! < items.length)
        ? items[_editIndex!]
        : null;
    final record = <String, dynamic>{
      'category': _category,
      'severity': _severity,
      'event': eventVal,
      'date': _date.text.trim(),
      'action': _action.text.trim(),
      'notifyConsultant': _notifyConsultant,
      'pinHandover': _pinHandover,
      'by': existing?['by'] ?? appState.currentUserName,
      'createdAt':
          existing?['createdAt'] ?? DateTime.now().millisecondsSinceEpoch,
    };
    if (_editIndex != null && _editIndex! < items.length) {
      items[_editIndex!] = record;
    } else {
      items.add(record);
    }
    _saveRecs(p, 'events', items);
    _closeForm();
  }

  @override
  Widget build(BuildContext context) {
    final items = p.records('events');
    final consultantName = p.g('consultant').trim();
    return SectionCard(
      title: 'Log Nursing Event & Observation',
      trailing: items.isNotEmpty
          ? StatusChip('${items.length} event(s)', MC.accentOf(context))
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (items.isEmpty && !_formOpen)
            Text('No events logged yet.',
                style: TextStyle(color: MC.mutedOf(context))),
          for (var i = items.length - 1; i >= 0; i--)
            Builder(builder: (_) {
              final ev = items[i];
              final sev = (ev['severity'] ?? 'Mild').toString();
              final cat = (ev['category'] ?? '').toString().trim();
              final sColor = _severityColor(sev);
              final pinned = ev['pinHandover'] == true;
              final by = (ev['by'] ?? '').toString().trim();
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: MC.surfaceOf(context),
                  borderRadius: BorderRadius.circular(14),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap:
                        widget.readOnly ? null : () => _openForm(editIndex: i),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: MC.borderOf(context)),
                      ),
                      foregroundDecoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border(
                          left: BorderSide(color: sColor, width: 4),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(spacing: 6, runSpacing: 4, children: [
                                  if (cat.isNotEmpty)
                                    StatusChip(cat, MC.accentOf(context)),
                                  StatusChip(sev, sColor),
                                  if (pinned)
                                    const StatusChip(
                                      'Pinned',
                                      Color(0xFF0D9488),
                                      icon: Icons.push_pin_outlined,
                                    ),
                                ]),
                                const SizedBox(height: 6),
                                Text(
                                  (ev['event'] ?? '').toString(),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                  ),
                                ),
                                if ((ev['action'] ?? '')
                                    .toString()
                                    .trim()
                                    .isNotEmpty) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    'Action: ${ev['action']}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: MC.textOf(context),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 3),
                                Text(
                                  [
                                    if ((ev['date'] ?? '')
                                        .toString()
                                        .trim()
                                        .isNotEmpty)
                                      '${ev['date']}',
                                    if (by.isNotEmpty) 'by $by',
                                  ].join(' · '),
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: MC.mutedOf(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (!widget.readOnly)
                            _rowActions(
                              onEdit: () => _openForm(editIndex: i),
                              onDelete: () {
                                final next = p.records('events')..removeAt(i);
                                _saveRecs(p, 'events', next);
                              },
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          if (!widget.readOnly)
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: _formOpen
                  ? _inlinePanel(
                      context,
                      title: _editIndex == null ? 'Log Event' : 'Edit Event',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final (label, icon, color) in _eventTypes)
                                ChoiceChip(
                                  avatar: Icon(icon, size: 15, color: color),
                                  label: Text(
                                    label,
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                  selected: _category == label,
                                  selectedColor: color.withValues(alpha: 0.16),
                                  onSelected: (_) => setState(() {
                                    _category = label;
                                    if (_event.text.trim().isEmpty &&
                                        label != 'Other') {
                                      _event.text = label;
                                    }
                                  }),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _event,
                            minLines: 2,
                            maxLines: 4,
                            decoration: const InputDecoration(
                              labelText: 'Event / Observation *',
                              hintText:
                                  'e.g. Desaturation to 82% during suctioning, apnea of 15 sec...',
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Severity Level *',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: MC.headingOf(context),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(children: [
                            for (final sev in _severities)
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: () =>
                                        setState(() => _severity = sev),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 9),
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: _severity == sev
                                            ? _severityColor(sev)
                                                .withValues(alpha: 0.16)
                                            : MC.surfaceOf(context),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: _severity == sev
                                              ? _severityColor(sev)
                                              : MC.borderOf(context),
                                          width: _severity == sev ? 1.8 : 1,
                                        ),
                                      ),
                                      child: Text(
                                        sev,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: _severity == sev
                                              ? FontWeight.w800
                                              : FontWeight.w500,
                                          color: _severity == sev
                                              ? _severityColor(sev)
                                              : MC.textOf(context),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ]),
                          const SizedBox(height: 10),
                          DatePickerTextField(
                            controller: _date,
                            label: 'Date & Time *',
                            includeTime: true,
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _action,
                            decoration: const InputDecoration(
                              labelText: 'Action Taken',
                              hintText:
                                  'e.g. Gentle tactile stimulation, suctioned, O2 increased...',
                            ),
                            minLines: 2,
                            maxLines: 3,
                          ),
                          const SizedBox(height: 6),
                          CheckboxListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            value: _notifyConsultant,
                            onChanged: (v) =>
                                setState(() => _notifyConsultant = v ?? false),
                            title: Text(
                              consultantName.isNotEmpty
                                  ? 'Notify $consultantName'
                                  : 'Notify Consultant',
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                          CheckboxListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            value: _pinHandover,
                            onChanged: (v) =>
                                setState(() => _pinHandover = v ?? true),
                            title: const Text(
                              'Pin to Shift Handover Notes',
                              style: TextStyle(fontSize: 12.5),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                            TextButton(
                              onPressed: _closeForm,
                              child: const Text('Cancel'),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.icon(
                              onPressed: _save,
                              icon: const Icon(Icons.check_rounded, size: 17),
                              label: const Text('Save Event'),
                            ),
                          ]),
                        ],
                      ),
                    )
                  : TextButton.icon(
                      onPressed: () => _openForm(),
                      icon: const Icon(Icons.add),
                      label: const Text('Log event'),
                    ),
            ),
        ],
      ),
    );
  }
}

// ================= Follow Up =================
class InlineFollowUpSection extends StatefulWidget {
  final Patient patient;
  final bool readOnly;
  const InlineFollowUpSection({
    super.key,
    required this.patient,
    this.readOnly = false,
  });

  @override
  State<InlineFollowUpSection> createState() => _InlineFollowUpSectionState();
}

class _InlineFollowUpSectionState extends State<InlineFollowUpSection> {
  bool _formOpen = false;
  Map<String, dynamic>? _editingItem;
  List<Map<String, dynamic>>? _editingList;
  int? _editingIdx;
  final _note = TextEditingController();
  DateTime? _dueDateTime;
  int _remindBeforeMin = 30;

  Patient get p => widget.patient;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _openForm({
    Map<String, dynamic>? existing,
    List<Map<String, dynamic>>? sortedList,
    int? sortedIndex,
  }) {
    setState(() {
      _formOpen = true;
      _editingItem = existing;
      _editingList = sortedList;
      _editingIdx = sortedIndex;
      _note.text = (existing?['note'] ?? '').toString();
      _dueDateTime = existing?['dueAtMs'] is num
          ? DateTime.fromMillisecondsSinceEpoch(
              (existing!['dueAtMs'] as num).toInt())
          : null;
      _remindBeforeMin = existing?['remindBeforeMin'] is num
          ? (existing!['remindBeforeMin'] as num).toInt()
          : 30;
    });
  }

  void _closeForm() => setState(() {
        _formOpen = false;
        _editingItem = null;
        _editingList = null;
        _editingIdx = null;
      });

  void _save() {
    final noteVal = _note.text.trim();
    if (noteVal.isEmpty) return;
    final now = DateTime.now();
    final item = <String, dynamic>{
      'id': _editingItem?['id'] ?? 'fu_${now.millisecondsSinceEpoch}',
      'note': noteVal,
      'timestamp': _editingItem?['timestamp'] ?? _formatFuStamp(now),
      'createdAt': _editingItem?['createdAt'] ?? now.millisecondsSinceEpoch,
      'by': (_editingItem?['by'] ?? '').toString().trim().isNotEmpty
          ? _editingItem!['by']
          : appState.currentUserName,
      if (_editingItem != null) 'updatedBy': appState.currentUserName,
      'done': _editingItem?['done'] == true,
      if (_dueDateTime != null) 'dueAtMs': _dueDateTime!.millisecondsSinceEpoch,
      if (_dueDateTime != null) 'remindBeforeMin': _remindBeforeMin,
    };
    if (_editingList != null &&
        _editingIdx != null &&
        _editingIdx! < _editingList!.length) {
      _editingList![_editingIdx!] = item;
      _saveRecs(p, 'follow_ups', _editingList!);
    } else {
      final items = p.records('follow_ups')..add(item);
      _saveRecs(p, 'follow_ups', items);
    }
    _closeForm();
  }

  @override
  Widget build(BuildContext context) {
    final items = p.records('follow_ups');
    items.sort(
      (a, b) =>
          ((b['createdAt'] ?? 0) as num).compareTo((a['createdAt'] ?? 0) as num),
    );
    final nowMs = DateTime.now().millisecondsSinceEpoch;

    return SectionCard(
      title: 'Follow Up',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (items.isEmpty && !_formOpen)
            const Text('No data yet', style: TextStyle(color: MC.muted)),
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
                  'Due: ${_formatFuStamp(DateTime.fromMillisecondsSinceEpoch(dueAtMs))}',
              ];
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: ListTile(
                    onTap: widget.readOnly
                        ? null
                        : () => _openForm(
                              existing: item,
                              sortedList: items,
                              sortedIndex: i,
                            ),
                    leading: Checkbox(
                      value: done,
                      onChanged: widget.readOnly
                          ? null
                          : (checked) {
                              items[i]['done'] = checked == true;
                              _saveRecs(p, 'follow_ups', items);
                            },
                    ),
                    title: Text(
                      (item['note'] ?? '').toString(),
                      style: TextStyle(
                        decoration: done ? TextDecoration.lineThrough : null,
                        color: done ? MC.mutedOf(context) : null,
                        fontWeight:
                            overdue ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (subtitleParts.isNotEmpty)
                          Text(subtitleParts.join(' · '),
                              style: const TextStyle(fontSize: 12)),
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
                    trailing: widget.readOnly
                        ? null
                        : _rowActions(
                            onEdit: () => _openForm(
                              existing: item,
                              sortedList: items,
                              sortedIndex: i,
                            ),
                            onDelete: () {
                              items.removeAt(i);
                              _saveRecs(p, 'follow_ups', items);
                            },
                          ),
                  ),
                ),
              );
            }),
          if (!widget.readOnly)
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: _formOpen
                  ? _inlinePanel(
                      context,
                      title: _editingItem == null
                          ? 'Add follow-up'
                          : 'Edit follow-up',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TextField(
                            controller: _note,
                            minLines: 2,
                            maxLines: 5,
                            decoration: const InputDecoration(
                              labelText: 'Follow-up note',
                              hintText: 'Write the patient follow-up...',
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () async {
                                  final now = DateTime.now();
                                  final pickedDate = await showDatePicker(
                                    context: context,
                                    initialDate: _dueDateTime ?? now,
                                    firstDate:
                                        now.subtract(const Duration(days: 1)),
                                    lastDate: now.add(const Duration(days: 365)),
                                  );
                                  if (pickedDate == null || !context.mounted) {
                                    return;
                                  }
                                  final pickedTime = await showTimePicker(
                                    context: context,
                                    initialTime: _dueDateTime != null
                                        ? TimeOfDay.fromDateTime(_dueDateTime!)
                                        : TimeOfDay.fromDateTime(
                                            now.add(const Duration(hours: 1)),
                                          ),
                                  );
                                  if (pickedTime == null) return;
                                  setState(() {
                                    _dueDateTime = DateTime(
                                      pickedDate.year,
                                      pickedDate.month,
                                      pickedDate.day,
                                      pickedTime.hour,
                                      pickedTime.minute,
                                    );
                                  });
                                },
                                icon: const Icon(Icons.alarm_add_outlined,
                                    size: 18),
                                label: Text(
                                  _dueDateTime == null
                                      ? 'Set reminder time (optional)'
                                      : 'Due: ${_formatFuStamp(_dueDateTime!)}',
                                ),
                              ),
                            ),
                            if (_dueDateTime != null)
                              IconButton(
                                tooltip: 'Clear reminder',
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: () =>
                                    setState(() => _dueDateTime = null),
                              ),
                          ]),
                          if (_dueDateTime != null) ...[
                            const SizedBox(height: 8),
                            DropdownButtonFormField<int>(
                              initialValue: _remindBeforeMin,
                              decoration: const InputDecoration(
                                  labelText: 'Remind before'),
                              items: const [
                                DropdownMenuItem(
                                    value: 0, child: Text('At due time')),
                                DropdownMenuItem(
                                    value: 15,
                                    child: Text('15 minutes before')),
                                DropdownMenuItem(
                                    value: 30,
                                    child: Text('30 minutes before')),
                                DropdownMenuItem(
                                    value: 60, child: Text('1 hour before')),
                                DropdownMenuItem(
                                    value: -1, child: Text('No notification')),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() => _remindBeforeMin = v);
                                }
                              },
                            ),
                          ],
                          const SizedBox(height: 10),
                          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                            TextButton(
                              onPressed: _closeForm,
                              child: const Text('Cancel'),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              onPressed: _save,
                              child: const Text('Save'),
                            ),
                          ]),
                        ],
                      ),
                    )
                  : TextButton.icon(
                      onPressed: () => _openForm(),
                      icon: const Icon(Icons.add),
                      label: const Text('Add follow-up'),
                    ),
            ),
        ],
      ),
    );
  }
}

// ================= To Do (per-patient tasks with priority) =================
Color todoPriorityColor(String priority) => switch (priority) {
      'Critical' => const Color(0xFFDC2626),
      'Urgent' => const Color(0xFFD97706),
      _ => const Color(0xFF7C3AED),
    };

class InlineToDoSection extends StatefulWidget {
  final Patient patient;
  final bool readOnly;
  const InlineToDoSection({
    super.key,
    required this.patient,
    this.readOnly = false,
  });

  @override
  State<InlineToDoSection> createState() => _InlineToDoSectionState();
}

class _InlineToDoSectionState extends State<InlineToDoSection> {
  static const _priorities = ['Normal', 'Urgent', 'Critical'];
  static const _quickTasks = [
    'Repeat CRP',
    'Follow up culture',
    'Check ABG',
    'Echo',
    'Remove line',
    'Weight check',
    'Update parents',
  ];

  bool _formOpen = false;
  Map<String, dynamic>? _editingItem;
  List<Map<String, dynamic>>? _editingList;
  int? _editingIdx;
  final _task = TextEditingController();
  final _due = TextEditingController();
  String _priority = 'Normal';

  Patient get p => widget.patient;

  @override
  void dispose() {
    _task.dispose();
    _due.dispose();
    super.dispose();
  }

  void _openForm({
    Map<String, dynamic>? existing,
    List<Map<String, dynamic>>? sortedList,
    int? sortedIndex,
  }) {
    final prevP = (existing?['priority'] ?? '').toString();
    setState(() {
      _formOpen = true;
      _editingItem = existing;
      _editingList = sortedList;
      _editingIdx = sortedIndex;
      _task.text = (existing?['task'] ?? '').toString();
      _due.text = (existing?['due'] ?? '').toString();
      _priority = _priorities.contains(prevP) ? prevP : 'Normal';
    });
  }

  void _closeForm() => setState(() {
        _formOpen = false;
        _editingItem = null;
        _editingList = null;
        _editingIdx = null;
      });

  void _save() {
    final taskVal = _task.text.trim();
    if (taskVal.isEmpty) return;
    final now = DateTime.now();
    final item = <String, dynamic>{
      'id': _editingItem?['id'] ?? 'todo_${now.millisecondsSinceEpoch}',
      'task': taskVal,
      'priority': _priority,
      'due': _due.text.trim(),
      'done': _editingItem?['done'] == true,
      'timestamp': _editingItem?['timestamp'] ?? _formatFuStamp(now),
      'createdAt': _editingItem?['createdAt'] ?? now.millisecondsSinceEpoch,
      'by': (_editingItem?['by'] ?? '').toString().trim().isNotEmpty
          ? _editingItem!['by']
          : appState.currentUserName,
      if (_editingItem != null) 'updatedBy': appState.currentUserName,
    };
    if (_editingList != null &&
        _editingIdx != null &&
        _editingIdx! < _editingList!.length) {
      _editingList![_editingIdx!] = item;
      _saveRecs(p, 'todos', _editingList!);
    } else {
      final items = p.records('todos')..add(item);
      _saveRecs(p, 'todos', items);
    }
    _closeForm();
  }

  @override
  Widget build(BuildContext context) {
    final items = p.records('todos');
    const pRank = {'Critical': 0, 'Urgent': 1, 'Normal': 2};
    items.sort((a, b) {
      final da = a['done'] == true ? 1 : 0;
      final db = b['done'] == true ? 1 : 0;
      if (da != db) return da.compareTo(db);
      final pa = pRank[(a['priority'] ?? 'Normal').toString()] ?? 2;
      final pb = pRank[(b['priority'] ?? 'Normal').toString()] ?? 2;
      if (pa != pb) return pa.compareTo(pb);
      return ((b['createdAt'] ?? 0) as num)
          .compareTo((a['createdAt'] ?? 0) as num);
    });
    final pendingCount = items.where((t) => t['done'] != true).length;

    return SectionCard(
      title: 'To Do',
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(
          color: pendingCount > 0
              ? MC.accentOf(context)
              : const Color(0xFF16A34A).withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          pendingCount > 0 ? '$pendingCount pending' : 'All done',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: pendingCount > 0 ? Colors.white : const Color(0xFF16A34A),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (items.isEmpty && !_formOpen)
            Text('No To Do tasks yet.',
                style: TextStyle(color: MC.mutedOf(context))),
          for (var i = 0; i < items.length; i++)
            Builder(builder: (_) {
              final item = items[i];
              final done = item['done'] == true;
              final prio = (item['priority'] ?? 'Normal').toString();
              final pColor = todoPriorityColor(prio);
              final due = (item['due'] ?? '').toString().trim();
              final dueMs = AppState.parseDueMs(due);
              final isOverdue = !done &&
                  dueMs != null &&
                  DateTime.now().millisecondsSinceEpoch >= dueMs + 3600000;
              final by = (item['by'] ?? '').toString().trim();
              final sub = [
                if (due.isNotEmpty) 'When: $due',
                if (by.isNotEmpty) 'Recorded by: $by',
                if ((item['timestamp'] ?? '').toString().isNotEmpty)
                  (item['timestamp'] ?? '').toString(),
              ].join(' · ');

              final accentBarColor = done
                  ? const Color(0xFF16A34A)
                  : isOverdue
                      ? const Color(0xFFDC2626)
                      : pColor;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: MC.surfaceOf(context),
                  borderRadius: BorderRadius.circular(14),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: widget.readOnly
                        ? null
                        : () => _openForm(
                              existing: item,
                              sortedList: items,
                              sortedIndex: i,
                            ),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: MC.borderOf(context)),
                      ),
                      foregroundDecoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border(
                          left: BorderSide(color: accentBarColor, width: 4),
                        ),
                      ),
                      padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Checkbox(
                            value: done,
                            visualDensity: VisualDensity.compact,
                            activeColor: const Color(0xFF16A34A),
                            onChanged: widget.readOnly
                                ? null
                                : (checked) {
                                    items[i]['done'] = checked == true;
                                    _saveRecs(p, 'todos', items);
                                  },
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        (item['task'] ?? '').toString(),
                                        style: TextStyle(
                                          fontSize: 14,
                                          height: 1.3,
                                          decoration: done
                                              ? TextDecoration.lineThrough
                                              : null,
                                          color: done
                                              ? MC.mutedOf(context)
                                              : MC.textOf(context),
                                          fontWeight: done
                                              ? FontWeight.w400
                                              : FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    if (!widget.readOnly) ...[
                                      IconButton(
                                        tooltip: 'Edit',
                                        visualDensity: VisualDensity.compact,
                                        constraints: const BoxConstraints(
                                          minWidth: 32,
                                          minHeight: 32,
                                        ),
                                        padding: EdgeInsets.zero,
                                        icon: const Icon(Icons.edit_outlined,
                                            size: 18),
                                        onPressed: () => _openForm(
                                          existing: item,
                                          sortedList: items,
                                          sortedIndex: i,
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Delete',
                                        visualDensity: VisualDensity.compact,
                                        constraints: const BoxConstraints(
                                          minWidth: 32,
                                          minHeight: 32,
                                        ),
                                        padding: EdgeInsets.zero,
                                        icon: const Icon(Icons.delete_outline,
                                            size: 18, color: Colors.red),
                                        onPressed: () {
                                          items.removeAt(i);
                                          _saveRecs(p, 'todos', items);
                                        },
                                      ),
                                    ],
                                  ],
                                ),
                                if ((!done && prio != 'Normal') ||
                                    isOverdue ||
                                    item['fromRound'] == true) ...[
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      if (!done && prio != 'Normal')
                                        StatusChip(prio, pColor),
                                      if (isOverdue)
                                        const StatusChip(
                                          'Overdue >1h',
                                          Color(0xFFDC2626),
                                          icon: Icons.warning_amber_rounded,
                                        ),
                                      if (item['fromRound'] == true)
                                        const StatusChip(
                                          'From Round',
                                          Color(0xFF2563EB),
                                          icon: Icons.medical_services_outlined,
                                        ),
                                    ],
                                  ),
                                ],
                                if (sub.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    sub,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      height: 1.35,
                                      color: MC.mutedOf(context),
                                    ),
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
              );
            }),
          if (!widget.readOnly)
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: _formOpen
                  ? _inlinePanel(
                      context,
                      title: _editingItem == null
                          ? 'Add To Do task'
                          : 'Edit To Do task',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_editingItem == null) ...[
                            Wrap(spacing: 6, runSpacing: 4, children: [
                              for (final qt in _quickTasks)
                                ActionChip(
                                  label: Text(qt,
                                      style: const TextStyle(fontSize: 11.5)),
                                  onPressed: () =>
                                      setState(() => _task.text = qt),
                                ),
                            ]),
                            const SizedBox(height: 10),
                          ],
                          TextField(
                            controller: _task,
                            decoration: const InputDecoration(
                              labelText: 'Task / action required',
                              hintText: 'e.g. Repeat CBC, Call cardiology...',
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              for (final pr in _priorities)
                                ChoiceChip(
                                  label: Text(pr),
                                  selected: _priority == pr,
                                  selectedColor: todoPriorityColor(pr)
                                      .withValues(alpha: 0.2),
                                  onSelected: (_) =>
                                      setState(() => _priority = pr),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          DatePickerTextField(
                            controller: _due,
                            label: 'When to do it (Date & time)',
                            hint: 'Alert triggers automatically if >1h late',
                            includeTime: true,
                          ),
                          const SizedBox(height: 6),
                          Row(children: [
                            Icon(Icons.person_outline,
                                size: 15, color: MC.mutedOf(context)),
                            const SizedBox(width: 5),
                            Text(
                              'Recorded by: ${(_editingItem?['by'] ?? '').toString().trim().isNotEmpty ? _editingItem!['by'] : appState.currentUserName} (automatic)',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: MC.mutedOf(context),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ]),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              TextButton(
                                onPressed: _closeForm,
                                child: const Text('Cancel'),
                              ),
                              const SizedBox(width: 8),
                              FilledButton(
                                onPressed: _save,
                                child: const Text('Save'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    )
                  : TextButton.icon(
                      onPressed: () => _openForm(),
                      icon: const Icon(Icons.add),
                      label: const Text('Add To Do'),
                    ),
            ),
        ],
      ),
    );
  }
}
