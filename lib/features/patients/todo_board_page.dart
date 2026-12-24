import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import '../../../core/theme/medicus_theme.dart';
import '../../../models/patient.dart';
import '../../../state/app_state.dart';
import '../../../state/patient_store.dart';
import 'patient_detail_page.dart';
import 'widgets/inline_record_sections.dart';
import 'widgets/patient_common.dart';

/// Aggregated To Do board across all active patients in the current department.
class ToDoBoardPage extends StatefulWidget {
  final String deptId;
  final String deptName;

  const ToDoBoardPage({
    super.key,
    required this.deptId,
    required this.deptName,
  });

  @override
  State<ToDoBoardPage> createState() => _ToDoBoardPageState();
}

class _ToDoBoardPageState extends State<ToDoBoardPage> {
  bool _showDone = false;
  late final Listenable _combined = Listenable.merge([patientStore, appState]);

  void _toggleDone(Patient p, String todoId, bool nextDone) {
    if (!appState.canEditPatients) return;
    final items = p.records('todos');
    for (final item in items) {
      if ((item['id'] ?? '').toString() == todoId) {
        item['done'] = nextDone;
        break;
      }
    }
    patientStore.updateField(p, 'todos', jsonEncode(items), immediate: true);
  }

  void _deleteTodo(Patient p, String todoId) {
    if (!appState.canEditPatients) return;
    final items = p
        .records('todos')
        .where((item) => (item['id'] ?? '').toString() != todoId)
        .toList();
    patientStore.updateField(p, 'todos', jsonEncode(items), immediate: true);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _combined,
      builder: (context, _) {
        final activePatients = patientStore
            .forDepartment(widget.deptId)
            .where((p) => !p.isArchived)
            .toList();

        final groups = <(Patient, List<Map<String, dynamic>>)>[];
        var totalPending = 0;
        var totalDone = 0;

        for (final p in activePatients) {
          final allTodos = p.records('todos');
          totalPending += allTodos.where((t) => t['done'] != true).length;
          totalDone += allTodos.where((t) => t['done'] == true).length;
          final filtered = allTodos
              .where((t) => _showDone || t['done'] != true)
              .toList();
          if (filtered.isNotEmpty) {
            const pRank = {'Critical': 0, 'Urgent': 1, 'Normal': 2};
            filtered.sort((a, b) {
              final da = a['done'] == true ? 1 : 0;
              final db = b['done'] == true ? 1 : 0;
              if (da != db) return da.compareTo(db);
              final pa = pRank[(a['priority'] ?? 'Normal').toString()] ?? 2;
              final pb = pRank[(b['priority'] ?? 'Normal').toString()] ?? 2;
              return pa.compareTo(pb);
            });
            groups.add((p, filtered));
          }
        }

        final heading = MC.headingOf(context);
        final muted = MC.mutedOf(context);

        return Scaffold(
          appBar: AppBar(
            title: Row(children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF8B5CF6), Color(0xFF6D28D9)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(Icons.checklist_rounded,
                    color: Colors.white, size: 18),
              ),
              const SizedBox(width: 10),
              Text('To Do · ${widget.deptName}'),
            ]),
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '$totalPending pending · ${groups.length} ${groups.length == 1 ? 'case' : 'cases'}',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: heading,
                            ),
                          ),
                          Text(
                            '$totalDone completed',
                            style: TextStyle(fontSize: 12, color: muted),
                          ),
                        ],
                      ),
                      ChoiceChip(
                        label: Text(
                            _showDone ? 'Showing Completed' : 'Pending Only'),
                        selected: _showDone,
                        onSelected: (v) => setState(() => _showDone = v),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (groups.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 60),
                  child: Center(
                    child: Text(
                      _showDone
                          ? 'No To Do tasks in ${widget.deptName} yet.'
                          : 'All caught up! No pending To Do tasks in ${widget.deptName}.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: muted),
                    ),
                  ),
                ),
              for (final (p, todos) in groups)
                Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      InkWell(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PatientDetailPage(
                              patientId: p.id,
                              initialPatient: p,
                              initialTab: 17,
                            ),
                          ),
                        ),
                        child: Container(
                          color: MC.softAccentOf(context),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          child: Row(children: [
                            if (p.g('bed').trim().isNotEmpty) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: MC.violet,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  'Bed ${p.g('bed').trim()}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                            Expanded(
                              child: Text(
                                p.g('name'),
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: heading,
                                ),
                              ),
                            ),
                            StatusChip(p.status, statusColor(p.status)),
                            const SizedBox(width: 4),
                            Icon(Icons.chevron_right,
                                size: 18, color: MC.accentOf(context)),
                          ]),
                        ),
                      ),
                      for (final t in todos)
                        Builder(builder: (_) {
                          final id = (t['id'] ?? '').toString();
                          final done = t['done'] == true;
                          final prio = (t['priority'] ?? 'Normal').toString();
                          final pColor = todoPriorityColor(prio);
                          final due = (t['due'] ?? '').toString().trim();
                          final dueMs = AppState.parseDueMs(due);
                          final isOverdue = !done &&
                              dueMs != null &&
                              DateTime.now().millisecondsSinceEpoch >=
                                  dueMs + 3600000;
                          final by = (t['by'] ?? '').toString().trim();
                          return ListTile(
                            dense: true,
                            leading: Checkbox(
                              value: done,
                              activeColor: const Color(0xFF16A34A),
                              onChanged: !appState.canEditPatients
                                  ? null
                                  : (checked) => _toggleDone(
                                      p, id, checked == true),
                            ),
                            title: Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  (t['task'] ?? '').toString(),
                                  style: TextStyle(
                                    decoration: done
                                        ? TextDecoration.lineThrough
                                        : null,
                                    color: done ? muted : null,
                                    fontWeight: done
                                        ? FontWeight.w400
                                        : FontWeight.w600,
                                  ),
                                ),
                                if (!done && prio != 'Normal')
                                  StatusChip(prio, pColor),
                                if (isOverdue)
                                  const StatusChip(
                                    'Overdue >1h',
                                    Color(0xFFDC2626),
                                    icon: Icons.warning_amber_rounded,
                                  ),
                              ],
                            ),
                            subtitle: [
                              if (due.isNotEmpty) 'When: $due',
                              if (by.isNotEmpty) 'Recorded by: $by',
                            ].isEmpty
                                ? null
                                : Text([
                                    if (due.isNotEmpty) 'When: $due',
                                    if (by.isNotEmpty) 'Recorded by: $by',
                                  ].join(' · ')),
                            trailing: !appState.canEditPatients
                                ? null
                                : IconButton(
                                    tooltip: 'Delete',
                                    icon: const Icon(Icons.delete_outline,
                                        size: 18, color: Colors.red),
                                    onPressed: () => _deleteTodo(p, id),
                                  ),
                          );
                        }),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
