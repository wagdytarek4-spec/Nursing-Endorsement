import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'medicus_theme.dart';

// ================= Model + storage =================
DateTime? _parsePatientDate(String value) {
  final raw = value.trim();
  if (raw.isEmpty) return null;
  final iso = DateTime.tryParse(raw);
  if (iso != null) return DateTime(iso.year, iso.month, iso.day);
  final parts = raw.split(RegExp(r'[/.-]'));
  if (parts.length != 3) return null;
  final a = int.tryParse(parts[0]);
  final b = int.tryParse(parts[1]);
  final c = int.tryParse(parts[2]);
  if (a == null || b == null || c == null) return null;
  final year = parts[0].length == 4 ? a : (c < 100 ? 2000 + c : c);
  final month = parts[0].length == 4 ? b : b;
  final day = parts[0].length == 4 ? c : a;
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  final result = DateTime(year, month, day);
  if (result.year != year || result.month != month || result.day != day) return null;
  return result;
}

class Patient {
  final String id;
  final Map<String, String> data;
  Patient(this.id, this.data);

  // Age is derived from the birth date so cards, summaries and printouts stay current.
  String g(String k) {
    if (k == 'age') {
      final birth = _parsePatientDate(data['birth_date'] ?? '');
      if (birth != null) {
        final today = DateTime.now();
        final days = DateTime(today.year, today.month, today.day)
            .difference(birth).inDays;
        if (days >= 0) return '${days}d';
      }
    }
    return data[k] ?? '';
  }

  List<String> lines(String k) =>
      g(k).split('\n').where((e) => e.trim().isNotEmpty).toList();
  void setLines(String k, List<String> v) => data[k] = v.join('\n');
}

class PatientStore extends ChangeNotifier {
  List<Patient> items = [];
  bool loaded = false;
  bool _started = false;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _subscription;
  String? lastError;

  final _col = FirebaseFirestore.instance.collection('patients');

  Future<void> load() async {
    if (_started) return;
    _started = true;
    _subscription = _col.snapshots().listen((snap) {
      items = [
        for (final d in snap.docs)
          Patient(
            d.id,
            {for (final e in d.data().entries) e.key: e.value.toString()},
          ),
      ];
      loaded = true;
      lastError = null;
      notifyListeners();
    }, onError: (Object error) {
      loaded = true;
      lastError = 'Could not sync patient records: $error';
      notifyListeners();
    });
  }

  Future<void> save([Patient? p]) async {
    if (p == null) return;
    p.data['updated'] = DateTime.now().millisecondsSinceEpoch.toString();
    try {
      await _col.doc(p.id).set(p.data);
      lastError = null;
    } catch (error) {
      lastError = 'Could not save ${p.g('name')}: $error';
    }
    notifyListeners();
  }

  Future<void> add(Map<String, String> data) async {
    final ref = _col.doc();
    final p = Patient(ref.id, {
      ...data,
      'created': DateTime.now().millisecondsSinceEpoch.toString(),
      'updated': DateTime.now().millisecondsSinceEpoch.toString(),
    });
    try {
      await ref.set(p.data);
      items.add(p);
      lastError = null;
    } catch (error) {
      lastError = 'Could not add the patient: $error';
    }
    notifyListeners();
  }

  Future<void> remove(Patient p) async {
    try {
      await _col.doc(p.id).delete();
      items.removeWhere((item) => item.id == p.id);
      lastError = null;
    } catch (error) {
      lastError = 'Could not delete ${p.g('name')}: $error';
    }
    notifyListeners();
  }

  void touch() => notifyListeners();

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
final patientStore = PatientStore();

Color statusColor(String s) => switch (s) {
      'Critical' => const Color(0xFFD64545),
      'Watch' => const Color(0xFFE8A317),
      _ => const Color(0xFF1FA37A),
    };

String ago(String ms) {
  final t = int.tryParse(ms);
  if (t == null) return '';
  final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(t));
  if (d.inMinutes < 1) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}

Widget responsiveWrap(List<Widget> children, {int maxCols = 3}) {
  return LayoutBuilder(builder: (context, b) {
    final w = b.maxWidth;
    var n = w >= 900 ? 3 : (w >= 560 ? 2 : 1);
    if (n > maxCols) n = maxCols;
    final cw = (w - 12 * (n - 1)) / n;
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [for (final x in children) SizedBox(width: cw, child: x)],
    );
  });
}

class _Chip extends StatelessWidget {
  final String text;
  final Color color;
  const _Chip(this.text, this.color);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(text,
            style: TextStyle(
                color: color, fontSize: 11, fontWeight: FontWeight.w600)),
      );
}

// ================= List page =================
class PatientListPage extends StatefulWidget {
  const PatientListPage({super.key});

  @override
  State<PatientListPage> createState() => _PatientListPageState();
}

class _PatientListPageState extends State<PatientListPage> {
  String q = '';
  bool arch = false;

  @override
  void initState() {
    super.initState();
    if (!patientStore.loaded) patientStore.load();
  }

  Future<void> _newCase() async {
    final name = TextEditingController();
    final mrn = TextEditingController();
    final doc = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('New case'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: name,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Baby name')),
            const SizedBox(height: 10),
            TextField(
                controller: mrn,
                decoration: const InputDecoration(labelText: 'MRN')),
            const SizedBox(height: 10),
            TextField(
                controller: doc,
                decoration:
                    const InputDecoration(labelText: 'Consultant (under whom)')),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Add')),
        ],
      ),
    );
    if (ok == true && name.text.trim().isNotEmpty) {
      patientStore.add({
        'name': name.text.trim(),
        'mrn': mrn.text.trim(),
        'consultant': doc.text.trim(),
        'status': 'Stable',
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: patientStore,
      builder: (context, _) {
        final all = patientStore.items;
        final activeN = all.where((p) => p.g('archived') != '1').length;
        final archN = all.length - activeN;
        final list = all
            .where((p) => (p.g('archived') == '1') == arch)
            .where((p) =>
                '${p.g('name')} ${p.g('mrn')}'.toLowerCase().contains(q))
            .toList();
        final groups = <String, List<Patient>>{};
        for (final p in list) {
          final k =
              p.g('consultant').isEmpty ? 'Unassigned' : p.g('consultant');
          groups.putIfAbsent(k, () => []).add(p);
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (patientStore.lastError != null)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF2F0),
                  border: Border.all(color: const Color(0xFFE6A29A)),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(children: [
                  const Icon(Icons.cloud_off, color: Color(0xFFB83A32)),
                  const SizedBox(width: 8),
                  Expanded(child: Text(patientStore.lastError!,
                      style: const TextStyle(color: Color(0xFF8F2924)))),
                ]),
              ),
            Row(children: [
              Expanded(
                child: Text('$activeN babies in the unit',
                    style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: MC.navy)),
              ),
              FilledButton.icon(
                onPressed: _newCase,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('New case'),
              ),
            ]),
            const SizedBox(height: 12),
            TextField(
              onChanged: (v) => setState(() => q = v.toLowerCase()),
              decoration: const InputDecoration(
                hintText: 'Search name, MRN',
                prefixIcon: Icon(Icons.search, size: 20),
              ),
            ),
            const SizedBox(height: 10),
            Row(children: [
              ChoiceChip(
                  label: Text('Active $activeN'),
                  selected: !arch,
                  onSelected: (_) => setState(() => arch = false)),
              const SizedBox(width: 8),
              ChoiceChip(
                  label: Text('Archived $archN'),
                  selected: arch,
                  onSelected: (_) => setState(() => arch = true)),
            ]),
            if (list.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 60),
                child: Center(
                  child: Text('No babies here. Tap "New case" to add one.',
                      style: TextStyle(color: MC.muted)),
                ),
              ),
            for (final e in groups.entries) ...[
              Padding(
                padding: const EdgeInsets.only(top: 20, bottom: 8),
                child: Text(e.key,
                    style: const TextStyle(
                        color: MC.navy, fontWeight: FontWeight.w700)),
              ),
              responsiveWrap([for (final p in e.value) _PatientCard(p)]),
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
    final st = p.g('status').isEmpty ? 'Stable' : p.g('status');
    final c = statusColor(st);
    final line = [
      if (p.g('age').isNotEmpty) 'Age ${p.g('age')}',
      if (p.g('weight').isNotEmpty) 'Wt ${p.g('weight')}',
    ].join(' · ');
    final upd = ago(p.g('updated'));
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => PatientDetailPage(p: p)))
          .then((_) => patientStore.touch()),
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
                        backgroundColor: MC.blue.withValues(alpha: 0.1),
                        child: const Icon(Icons.child_care, color: MC.blue),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(p.g('name'),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 15)),
                            Text('MRN ${p.g('mrn')}',
                                style: const TextStyle(
                                    color: MC.muted, fontSize: 12)),
                          ],
                        ),
                      ),
                      _Chip(st, c),
                    ]),
                    if (p.g('consultant').isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _Chip(p.g('consultant'), MC.blue),
                    ],
                    if (line.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(line, style: const TextStyle(fontSize: 12.5)),
                    ],
                    if (p.g('dx').isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(p.g('dx'),
                          style: const TextStyle(
                              color: MC.blue,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500)),
                    ],
                    if (upd.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text('Updated $upd',
                          style:
                              const TextStyle(color: MC.muted, fontSize: 11)),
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

// ================= Detail page =================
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
  ('Export Word', Icons.description_outlined, Color(0xFF2867A8)),
];

const _commonLabs = [
  'Hb', 'HCT', 'PLT', 'TLC', 'CRP', 'Procal', 'Na', 'K', 'Ca', 'Creat',
  'Urea', 'TSB', 'DSB', 'ALT', 'AST', 'Albumin',
];

String _htmlEscape(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');

class PatientDetailPage extends StatefulWidget {
  final Patient p;
  const PatientDetailPage({super.key, required this.p});
  @override
  State<PatientDetailPage> createState() => _DetailState();
}

class _DetailState extends State<PatientDetailPage> {
  int tab = 0;
  Patient get p => widget.p;
  void _save() => patientStore.save(p);

  Widget _txt(String s) => Text(s.isEmpty ? 'No data yet' : s,
      style: s.isEmpty ? const TextStyle(color: MC.muted) : null);

  Widget _field(String k, String label, {int lines = 1, String? hint}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextFormField(
          key: ValueKey('${p.id}$k$tab'),
          initialValue: p.g(k),
          minLines: lines,
          maxLines: lines == 1 ? 1 : lines + 2,
          decoration: InputDecoration(labelText: label, hintText: hint),
          onChanged: (v) { p.data[k] = v; _save(); },
        ),
      );

  List<Map<String, dynamic>> _records(String key) {
    try {
      final decoded = jsonDecode(p.g(key));
      if (decoded is List) {
        return decoded.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      }
    } catch (_) {}
    return [];
  }

  void _saveRecords(String key, List<Map<String, dynamic>> values) {
    p.data[key] = jsonEncode(values);
    _save();
  }

  Future<String?> _ask(String title) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title), content: TextField(controller: c, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('Add')),
        ],
      ),
    );
  }

  Widget _listCard(String title, String key) {
    final items = p.lines(key);
    return SectionCard(
      title: title,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (items.isEmpty) _txt(''),
        for (var i = 0; i < items.length; i++)
          Row(children: [
            const Icon(Icons.circle, size: 6, color: MC.muted),
            const SizedBox(width: 8), Expanded(child: Text(items[i])),
            IconButton(icon: const Icon(Icons.close, size: 16), onPressed: () {
              items.removeAt(i); p.setLines(key, items); _save(); setState(() {});
            }),
          ]),
        TextButton.icon(onPressed: () async {
          final v = await _ask('Add to $title');
          if (v != null && v.isNotEmpty) { p.setLines(key, [...items, v]); _save(); setState(() {}); }
        }, icon: const Icon(Icons.add, size: 16), label: const Text('Add')),
      ]),
    );
  }

  Widget _openCard(String title, int to, Widget child) => Card(
    child: Padding(padding: const EdgeInsets.all(16), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Expanded(child: Text(title, style: const TextStyle(color: MC.navy, fontWeight: FontWeight.w700))),
          InkWell(onTap: () => setState(() => tab = to), child: const Text('Open', style: TextStyle(color: MC.blue, fontSize: 12)))
        ]), const SizedBox(height: 12), child,
      ],
    )),
  );

  Widget _bullets(List<String> items) => items.isEmpty ? _txt('') : Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [for (final item in items) Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text('•  $item'))],
  );

  Widget _labRows(bool edit) {
    final items = p.lines('labs');
    if (!edit && items.isNotEmpty) {
      final dated = items.where((line) => line.split('|').length > 2 && line.split('|')[2].trim().isNotEmpty).toList();
      if (dated.isNotEmpty) {
        dated.sort((a, b) => a.split('|')[2].compareTo(b.split('|')[2]));
        final latestDate = dated.last.split('|')[2].trim();
        items.removeWhere((line) => line.split('|').length > 2 && line.split('|')[2].trim() != latestDate);
      }
    }
    if (items.isEmpty) return _txt('');
    return Column(children: [for (var i = 0; i < items.length; i++) Padding(
      padding: const EdgeInsets.symmetric(vertical: 4), child: Row(children: [
        Expanded(child: Text(items[i].split('|').first)),
        Text(items[i].split('|').length > 1 ? items[i].split('|')[1] : '', style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(width: 8),
        Text(items[i].split('|').length > 2 ? items[i].split('|')[2] : 'Date not recorded', style: const TextStyle(color: MC.muted, fontSize: 11)),
        if (edit) IconButton(icon: const Icon(Icons.close, size: 16), onPressed: () { items.removeAt(i); p.setLines('labs', items); _save(); setState(() {}); }),
      ]),
    )]);
  }

  Future<void> _addLab() async {
    final n = TextEditingController(); final v = TextEditingController(); final date = TextEditingController(text: DateTime.now().toString().substring(0, 16));
    final ok = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
      title: const Text('Add lab'), content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Wrap(spacing: 6, children: [for (final x in _commonLabs) ActionChip(label: Text(x), onPressed: () => n.text = x)]),
        const SizedBox(height: 10), TextField(controller: n, decoration: const InputDecoration(labelText: 'Test name')),
        const SizedBox(height: 10), TextField(controller: v, decoration: const InputDecoration(labelText: 'Value')),
        const SizedBox(height: 10), TextField(controller: date, decoration: const InputDecoration(labelText: 'Date / time performed')),
      ])), actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Add'))],
    ));
    if (ok == true && n.text.trim().isNotEmpty) { p.setLines('labs', [...p.lines('labs'), '${n.text.trim()}|${v.text.trim()}|${date.text.trim()}']); _save(); setState(() {}); }
  }

  Future<void> _editInfo() async {
    await showDialog<void>(context: context, builder: (d) => AlertDialog(
      title: const Text('Patient information'), content: SizedBox(width: 420,
        child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<String>(
            value: p.g('status').isEmpty ? 'Stable' : p.g('status'),
            decoration: const InputDecoration(labelText: 'Status'),
            items: const [DropdownMenuItem(value: 'Stable', child: Text('Stable')), DropdownMenuItem(value: 'Watch', child: Text('Watch')), DropdownMenuItem(value: 'Critical', child: Text('Critical'))],
            onChanged: (v) { p.data['status'] = v ?? 'Stable'; _save(); },
          ),
          const SizedBox(height: 10), _field('name', 'Name'), _field('mrn', 'MRN'),
          _field('consultant', 'Consultant'), _field('sex', 'Sex'), _field('ga', 'GA', hint: 'e.g. 33 wk'),
          _field('birth_date', 'Birth Date', hint: 'DD/MM/YYYY'), _field('admission_date', 'Admission Date', hint: 'DD/MM/YYYY'),
          _field('age', 'Age', hint: 'e.g. 9d 15h'), _field('weight', 'Weight', hint: 'e.g. 1230 g'), _field('dx', 'Diagnosis', lines: 2),
        ]))), actions: [FilledButton(onPressed: () => Navigator.pop(d), child: const Text('Done'))],
    ));
    setState(() {});
  }

  Widget _choice(String key, List<String> options, {bool multi = false}) {
    final current = p.g(key).split(',').where((e) => e.isNotEmpty).toList();
    return Wrap(spacing: 8, runSpacing: 4, children: [for (final option in options) ChoiceChip(
      label: Text(option), selected: current.contains(option), onSelected: (selected) {
        if (multi) { selected ? current.add(option) : current.remove(option); }
        else { current.clear(); if (selected) current.add(option); }
        p.data[key] = current.join(','); _save(); setState(() {});
      })]);
  }

  Widget _label(String value) => Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(value, style: const TextStyle(color: MC.muted, fontSize: 12)));

  DateTime? _tryDate(String value) {
    final raw = value.trim();
    if (raw.isEmpty) return null;
    return DateTime.tryParse(raw) ?? DateTime.tryParse(raw.replaceFirst(' ', 'T'));
  }

  String _medDuration(Map<String, dynamic> item) {
    final start = _tryDate((item['start'] ?? '').toString());
    if (start == null) return 'Duration not set';
    final stop = _tryDate((item['stop'] ?? '').toString());
    final end = stop ?? DateTime.now();
    final startDay = DateTime(start.year, start.month, start.day);
    final endDay = DateTime(end.year, end.month, end.day);
    final days = endDay.difference(startDay).inDays + 1;
    return '${days < 1 ? 1 : days} day(s)${stop == null ? ' · ongoing' : ' · completed'}';
  }

  Future<void> _addMedication() async {
    String category = 'Medication IV';
    final name = TextEditingController();
    final start = TextEditingController(text: DateTime.now().toString().substring(0, 10));
    final stop = TextEditingController();
    final notes = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
      title: const Text('Add medication'), content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        DropdownButtonFormField<String>(value: category, decoration: const InputDecoration(labelText: 'Category'),
          items: const ['Medication IV', 'Medication Oral', 'Nebulizer', 'Infusion'].map((x) => DropdownMenuItem(value: x, child: Text(x))).toList(), onChanged: (v) { if (v != null) category = v; }),
        TextField(controller: name, decoration: const InputDecoration(labelText: 'Medication name')),
        TextField(controller: start, decoration: const InputDecoration(labelText: 'Start date (YYYY-MM-DD)')),
        TextField(controller: stop, decoration: const InputDecoration(labelText: 'Stop date (leave blank if ongoing)')),
        TextField(controller: notes, decoration: const InputDecoration(labelText: 'Dose / notes'), minLines: 2, maxLines: 3),
      ])), actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Save'))]));
    if (ok == true && name.text.trim().isNotEmpty && start.text.trim().isNotEmpty) {
      final items = _records('med_records')..add({'category': category, 'name': name.text.trim(), 'start': start.text.trim(), 'stop': stop.text.trim(), 'notes': notes.text.trim(), 'createdAt': DateTime.now().millisecondsSinceEpoch});
      _saveRecords('med_records', items); if (mounted) setState(() {});
    }
  }

  Widget _medicationTab() {
    final items = _records('med_records');
    return Column(children: [
      SectionCard(title: 'Medication Records', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (items.isEmpty) _txt(''),
        for (var i = items.length - 1; i >= 0; i--) Card(child: ListTile(
          title: Text('${items[i]['name'] ?? ''}'),
          subtitle: Text('${items[i]['category'] ?? ''} · Start: ${items[i]['start'] ?? '-'} · Stop: ${(items[i]['stop'] ?? '').toString().isEmpty ? 'Ongoing' : items[i]['stop']}\n${_medDuration(items[i])}${(items[i]['notes'] ?? '').toString().isEmpty ? '' : '\n${items[i]['notes']}'}'), isThreeLine: true,
          trailing: PopupMenuButton<String>(onSelected: (v) {
            if (v == 'complete') { items[i]['stop'] = DateTime.now().toString().substring(0, 10); _saveRecords('med_records', items); setState(() {}); }
            if (v == 'delete') { items.removeAt(i); _saveRecords('med_records', items); setState(() {}); }
          }, itemBuilder: (_) => [if ((items[i]['stop'] ?? '').toString().isEmpty) const PopupMenuItem(value: 'complete', child: Text('Mark completed')), const PopupMenuItem(value: 'delete', child: Text('Delete'))]),
        )),
        TextButton.icon(onPressed: _addMedication, icon: const Icon(Icons.add), label: const Text('Add medication')),
      ])),
      const SizedBox(height: 12),
      if (p.lines('meds').isNotEmpty) _listCard('Previous medication notes', 'meds'),
      if (p.g('abx').trim().isNotEmpty) SectionCard(title: 'Previous antibiotic notes', child: _field('abx', 'Legacy notes', lines: 3)),
    ]);
  }

  Widget _ventTab() {
    final type = p.g('vent_type');
    final isVent = type == 'Ventilator';
    final isCpap = type == 'CPAP';
    final isNasal = type == 'Nasal Cannula' || type == 'High Flow';
    return SectionCard(title: 'Respiratory Support', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _label('Type of support'),
      _choice('vent_type', ['Ventilator', 'CPAP', 'High Flow', 'Nasal Cannula', 'Head Box', 'Room Air']),
      const SizedBox(height: 14),
      if (isVent) ...[
        _field('vent_mode', 'Mode', hint: 'e.g. SIMV / AC / PSV'),
        _field('vent_pip', 'PIP'), _field('vent_peep', 'PEEP'),
        _field('vent_fio2', 'FiO2 (%)'), _field('vent_rate', 'Rate / min'),
      ] else if (isCpap) ...[
        _field('vent_peep', 'PEEP'), _field('vent_fio2', 'FiO2 (%)'),
      ] else if (isNasal) ...[
        _field('vent_flow', 'Flow (L/min)'), _field('vent_fio2', 'FiO2 (%)'),
      ] else if (type == 'Head Box') ...[
        _field('vent_fio2', 'FiO2 (%)'),
      ] else if (type == 'Room Air') ...[
        const Text('Room air — no supplemental oxygen.'),
      ] else ...[
        const Text('Select the current respiratory support to show its relevant settings.'),
      ],
      const SizedBox(height: 8), _field('vent_notes', 'Notes', lines: 3),
    ]));
  }

  Future<void> _addConnection() async {
    final type = TextEditingController(); final size = TextEditingController();
    final secured = TextEditingController(); final date = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
      title: const Text('Add connection / line'), content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: type, decoration: const InputDecoration(labelText: 'Connection type (any type)')),
        TextField(controller: size, decoration: const InputDecoration(labelText: 'Size')),
        TextField(controller: secured, decoration: const InputDecoration(labelText: 'Secured / fixed at')),
        TextField(controller: date, decoration: const InputDecoration(labelText: 'Insertion date')),
      ])), actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Save'))],
    ));
    if (ok == true && type.text.trim().isNotEmpty) {
      final items = _records('connections')..add({'type': type.text.trim(), 'size': size.text.trim(), 'secured': secured.text.trim(), 'date': date.text.trim(), 'createdAt': DateTime.now().millisecondsSinceEpoch});
      _saveRecords('connections', items); setState(() {});
    }
  }

  Widget _connectionTab() {
    final items = _records('connections');
    return SectionCard(title: 'Connections / Lines', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (items.isEmpty) _txt(''),
      for (var i = 0; i < items.length; i++) Card(child: ListTile(
        title: Text((items[i]['type'] ?? '').toString()),
        subtitle: Text('Size: ${items[i]['size'] ?? '-'}   |   Secured at: ${items[i]['secured'] ?? '-'}   |   Insertion date: ${items[i]['date'] ?? '-'}'),
        trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () { items.removeAt(i); _saveRecords('connections', items); setState(() {}); }),
      )),
      TextButton.icon(onPressed: _addConnection, icon: const Icon(Icons.add), label: const Text('Add connection')),
    ]));
  }

  Widget _feedTab() => SectionCard(title: 'Feeding', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    _label('Feeding status / route'), _choice('feed_route', ['NPO', 'Oral feeding', 'Ryle tube', 'Gastric tube']),
    const SizedBox(height: 14), _field('feed_milk', 'Milk type', hint: 'Breast milk / Formula / ...'),
    _field('feed_amount', 'Quantity', hint: 'e.g. 15 ml'), _field('feed_freq', 'Interval', hint: 'e.g. every 3 hours'),
    _field('feed_notes', 'Notes', lines: 3),
  ]));

  Future<void> _addImaging() async {
    String kind = 'Echo';
    final date = TextEditingController(text: DateTime.now().toString().substring(0, 16));
    final result = TextEditingController();
    final notes = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
      title: const Text('Add imaging'), content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        DropdownButtonFormField<String>(value: kind, decoration: const InputDecoration(labelText: 'Study'),
          items: const ['Echo', 'Transfontanelle', 'Renal', 'CT', 'Ultrasound', 'Other'].map((x) => DropdownMenuItem(value: x, child: Text(x))).toList(),
          onChanged: (v) { if (v != null) kind = v; }),
        TextField(controller: date, decoration: const InputDecoration(labelText: 'Date / time')),
        TextField(controller: result, decoration: const InputDecoration(labelText: 'Findings / result'), minLines: 2, maxLines: 4),
        TextField(controller: notes, decoration: const InputDecoration(labelText: 'Notes'), minLines: 2, maxLines: 3),
      ])), actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Save'))]));
    if (ok == true && (result.text.trim().isNotEmpty || kind.isNotEmpty)) {
      final items = _records('imaging_records')..add({'type': kind, 'date': date.text.trim(), 'result': result.text.trim(), 'notes': notes.text.trim(), 'createdAt': DateTime.now().millisecondsSinceEpoch});
      _saveRecords('imaging_records', items); if (mounted) setState(() {});
    }
  }

  Widget _imagingTab() {
    final items = _records('imaging_records');
    return SectionCard(title: 'Imaging', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (items.isEmpty) _txt(''),
      for (var i = items.length - 1; i >= 0; i--) Card(child: ListTile(
        title: Text('${items[i]['type'] ?? 'Study'}'), subtitle: Text('${items[i]['date'] ?? ''}\n${items[i]['result'] ?? ''}${(items[i]['notes'] ?? '').toString().isEmpty ? '' : '\nNotes: ${items[i]['notes']}'}'), isThreeLine: true,
        trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () { items.removeAt(i); _saveRecords('imaging_records', items); setState(() {}); }))),
      TextButton.icon(onPressed: _addImaging, icon: const Icon(Icons.add), label: const Text('Add imaging study')),
      if (p.g('imaging').trim().isNotEmpty) ...[const Divider(), const Text('Previous notes', style: TextStyle(fontWeight: FontWeight.w700)), _field('imaging', 'Legacy imaging notes', lines: 4)],
    ]));
  }

  Future<void> _addCulture() async {
    String type = 'Blood';
    final date = TextEditingController(text: DateTime.now().toString().substring(0, 16));
    final result = TextEditingController();
    final notes = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
      title: const Text('Add culture'), content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        DropdownButtonFormField<String>(value: type, decoration: const InputDecoration(labelText: 'Culture type'),
          items: const ['Blood', 'Urine', 'CSF', 'Tracheal aspirate', 'Other'].map((x) => DropdownMenuItem(value: x, child: Text(x))).toList(), onChanged: (v) { if (v != null) type = v; }),
        TextField(controller: date, decoration: const InputDecoration(labelText: 'Collection date / time')),
        TextField(controller: result, decoration: const InputDecoration(labelText: 'Result'), minLines: 2, maxLines: 4),
        TextField(controller: notes, decoration: const InputDecoration(labelText: 'Notes'), minLines: 2, maxLines: 3),
      ])), actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Save'))]));
    if (ok == true) { final items = _records('cultures')..add({'type': type, 'date': date.text.trim(), 'result': result.text.trim(), 'notes': notes.text.trim(), 'createdAt': DateTime.now().millisecondsSinceEpoch}); _saveRecords('cultures', items); if (mounted) setState(() {}); }
  }

  Widget _cultureTab() {
    final items = _records('cultures');
    return SectionCard(title: 'Cultures', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (items.isEmpty) _txt(''),
      for (var i = items.length - 1; i >= 0; i--) Card(child: ListTile(
        title: Text('${items[i]['type'] ?? 'Culture'} culture'), subtitle: Text('${items[i]['date'] ?? ''}\n${items[i]['result'] ?? 'Pending'}${(items[i]['notes'] ?? '').toString().isEmpty ? '' : '\nNotes: ${items[i]['notes']}'}'), isThreeLine: true,
        trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () { items.removeAt(i); _saveRecords('cultures', items); setState(() {}); }))),
      TextButton.icon(onPressed: _addCulture, icon: const Icon(Icons.add), label: const Text('Add culture')),
      if (p.g('abx').trim().isNotEmpty) ...[const Divider(), const Text('Previous antibiotic / culture notes', style: TextStyle(fontWeight: FontWeight.w700)), _field('abx', 'Legacy notes', lines: 3)],
    ]));
  }

  Future<void> _addBloodProduct() async {
    String type = 'PRBCs';
    final date = TextEditingController(text: DateTime.now().toString().substring(0, 16));
    final volume = TextEditingController();
    final notes = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
      title: const Text('Add blood product'), content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        DropdownButtonFormField<String>(value: type, decoration: const InputDecoration(labelText: 'Product'),
          items: const ['PRBCs', 'FFP', 'Platelets', 'Other'].map((x) => DropdownMenuItem(value: x, child: Text(x))).toList(), onChanged: (v) { if (v != null) type = v; }),
        TextField(controller: date, decoration: const InputDecoration(labelText: 'Date / time')),
        TextField(controller: volume, decoration: const InputDecoration(labelText: 'Volume (ml)'), keyboardType: TextInputType.number),
        TextField(controller: notes, decoration: const InputDecoration(labelText: 'Notes'), minLines: 2, maxLines: 3),
      ])), actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Save'))]));
    if (ok == true) { final items = _records('blood_products')..add({'type': type, 'date': date.text.trim(), 'volume': volume.text.trim(), 'notes': notes.text.trim(), 'createdAt': DateTime.now().millisecondsSinceEpoch}); _saveRecords('blood_products', items); if (mounted) setState(() {}); }
  }

  Widget _bloodProductsTab() {
    final items = _records('blood_products');
    return SectionCard(title: 'Blood Products', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (items.isEmpty) _txt(''),
      for (var i = items.length - 1; i >= 0; i--) Card(child: ListTile(
        title: Text('${items[i]['type'] ?? 'Product'} — ${items[i]['volume'] ?? '-'} ml'), subtitle: Text('${items[i]['date'] ?? ''}${(items[i]['notes'] ?? '').toString().isEmpty ? '' : '\n${items[i]['notes']}'}'),
        trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () { items.removeAt(i); _saveRecords('blood_products', items); setState(() {}); }))),
      TextButton.icon(onPressed: _addBloodProduct, icon: const Icon(Icons.add), label: const Text('Add blood product')),
    ]));
  }

  Widget _timelineTab() {
    final entries = <Map<String, dynamic>>[];
    void addRecords(String key, String label, String Function(Map<String, dynamic>) detail) {
      for (final r in _records(key)) { entries.add({'label': label, 'detail': detail(r), 'date': (r['date'] ?? r['timestamp'] ?? '').toString(), 'sort': (r['createdAt'] is num ? r['createdAt'] as num : 0)}); }
    }
    addRecords('events', 'Event', (r) => '${r['event'] ?? ''} ${r['action'] ?? ''}'.trim());
    addRecords('follow_ups', 'Follow Up', (r) => (r['note'] ?? '').toString());
    addRecords('connections', 'Connection', (r) => '${r['type'] ?? ''} — ${r['size'] ?? ''} — Fixed at ${r['secured'] ?? ''}');
    addRecords('imaging_records', 'Imaging', (r) => '${r['type'] ?? ''}: ${r['result'] ?? ''}');
    addRecords('cultures', 'Culture', (r) => '${r['type'] ?? ''}: ${r['result'] ?? 'Pending'}');
    addRecords('blood_products', 'Blood Product', (r) => '${r['type'] ?? ''} — ${r['volume'] ?? ''} ml');
    for (final line in p.lines('labs')) { final parts = line.split('|'); entries.add({'label': 'Lab', 'detail': '${parts.first}: ${parts.length > 1 ? parts[1] : ''}', 'date': parts.length > 2 ? parts[2] : '', 'sort': 0}); }
    entries.sort((a,b) => (b['sort'] as num).compareTo(a['sort'] as num));
    return SectionCard(title: 'Patient Timeline', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (p.g('admission_date').isNotEmpty) ListTile(leading: const Icon(Icons.login, color: MC.blue), title: const Text('Admission'), subtitle: Text(p.g('admission_date'))),
      if (entries.isEmpty) _txt('No timeline entries yet.'),
      for (final e in entries) ListTile(dense: true, leading: const Icon(Icons.circle, size: 9, color: MC.blue), title: Text(e['label'] as String), subtitle: Text('${e['date']}\n${e['detail']}')),
    ]));
  }

  Future<void> _addEvent() async {
    final event = TextEditingController(); final date = TextEditingController(); final action = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
      title: const Text('Add event'), content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: event, decoration: const InputDecoration(labelText: 'Event / observation')),
        TextField(controller: date, decoration: const InputDecoration(labelText: 'Date / time')),
        TextField(controller: action, decoration: const InputDecoration(labelText: 'Action taken'), maxLines: 2),
      ])), actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Save'))],
    ));
    if (ok == true && event.text.trim().isNotEmpty) {
      final items = _records('events')..add({'event': event.text.trim(), 'date': date.text.trim(), 'action': action.text.trim(), 'createdAt': DateTime.now().millisecondsSinceEpoch});
      _saveRecords('events', items); setState(() {});
    }
  }

  Widget _eventTab() {
    final items = _records('events');
    return SectionCard(title: 'Events', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (items.isEmpty) _txt(''),
      for (var i = 0; i < items.length; i++) Card(child: ListTile(
        title: Text((items[i]['event'] ?? '').toString()), subtitle: Text('${items[i]['date'] ?? ''}\nAction: ${items[i]['action'] ?? '-'}'), isThreeLine: true,
        trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () { items.removeAt(i); _saveRecords('events', items); setState(() {}); }),
      )),
      TextButton.icon(onPressed: _addEvent, icon: const Icon(Icons.add), label: const Text('Add event')),
    ]));
  }

  Future<void> _addFollowUp() async {
    final note = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
      title: const Text('Add follow-up'),
      content: TextField(controller: note, autofocus: true, minLines: 3, maxLines: 6,
        decoration: const InputDecoration(labelText: 'Follow-up note', hintText: 'Write the patient follow-up...')),
      actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Save'))],
    ));
    if (ok == true && note.text.trim().isNotEmpty) {
      final now = DateTime.now();
      final stamp = '${now.day.toString().padLeft(2, "0")}/${now.month.toString().padLeft(2, "0")}/${now.year} ${now.hour.toString().padLeft(2, "0")}:${now.minute.toString().padLeft(2, "0")}';
      final items = _records('follow_ups')..add({'note': note.text.trim(), 'timestamp': stamp, 'createdAt': now.millisecondsSinceEpoch});
      _saveRecords('follow_ups', items);
      if (mounted) setState(() {});
    }
  }

  Widget _followUpTab() {
    final items = _records('follow_ups');
    items.sort((a, b) => ((b['createdAt'] ?? 0) as num).compareTo((a['createdAt'] ?? 0) as num));
    return SectionCard(title: 'Follow Up', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (items.isEmpty) _txt(''),
      for (var i = 0; i < items.length; i++) Card(child: ListTile(
        leading: const Icon(Icons.assignment_turned_in_outlined, color: MC.blue),
        title: Text((items[i]['note'] ?? '').toString()),
        subtitle: Text((items[i]['timestamp'] ?? '').toString()),
        trailing: IconButton(
          tooltip: 'Delete follow-up',
          icon: const Icon(Icons.close, color: Colors.red),
          onPressed: () {
            items.removeAt(i);
            _saveRecords('follow_ups', items);
            setState(() {});
          },
        ),
      )),
      TextButton.icon(onPressed: _addFollowUp, icon: const Icon(Icons.add), label: const Text('Add follow-up')),
    ]));
  }

  void _exportWord({Patient? only}) {
    final all = only == null ? patientStore.items : <Patient>[only];
    if (all.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No patient cases to print.')),
      );
      return;
    }

    String show(String value) => value.trim().isEmpty
        ? '-'
        : _htmlEscape(value.trim()).replaceAll('\n', '<br>');

    List<Map<String, dynamic>> decodeFor(Patient baby, String key) {
      try {
        final decoded = jsonDecode(baby.g(key));
        if (decoded is List) {
          return decoded.whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e)).toList();
        }
      } catch (_) {}
      return [];
    }

    final out = StringBuffer('''<!DOCTYPE html>
<html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>NICU Endorsement</title><style>
@page { size: A4 landscape; margin: 8mm; }
* { box-sizing: border-box; }
body { font-family: Arial, Helvetica, sans-serif; color: #111; margin: 0; font-size: 8pt; }
h1 { text-align: center; color: #173B5E; font-size: 19pt; letter-spacing: 1.2px; margin: 0 0 1.5mm; font-weight: 800; }
.subtitle { text-align:center; color:#168C91; font-size:7.5pt; letter-spacing:2px; font-weight:bold; margin-bottom:3mm; }
.top-header { position:relative; min-height:23mm; padding-right:29mm; }
.top-header h1 { padding-top:2mm; }
.nicu-sticker { position:absolute; right:0; top:0; width:26mm; height:23mm; object-fit:contain; }
.brand-line { width:42mm; height:2px; background:#168C91; margin:0 auto 4mm; }
.header-fields { width:100%; border-collapse:separate; border-spacing:3px; margin-bottom:4mm; }
.header-fields td { border:1px solid #B8CDD8; border-left:3px solid #168C91; border-radius:3px; padding:7px 8px; height:10mm; font-weight:bold; color:#173B5E; background:#F3F8FA; }
table { width: 100%; border-collapse: collapse; table-layout: fixed; }
thead { display: table-header-group; }
tr { page-break-inside: avoid; break-inside: avoid; }
th, td { border: 1px solid #AABBC7; padding: 5px; vertical-align: top; text-align: left; overflow-wrap: anywhere; }
th { background: #173B5E; color:#fff; text-align: center; font-weight: bold; font-size: 7.5pt; border-color:#173B5E; }
td { line-height: 1.3; }
.patient { width: 15%; }
th.patient { background:#173B5E; color:#fff; }
td.patient { background:#EDF5F7; }
.med { width: 14%; } .conn { width: 13%; } .feed { width: 12%; }
.labs { width: 13%; } .vent { width: 13%; } .events { width: 20%; }
.name { color:#173B5E; font-weight: bold; font-size: 9pt; margin-bottom: 3px; }
hr { border: 0; border-top: 1px solid #C7D9E1; margin: 4px 0; }
@media screen { body { padding: 12px; background:#F5F8FA; } }
</style></head><body>
<div class="top-header">
<h1>✚ NICU ENDORSEMENT</h1>
<div class="subtitle">NEONATAL INTENSIVE CARE UNIT</div>
<img class="nicu-sticker" alt="NICU Awareness sticker" src="data:image/jpeg;base64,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">
</div>
<div class="brand-line"></div>
<table class="header-fields"><tr><td>Charge Nurse: __________________</td><td>Date: <span id="printDate"></span></td><td>Time: <span id="printTime"></span></td><td>Shift: ______________</td></tr></table>
<table><thead><tr>
<th class="patient">Patient information</th><th class="med">Medication</th>
<th class="conn">Connection</th><th class="feed">Feeding</th>
<th class="labs">Labs</th><th class="vent">Ventilator / Support</th>
<th class="events">Events &amp; Others</th>
</tr></thead><tbody>''');

    for (final baby in all) {
      final patient = '''<div class="name">${show(baby.g('name'))}</div>
MRN: ${show(baby.g('mrn'))}<br>Age: ${show(baby.g('age'))}<br>
Sex: ${show(baby.g('sex'))}<br>GA: ${show(baby.g('ga'))}<br>
Weight: ${show(baby.g('weight'))}<br>Consultant: ${show(baby.g('consultant'))}<br>
Birth: ${show(baby.g('birth_date'))}<br>Admission: ${show(baby.g('admission_date'))}<br>
Diagnosis: ${show(baby.g('dx'))}''';

      final meds = <String>[
        ...decodeFor(baby, 'med_records').map((m) => '${m['category'] ?? ''}: ${m['name'] ?? ''} (Start: ${m['start'] ?? '-'}; Stop: ${(m['stop'] ?? '').toString().isEmpty ? 'Ongoing' : m['stop']}) ${m['notes'] ?? ''}'),
        ...baby.lines('meds'),
        if (baby.g('abx').trim().isNotEmpty)
          'Antibiotics / cultures: ${baby.g('abx').trim()}',
      ];
      final medication = meds.isEmpty ? '-' : meds.map(show).join('<br>');

      final connections = decodeFor(baby, 'connections');
      final connectionHtml = connections.isEmpty ? '-' : connections.map((c) =>
        '<b>${show((c['type'] ?? '').toString())}</b><br>Size: ${show((c['size'] ?? '').toString())}<br>Secured at: ${show((c['secured'] ?? '').toString())}<br>Insertion: ${show((c['date'] ?? '').toString())}'
      ).join('<hr>');

      final feeding = '''Status / route: ${show(baby.g('feed_route'))}<br>
Milk: ${show(baby.g('feed_milk'))}<br>Quantity: ${show(baby.g('feed_amount'))}<br>
Interval: ${show(baby.g('feed_freq'))}<br>Notes: ${show(baby.g('feed_notes'))}''';

      final labItems = <String>[
        ...baby.lines('labs').map((line) { final parts = line.split('|'); return '${parts[0]}: ${parts.length > 1 ? parts[1] : ''}  (Date: ${parts.length > 2 ? parts[2] : '-'})'; }),
        if (baby.g('gas').trim().isNotEmpty) 'Gas: ${baby.g('gas').trim()}',
      ];
      final labsHtml = labItems.isEmpty ? '-' : labItems.map(show).join('<br>');

      final ventilation = '''Support: ${show(baby.g('vent_type'))}<br>
Mode: ${show(baby.g('vent_mode'))}<br>PEEP: ${show(baby.g('vent_peep'))}<br>
PIP: ${show(baby.g('vent_pip').isEmpty ? baby.g('vent_bip') : baby.g('vent_pip'))}<br>Flow: ${show(baby.g('vent_flow'))}<br>FiO2: ${show(baby.g('vent_fio2'))}<br>
Rate: ${show(baby.g('vent_rate'))}<br>Notes: ${show(baby.g('vent_notes'))}''';

      final otherParts = <String>[];
      final events = decodeFor(baby, 'events');
      if (events.isNotEmpty) {
        otherParts.add('<b>Events</b><br>' + events.map((e) =>
          '${show((e['date'] ?? '').toString())} - ${show((e['event'] ?? '').toString())}<br>Action: ${show((e['action'] ?? '').toString())}'
        ).join('<hr>'));
      }
      final followUps = decodeFor(baby, 'follow_ups');
      if (followUps.isNotEmpty) {
        otherParts.add('<b>Follow Up</b><br>' + followUps.map((f) =>
          '${show((f['timestamp'] ?? '').toString())}: ${show((f['note'] ?? '').toString())}'
        ).join('<hr>'));
      }
      if (baby.g('history').trim().isNotEmpty) {
        otherParts.add('<b>History</b><br>${show(baby.g('history'))}');
      }
      if (baby.g('rounds').trim().isNotEmpty) {
        otherParts.add('<b>Rounds</b><br>${show(baby.g('rounds'))}');
      }
      if (baby.g('imaging').trim().isNotEmpty) {
        otherParts.add('<b>Imaging</b><br>${show(baby.g('imaging'))}');
      }
      final imagingRecords = decodeFor(baby, 'imaging_records');
      if (imagingRecords.isNotEmpty) otherParts.add('<b>Imaging studies</b><br>' + imagingRecords.map((r) => '${show((r['type'] ?? '').toString())} — ${show((r['date'] ?? '').toString())}<br>${show((r['result'] ?? '').toString())}').join('<hr>'));
      final cultures = decodeFor(baby, 'cultures');
      if (cultures.isNotEmpty) otherParts.add('<b>Cultures</b><br>' + cultures.map((r) => '${show((r['type'] ?? '').toString())} — ${show((r['date'] ?? '').toString())}<br>${show((r['result'] ?? 'Pending').toString())}').join('<hr>'));
      final bloodProducts = decodeFor(baby, 'blood_products');
      if (bloodProducts.isNotEmpty) otherParts.add('<b>Blood Products</b><br>' + bloodProducts.map((r) => '${show((r['type'] ?? '').toString())} — ${show((r['volume'] ?? '').toString())} ml — ${show((r['date'] ?? '').toString())}').join('<hr>'));
      final noteParts = <String>[];
      for (final entry in baby.data.entries) {
        if (entry.key.toLowerCase().contains('note') && entry.value.trim().isNotEmpty && entry.key.toLowerCase() != 'follow_ups') {
          noteParts.add('<b>${show(entry.key.replaceAll('_', ' '))}:</b> ${show(entry.value.trim())}');
        }
      }
      for (final key in ['med_records', 'imaging_records', 'cultures', 'blood_products']) {
        for (final record in decodeFor(baby, key)) {
          final note = (record['notes'] ?? '').toString().trim();
          if (note.isNotEmpty) {
            final section = key == 'med_records' ? 'Medication' : key == 'imaging_records' ? 'Imaging' : key == 'cultures' ? 'Culture' : 'Blood Product';
            noteParts.add('<b>$section — ${show((record['name'] ?? record['type'] ?? '').toString())}:</b> ${show(note)}');
          }
        }
      }
      if (noteParts.isNotEmpty) otherParts.add('<b>Section Notes</b><br>' + noteParts.join('<br>'));
      final others = otherParts.isEmpty ? '-' : otherParts.join('<hr>');

      out.write('<tr><td class="patient">$patient</td><td>$medication</td><td>$connectionHtml</td><td>$feeding</td><td>$labsHtml</td><td>$ventilation</td><td>$others</td></tr>');
    }

    out.write('''</tbody></table>
<script>
(function(){var n=new Date();var d=document.getElementById('printDate');var t=document.getElementById('printTime');if(d)d.textContent=n.toLocaleDateString();if(t)t.textContent=n.toLocaleTimeString([], {hour:'2-digit',minute:'2-digit'});})();
window.addEventListener('load', function(){ setTimeout(function(){ window.print(); }, 400); });</script>
</body></html>''');

    final blob = html.Blob([out.toString()], 'text/html');
    final printUrl = html.Url.createObjectUrlFromBlob(blob);
    html.window.open(printUrl, 'nicuEndorsementPrint');
  }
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
      if (key.toLowerCase().contains('note') && key.toLowerCase() != 'follow_ups') {
        final label = key.replaceAll(RegExp(r'([a-z])([A-Z])'), r'$1 $2')
            .replaceAll('_', ' ').trim();
        add(_noteSection(key), label.isEmpty ? 'Notes' : label, entry.value);
      }
    }

    for (final item in _records('med_records')) {
      add('Medications', (item['name'] ?? 'Medication').toString(), (item['notes'] ?? '').toString());
    }
    for (final item in _records('imaging_records')) {
      add('Imaging', (item['type'] ?? 'Imaging').toString(), (item['notes'] ?? '').toString());
    }
    for (final item in _records('cultures')) {
      add('Culture', '${item['type'] ?? 'Culture'} culture', (item['notes'] ?? '').toString());
    }
    for (final item in _records('blood_products')) {
      add('Blood Products', (item['type'] ?? 'Blood product').toString(), (item['notes'] ?? '').toString());
    }
    return groups;
  }

  Widget _summaryNotesCard() {
    final groups = _summaryNoteGroups();
    if (groups.isEmpty) return const SizedBox.shrink();
    return SectionCard(title: 'Section Notes', child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [for (final entry in groups.entries) Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(entry.key, style: const TextStyle(fontWeight: FontWeight.w700, color: MC.blue)),
          const SizedBox(height: 4),
          for (final note in entry.value) Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Text('• $note'),
          ),
        ]),
      )],
    ));
  }

  Widget _summary() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    responsiveWrap([
      _openCard('Ventilation', 9, _txt([p.g('vent_type'), p.g('vent_mode'), if (p.g('vent_pip').isNotEmpty) 'PIP ${p.g('vent_pip')}', if (p.g('vent_peep').isNotEmpty) 'PEEP ${p.g('vent_peep')}', if (p.g('vent_fio2').isNotEmpty) 'FiO2 ${p.g('vent_fio2')}', if (p.g('vent_flow').isNotEmpty) 'Flow ${p.g('vent_flow')}'].where((e) => e.isNotEmpty).join(' · '))),
      _openCard('Connections', 10, _bullets(_records('connections').map((r) => '${r['type'] ?? ''} — Size ${r['size'] ?? '-'} — Fixed at ${r['secured'] ?? '-'}').toList())),
      _openCard('Feeding', 11, _txt([p.g('feed_route'), p.g('feed_milk'), p.g('feed_amount'), p.g('feed_freq')].where((e) => e.isNotEmpty).join(' · '))),
      _openCard('Events', 12, _txt('${_records('events').length} events')),
      _openCard('Follow Up', 13, _txt(_records('follow_ups').isEmpty ? 'No follow-ups yet' : _records('follow_ups').last['note'].toString())),
      _openCard('Medications', 8, _bullets([..._records('med_records').map((r) => '${r['name']} (${r['category']}) · ${_medDuration(r)}'), ...p.lines('meds')])),
      _openCard('Latest labs', 3, _labRows(false)),
      _openCard('Latest gas', 3, _txt(p.g('gas'))),
      _openCard('Imaging', 4, _txt('${_records('imaging_records').length} studies')),
      _openCard('Cultures', 5, _txt('${_records('cultures').length} cultures')),
      _openCard('Blood Products', 6, _txt('${_records('blood_products').length} records')),
      _openCard('Patient Timeline', 7, _txt('View chronological patient events')),
    ], maxCols: 2),
    const SizedBox(height: 12),
    _summaryNotesCard(),
  ]);

  Widget _body() => switch (tab) {
    0 => _summary(),
    1 => SectionCard(title: 'History', child: _field('history', 'Birth details, maternal history...', lines: 8)),
    2 => SectionCard(title: 'Rounds', child: _field('rounds', 'Daily rounds notes', lines: 8)),
    3 => Column(children: [SectionCard(title: 'Labs', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _labRows(true), TextButton.icon(onPressed: _addLab, icon: const Icon(Icons.add, size: 16), label: const Text('Add lab')),
    ])), const SizedBox(height: 12), SectionCard(title: 'Gas', child: _field('gas', 'Gas results', lines: 3))]),
    4 => _imagingTab(),
    5 => _cultureTab(),
    6 => _bloodProductsTab(),
    7 => _timelineTab(),
    8 => _medicationTab(),
    9 => _ventTab(),
    10 => _connectionTab(),
    11 => _feedTab(),
    12 => _eventTab(),
    13 => _followUpTab(),
    _ => SectionCard(title: 'Export all patient cases', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Choose whether to print this patient only or all patients in the unit. In the browser print dialog, you can select Save as PDF.'),
      const SizedBox(height: 12),
      Wrap(spacing: 10, runSpacing: 10, children: [
        FilledButton.icon(onPressed: () => _exportWord(only: p), icon: const Icon(Icons.person_outline), label: const Text('Print this patient')),
        OutlinedButton.icon(onPressed: () => _exportWord(), icon: const Icon(Icons.groups_outlined), label: const Text('Print all patients')),
      ]),
    ])),
  };


  Widget _iconBar() => Card(child: SingleChildScrollView(scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4), child: Row(children: [
      for (var i = 0; i < _tabs.length; i++) InkWell(borderRadius: BorderRadius.circular(12), onTap: () {
        setState(() => tab = i);
      }, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6), child: Column(children: [
        Container(width: 46, height: 46, decoration: BoxDecoration(color: _tabs[i].$3, borderRadius: BorderRadius.circular(14), border: tab == i ? Border.all(color: MC.navy, width: 2.5) : null),
          child: Icon(_tabs[i].$2, color: Colors.white)), const SizedBox(height: 4),
        Text(_tabs[i].$1, style: TextStyle(fontSize: 11, fontWeight: tab == i ? FontWeight.w700 : FontWeight.w500, color: tab == i ? MC.navy : MC.muted)),
      ]))),
    ])));

  Widget _info(String label, String value) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(label, style: const TextStyle(color: MC.muted, fontSize: 11)),
    Text(value.isEmpty ? '-' : value, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
  ]);

  @override
  Widget build(BuildContext context) {
    final st = p.g('status').isEmpty ? 'Stable' : p.g('status');
    return Scaffold(
      appBar: AppBar(title: Text(p.g('name')), backgroundColor: Colors.white, surfaceTintColor: Colors.transparent,
        actions: [IconButton(tooltip: 'Edit info', icon: const Icon(Icons.edit_outlined), onPressed: _editInfo),
          PopupMenuButton<String>(onSelected: (v) async {
            final nav = Navigator.of(context);
            if (v == 'archive') { p.data['archived'] = p.g('archived') == '1' ? '' : '1'; _save(); nav.pop(); }
            else { final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
              title: Text('Delete ${p.g('name')}?'), actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete'))]));
              if (ok == true) { patientStore.remove(p); nav.pop(); }
            }
          }, itemBuilder: (c) => [PopupMenuItem(value: 'archive', child: Text(p.g('archived') == '1' ? 'Restore' : 'Archive')),
            const PopupMenuItem(value: 'delete', child: Text('Delete'))]),
        ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [CircleAvatar(radius: 22, backgroundColor: MC.blue.withValues(alpha: 0.1), child: const Icon(Icons.child_care, color: MC.blue)),
            const SizedBox(width: 12), Expanded(child: Text('${p.g('name')}\nMRN ${p.g('mrn')}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15))), _Chip(st, statusColor(st))]),
          const SizedBox(height: 14), Wrap(spacing: 24, runSpacing: 10, children: [
            _info('Sex', p.g('sex')), _info('GA', p.g('ga')), _info('Birth Date', p.g('birth_date')),
            _info('Admission Date', p.g('admission_date')), _info('Age', p.g('age')), _info('Weight', p.g('weight')), _info('Consultant', p.g('consultant')),
          ]),
          if (p.g('dx').isNotEmpty) ...[const SizedBox(height: 12), Text(p.g('dx'), style: const TextStyle(color: MC.blue))],
        ]))),
        const SizedBox(height: 12), _iconBar(), const SizedBox(height: 12), _body(), const SizedBox(height: 30),
      ]),
    );
  }
}
