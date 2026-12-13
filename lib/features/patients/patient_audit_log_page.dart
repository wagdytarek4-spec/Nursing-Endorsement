import 'package:material_ui/material_ui.dart';
import '../../core/theme/medicus_theme.dart';
import '../../models/audit_entry.dart';
import '../../models/user_role.dart';
import '../../state/patient_store.dart';
import '../auth/auth_gate.dart';
import 'widgets/patient_common.dart';

class PatientAuditLogPage extends StatefulWidget {
  final String patientId;
  final String patientName;

  const PatientAuditLogPage({
    super.key,
    required this.patientId,
    required this.patientName,
  });

  @override
  State<PatientAuditLogPage> createState() => _PatientAuditLogPageState();
}

class _PatientAuditLogPageState extends State<PatientAuditLogPage> {
  String _selectedSection = 'All';
  String _query = '';

  Color _actionColor(AuditAction action) => switch (action) {
        AuditAction.create => const Color(0xFF1FA37A),
        AuditAction.update => MC.blue,
        AuditAction.archive => const Color(0xFFE8A317),
        AuditAction.restore => const Color(0xFF00897B),
        AuditAction.delete => const Color(0xFFD64545),
      };

  IconData _actionIcon(AuditAction action) => switch (action) {
        AuditAction.create => Icons.add_circle_outline,
        AuditAction.update => Icons.edit_outlined,
        AuditAction.archive => Icons.archive_outlined,
        AuditAction.restore => Icons.unarchive_outlined,
        AuditAction.delete => Icons.delete_outline,
      };

  String _formatTimestamp(int epochMs) {
    if (epochMs <= 0) return '-';
    final dt = DateTime.fromMillisecondsSinceEpoch(epochMs);
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$d/$m/${dt.year} $h:$min';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Audit Trail · ${widget.patientName}'),
      ),
      body: StreamBuilder<List<AuditEntry>>(
        stream: patientStore.watchAuditLog(widget.patientId),
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Could not load audit trail: ${snap.error}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.red),
                ),
              ),
            );
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final allEntries = snap.data!;
          final sections = <String>{
            'All',
            for (final e in allEntries) e.section,
          }.toList();

          if (!sections.contains(_selectedSection)) {
            _selectedSection = 'All';
          }

          final filtered = allEntries.where((e) {
            if (_selectedSection != 'All' && e.section != _selectedSection) {
              return false;
            }
            if (_query.isNotEmpty) {
              final hay =
                  '${e.by} ${e.section} ${e.fieldLabel} ${e.summary}'.toLowerCase();
              if (!hay.contains(_query)) return false;
            }
            return true;
          }).toList();

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextField(
                onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
                decoration: const InputDecoration(
                  hintText: 'Filter by nurse name, section, or change...',
                  prefixIcon: Icon(Icons.search, size: 20),
                ),
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (final s in sections)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(s),
                        selected: _selectedSection == s,
                        onSelected: (_) => setState(() => _selectedSection = s),
                      ),
                    ),
                ]),
              ),
              const SizedBox(height: 12),
              if (filtered.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 60),
                  child: Center(
                    child: Text(
                      allEntries.isEmpty
                          ? 'No audit history recorded yet. New edits will appear here automatically.'
                          : 'No audit entries match your current filter.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: MC.muted),
                    ),
                  ),
                ),
              for (final entry in filtered)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        radius: 18,
                        backgroundColor:
                            _actionColor(entry.action).withValues(alpha: 0.12),
                        child: Icon(
                          _actionIcon(entry.action),
                          size: 18,
                          color: _actionColor(entry.action),
                        ),
                      ),
                      title: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            entry.summary,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13.5,
                            ),
                          ),
                        ],
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            StatusChip(entry.section, MC.blue),
                            if (entry.byRole.isNotEmpty)
                              RoleBadge(UserRole.fromString(entry.byRole)),
                            Text(
                              'by ${entry.by} · ${timeAgo(entry.at.toString())} (${_formatTimestamp(entry.at)})',
                              style: const TextStyle(
                                color: MC.muted,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
