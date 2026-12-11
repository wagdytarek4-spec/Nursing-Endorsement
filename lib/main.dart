import 'medicus_theme.dart';
import 'dart:convert';
import 'app_state.dart';
import 'auth_gate.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'patients_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';

const defaultLabs = ['HB','PLT','TLC','CRP','Procal','ALT','AST','TSB','Albumin','Urea','Creat','Na','K','Ca','Mg','PT','PTT','INR'];
const headFields = {'charge':'Charge Nurse','date':'Date','shift':'Shift','adm':'Admission','dis':'Discharge'};
const patientFields = {'name':'Name / code','mrn':'MRN','dx':'D.X','dr':'DR','wt':'W.T','age':'AGE','ga':'G.A','ad':'A.D','bd':'B.D'};
const acLabel = {'s':'Stable','w':'Watch','c':'Critical'};
const acColor = {'s':Colors.green,'w':Colors.orange,'c':Colors.red};
const acRank = {'c':0,'w':1,'s':2};

String fmt(DateTime d) => '${d.year}-${d.month.toString().padLeft(2,'0')}-${d.day.toString().padLeft(2,'0')}';
String longD(String d) => '${d.substring(8)}/${d.substring(5,7)}/${d.substring(0,4)}';
String shortD(String d) => '${d.substring(8)}/${d.substring(5,7)}';

class Store extends ChangeNotifier {
  Map<String,dynamic> head = {};
  List<String> labNames = List.of(defaultLabs);
  List<Map<String,dynamic>> pts = [];
  SharedPreferences? sp;
  Future<void> load() async {
    sp = await SharedPreferences.getInstance();
    final r = sp!.getString('endorse3');
    if (r != null) {
      final d = jsonDecode(r) as Map<String,dynamic>;
      head = Map<String,dynamic>.from(d['head'] ?? {});
      labNames = List<String>.from(d['labNames'] ?? defaultLabs);
      pts = ((d['pts'] ?? []) as List).map((e) => Map<String,dynamic>.from(e)).toList();
    }
    notifyListeners();
  }
  void save() => sp?.setString('endorse3', jsonEncode({'head':head,'labNames':labNames,'pts':pts}));
  void changed() { save(); notifyListeners(); }
}

final store = Store();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  runApp(const App());
}
class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Nursing Endorsement',
        theme: medicusTheme(),
        home: AuthGate(
          child: StreamBuilder<User?>(
            stream: FirebaseAuth.instance.authStateChanges(),
            builder: (context, snap) {
              final user = snap.data;
              if (user == null) {
                appState.stop();
              }
              final admin = isAdminUser(user);
              return MedicusShell(
                key: ValueKey('${admin}_${user?.uid ?? ''}'),
                appName: 'Nursing Endorsement',
                onOpenFollowUpPatient: (patientId) {
                  for (final p in patientStore.items) {
                    if (p.id == patientId) {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              PatientDetailPage(p: p, initialTab: 13),
                        ),
                      );
                      break;
                    }
                  }
                },
                items: [
                  NavItem(Icons.groups_outlined, 'Patients', PatientListPage()),
                  if (admin)
                    NavItem(Icons.how_to_reg_outlined, 'Approvals',
                        const ApprovalsPage()),
                  NavItem(Icons.account_circle_outlined, 'Account',
                      const AccountPage()),
                ],
              );
            },
          ),
        ),
      );
}

Widget tf(Map<String,dynamic> p, String k, String label) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: TextFormField(
        initialValue: p[k]?.toString() ?? '',
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), isDense: true),
        onChanged: (v) { p[k] = v; store.save(); },
      ),
    );

List listOf(Map<String,dynamic> p, String k) => (p[k] ??= <dynamic>[]) as List;

String summary(Map<String,dynamic> p) {
  final b = StringBuffer();
  b.writeln('${p['name'] ?? '-'} [${acLabel[p['ac'] ?? 's']}] | DX ${p['dx'] ?? '-'} | WT ${p['wt'] ?? '-'} | Age ${p['age'] ?? '-'} | GA ${p['ga'] ?? '-'}');
  for (final s in const [['meds','Meds'],['conn','Conn'],['feeding','Feeding'],['followup','Follow up'],['plan','Plan'],['events','Events']]) {
    final items = ((p[s[0]] ?? []) as List).where((e) => e['x'] != true).map((e) => e['t']).toList();
    if (items.isNotEmpty) b.writeln('${s[1]}: ${items.join(' / ')}');
  }
  final labs = (p['labs'] ?? []) as List;
  if (labs.isNotEmpty) {
    final r = labs.first as Map;
    final v = (r['v'] as Map).entries.where((e) => e.value.toString().isNotEmpty).map((e) => '${e.key} ${e.value}').join(', ');
    if (v.isNotEmpty) b.writeln('Labs ${shortD(r['date'])}: $v');
  }
  return b.toString();
}

void copyText(BuildContext c, String t) {
  Clipboard.setData(ClipboardData(text: t));
  ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content: Text('Copied')));
}

Future<void> openBaby(BuildContext c, Map<String,dynamic> p) async {
  await Navigator.push(c, MaterialPageRoute(builder: (_) => BabyScreen(p: p)));
  store.changed();
}

class Home extends StatelessWidget {
  const Home({super.key});

  Widget babyCard(BuildContext context, Map<String,dynamic> p) {
    final ac = (p['ac'] ?? 's') as String;
    final name = (p['name'] ?? '').toString();
    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: acColor[ac]!, width: 2)),
      child: InkWell(
        onTap: () => openBaby(context, p),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            CircleAvatar(
                radius: 26,
                backgroundColor: acColor[ac]!.withOpacity(.2),
                child: Icon(Icons.child_care, size: 30, color: acColor[ac])),
            const SizedBox(height: 8),
            Text(name.isEmpty ? 'New baby' : name,
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.bold)),
            Text('${p['dx'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis),
            Text('Age ${p['age'] ?? '-'} · GA ${p['ga'] ?? '-'}', style: const TextStyle(fontSize: 12)),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final list = [...store.pts]..sort((a, b) => acRank[a['ac'] ?? 's']!.compareTo(acRank[b['ac'] ?? 's']!));
          return Scaffold(
            appBar: AppBar(
              title: Text('NICU · ${store.pts.length} babies'),
              actions: [
                IconButton(
                  tooltip: 'Copy all',
                  icon: const Icon(Icons.copy_all),
                  onPressed: () {
                    final h = headFields.entries.map((e) => '${e.value}: ${store.head[e.key] ?? '-'}').join(' | ');
                    copyText(context, '$h\n\n${list.map(summary).join('\n')}');
                  },
                ),
              ],
            ),
            floatingActionButton: FloatingActionButton.extended(
              onPressed: () {
                final p = <String,dynamic>{'id': '${DateTime.now().microsecondsSinceEpoch}'};
                store.pts.add(p);
                store.changed();
                openBaby(context, p);
              },
              icon: const Icon(Icons.add),
              label: const Text('Add baby'),
            ),
            body: Column(children: [
              Card(
                margin: const EdgeInsets.all(8),
                child: ExpansionTile(
                  title: const Text('Shift info'),
                  childrenPadding: const EdgeInsets.all(12),
                  children: [
                    Wrap(spacing: 12, children: [
                      for (final e in headFields.entries) SizedBox(width: 180, child: tf(store.head, e.key, e.value)),
                    ])
                  ],
                ),
              ),
              Expanded(
                child: list.isEmpty
                    ? const Center(child: Text('No babies yet. Tap Add baby.'))
                    : GridView.builder(
                        padding: const EdgeInsets.fromLTRB(8, 0, 8, 96),
                        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 200, mainAxisExtent: 150, crossAxisSpacing: 8, mainAxisSpacing: 8),
                        itemCount: list.length,
                        itemBuilder: (c, i) => babyCard(c, list[i]),
                      ),
              ),
            ]),
          );
        },
      );
}

class BabyScreen extends StatefulWidget {
  final Map<String,dynamic> p;
  const BabyScreen({super.key, required this.p});
  @override
  State<BabyScreen> createState() => _BabyScreenState();
}

class _BabyScreenState extends State<BabyScreen> {
  Map<String,dynamic> get p => widget.p;

  static const sections = <(String, String, IconData, String)>[
    ('data', 'Patient Data', Icons.badge_outlined, 'data'),
    ('meds', 'Medications', Icons.medication_outlined, 'list'),
    ('conn', 'Connection & Ventilation', Icons.air, 'list'),
    ('labs', 'Labs', Icons.science_outlined, 'labs'),
    ('feeding', 'Feeding', Icons.local_drink_outlined, 'list'),
    ('followup', 'Follow up', Icons.event_note_outlined, 'check'),
    ('plan', 'Plan', Icons.checklist, 'check'),
    ('events', 'Events', Icons.notes, 'list'),
  ];

  String preview(String k) {
    if (k == 'data') return '${p['dx'] ?? ''} · ${acLabel[p['ac'] ?? 's']}';
    final l = (p[k] ?? []) as List;
    if (l.isEmpty) return 'Empty';
    if (k == 'labs') return 'Last: ${longD(l.first['date'])} · ${l.length} days';
    return '${l.length} · ${l.first['t']}';
  }

  Future<void> open(String k, String title, String kind) async {
    final Widget page = kind == 'data'
        ? DataPage(p: p)
        : kind == 'labs'
            ? LabsPage(p: p)
            : ListPage(p: p, k: k, title: title, check: kind == 'check');
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    store.save();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final name = (p['name'] ?? '').toString();
    return Scaffold(
      appBar: AppBar(
        title: Text(name.isEmpty ? 'Baby' : name),
        actions: [
          IconButton(tooltip: 'Copy summary', icon: const Icon(Icons.copy), onPressed: () => copyText(context, summary(p))),
          IconButton(
            tooltip: 'Delete baby',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (c) => AlertDialog(
                  title: const Text('Delete this baby?'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                    TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
                  ],
                ),
              );
              if (ok == true) {
                store.pts.remove(p);
                store.changed();
                if (context.mounted) Navigator.pop(context);
              }
            },
          ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(10), children: [
        for (final s in sections)
          Card(
            child: ListTile(
              leading: Icon(s.$3),
              title: Text(s.$2, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(preview(s.$1), maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => open(s.$1, s.$2, s.$4),
            ),
          ),
      ]),
    );
  }
}

class DataPage extends StatefulWidget {
  final Map<String,dynamic> p;
  const DataPage({super.key, required this.p});
  @override
  State<DataPage> createState() => _DataPageState();
}

class _DataPageState extends State<DataPage> {
  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    return Scaffold(
      appBar: AppBar(title: const Text('Patient Data')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        SegmentedButton<String>(
          segments: [for (final e in acLabel.entries) ButtonSegment(value: e.key, label: Text(e.value))],
          selected: {(p['ac'] ?? 's') as String},
          onSelectionChanged: (s) { p['ac'] = s.first; store.save(); setState(() {}); },
        ),
        const SizedBox(height: 8),
        for (final e in patientFields.entries) tf(p, e.key, e.value),
      ]),
    );
  }
}

class ListPage extends StatefulWidget {
  final Map<String,dynamic> p;
  final String k, title;
  final bool check;
  const ListPage({super.key, required this.p, required this.k, required this.title, required this.check});
  @override
  State<ListPage> createState() => _ListPageState();
}

class _ListPageState extends State<ListPage> {
  final c = TextEditingController();
  List get items => listOf(widget.p, widget.k);

  @override
  void dispose() { c.dispose(); super.dispose(); }

  void add() {
    final t = c.text.trim();
    if (t.isEmpty) return;
    items.insert(0, {'t': t, 'd': fmt(DateTime.now()), 'x': false});
    c.clear();
    store.save();
    setState(() {});
  }

  Future<void> edit(Map it) async {
    final e = TextEditingController(text: it['t']);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        content: TextField(controller: e, autofocus: true, maxLines: null),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok == true) { it['t'] = e.text.trim(); store.save(); setState(() {}); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(10),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: c,
                  onSubmitted: (_) => add(),
                  decoration: const InputDecoration(hintText: 'Add...', border: OutlineInputBorder(), isDense: true),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(onPressed: add, icon: const Icon(Icons.add)),
            ]),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: items.length,
              itemBuilder: (_, i) {
                final it = items[i] as Map;
                final done = it['x'] == true;
                return ListTile(
                  leading: widget.check
                      ? Checkbox(value: done, onChanged: (v) { it['x'] = v; store.save(); setState(() {}); })
                      : null,
                  title: Text(it['t'], style: TextStyle(decoration: done ? TextDecoration.lineThrough : null)),
                  subtitle: Text(longD(it['d'])),
                  onTap: () => edit(it),
                  trailing: IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () { items.removeAt(i); store.save(); setState(() {}); },
                  ),
                );
              },
            ),
          ),
        ]),
      );
}

class LabsPage extends StatelessWidget {
  final Map<String,dynamic> p;
  const LabsPage({super.key, required this.p});
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('Labs')), body: LabsTab(p: p));
}

class LabsTab extends StatefulWidget {
  final Map<String,dynamic> p;
  const LabsTab({super.key, required this.p});
  @override
  State<LabsTab> createState() => _LabsTabState();
}

class _LabsTabState extends State<LabsTab> {
  List get recs => listOf(widget.p, 'labs');

  Future<void> _add() async {
    final d = await showDatePicker(context: context, initialDate: DateTime.now(), firstDate: DateTime(2020), lastDate: DateTime(2100));
    if (d == null || !mounted) return;
    final ds = fmt(d);
    if (recs.any((r) => r['date'] == ds)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Labs for this date already exist')));
      return;
    }
    recs.add(<String,dynamic>{'date': ds, 'v': <String,dynamic>{}});
    recs.sort((a, b) => (b['date'] as String).compareTo(a['date'] as String));
    store.save();
    setState(() {});
  }

  String _prev(int i, String lab) {
    for (var j = i + 1; j < recs.length; j++) {
      final v = (recs[j]['v'] as Map)[lab];
      if (v != null && v.toString().isNotEmpty) return v.toString();
    }
    return '';
  }

  Future<void> _manage() async {
    final c = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Lab types'),
          content: SizedBox(
            width: 320,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Expanded(child: TextField(controller: c, decoration: const InputDecoration(labelText: 'New lab name'))),
                IconButton(
                  icon: const Icon(Icons.add),
                  onPressed: () {
                    final n = c.text.trim();
                    if (n.isNotEmpty && !store.labNames.contains(n)) {
                      store.labNames.add(n);
                      store.save();
                      setS(() {});
                      c.clear();
                    }
                  },
                ),
              ]),
              Flexible(
                child: ListView(shrinkWrap: true, children: [
                  for (final n in List.of(store.labNames))
                    ListTile(
                      dense: true,
                      title: Text(n),
                      trailing: IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () { store.labNames.remove(n); store.save(); setS(() {}); },
                      ),
                    ),
                ]),
              ),
            ]),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done'))],
        ),
      ),
    );
    setState(() {});
  }

  Widget _trend() {
    final r = recs.take(5).toList();
    final rows = <DataRow>[];
    for (final lab in store.labNames) {
      final vals = r.map((x) => ((x['v'] as Map)[lab] ?? '').toString()).toList();
      if (vals.every((v) => v.isEmpty)) continue;
      rows.add(DataRow(cells: [
        DataCell(Text(lab, style: const TextStyle(fontWeight: FontWeight.bold))),
        ...vals.map((v) => DataCell(Text(v.isEmpty ? '-' : v))),
      ]));
    }
    if (rows.isEmpty) return const SizedBox.shrink();
    return Card(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columnSpacing: 20,
          columns: [const DataColumn(label: Text('Lab')), ...r.map((x) => DataColumn(label: Text(shortD(x['date']))))],
          rows: rows,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(onPressed: _add, icon: const Icon(Icons.add), label: const Text('Add labs')),
            OutlinedButton.icon(onPressed: _manage, icon: const Icon(Icons.tune), label: const Text('Lab types')),
          ]),
          const SizedBox(height: 8),
          _trend(),
          for (var i = 0; i < recs.length; i++)
            Card(
              child: ExpansionTile(
                key: PageStorageKey('lab-${recs[i]['date']}'),
                initiallyExpanded: i == 0,
                title: Text(longD(recs[i]['date'])),
                childrenPadding: const EdgeInsets.all(12),
                children: [
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final lab in store.labNames)
                      SizedBox(
                        width: 105,
                        child: TextFormField(
                          key: ValueKey('${recs[i]['date']}-$lab'),
                          initialValue: ((recs[i]['v'] as Map)[lab] ?? '').toString(),
                          decoration: InputDecoration(labelText: lab, hintText: _prev(i, lab), border: const OutlineInputBorder(), isDense: true),
                          onChanged: (v) { (recs[i]['v'] as Map)[lab] = v; store.save(); },
                        ),
                      ),
                  ]),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton.icon(
                      onPressed: () { recs.removeAt(i); store.save(); setState(() {}); },
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Delete this day'),
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
}