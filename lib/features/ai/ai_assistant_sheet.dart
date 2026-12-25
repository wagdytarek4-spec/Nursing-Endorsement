import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/ai/gemini_scanner.dart';
import '../../core/clinical/clinical_alerts.dart';
import '../../core/theme/medicus_theme.dart';
import '../../models/patient.dart';
import '../../state/app_state.dart';
import '../../state/patient_store.dart';

/// Opens the app-wide AI nursing assistant bottom sheet powered by Gemini.
/// When [focusPatient] is provided, the assistant automatically includes that
/// patient's summary; otherwise it includes a concise department shift snapshot.
Future<void> showAiAssistantSheet(
  BuildContext context, {
  Patient? focusPatient,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => AiAssistantSheet(focusPatient: focusPatient),
  );
}

/// Sleek gradient floating button that opens [AiAssistantSheet] from any screen.
class AiAssistantFab extends StatelessWidget {
  final Patient? focusPatient;
  const AiAssistantFab({super.key, this.focusPatient});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          colors: [Color(0xFF6D28D9), Color(0xFF0EA5E9)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6D28D9).withValues(alpha: 0.35),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(28),
          onTap: () => showAiAssistantSheet(context, focusPatient: focusPatient),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 15, vertical: 11),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 19),
                SizedBox(width: 6),
                Text(
                  'AI',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                    letterSpacing: 0.4,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ChatMsg {
  final bool isUser;
  final String text;
  const _ChatMsg({required this.isUser, required this.text});
}

class AiAssistantSheet extends StatefulWidget {
  final Patient? focusPatient;
  const AiAssistantSheet({super.key, this.focusPatient});

  @override
  State<AiAssistantSheet> createState() => _AiAssistantSheetState();
}

class _AiAssistantSheetState extends State<AiAssistantSheet> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<_ChatMsg> _messages = [];
  bool _arabic = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  String _buildContext() {
    final buf = StringBuffer();
    final p = widget.focusPatient;
    if (p != null) {
      buf.writeln('Focused Patient: ${p.g('name')} (${p.status})');
      if (p.g('ga').isNotEmpty) buf.writeln('GA: ${p.g('ga')}');
      if (p.g('age').isNotEmpty) buf.writeln('Age: ${p.g('age')}');
      if (p.g('weight').isNotEmpty) buf.writeln('Weight: ${p.g('weight')}');
      if (p.g('dx').isNotEmpty) buf.writeln('Diagnosis: ${p.g('dx')}');
      if (p.g('vent_type').isNotEmpty) {
        buf.writeln(
          'Vent: ${p.g('vent_type')} ${p.g('vent_mode')} PIP ${p.g('vent_pip')} PEEP ${p.g('vent_peep')} FiO2 ${p.g('vent_fio2')} Flow ${p.g('vent_flow')}',
        );
      }
      if (p.g('gas').isNotEmpty) buf.writeln('Gas: ${p.g('gas')}');
      final conns = p.records('connections');
      if (conns.isNotEmpty) {
        buf.writeln(
          'Lines: ${conns.map((c) => '${c['type']} @ ${c['location'] ?? ''}').join(', ')}',
        );
      }
      final meds = p.records('med_records');
      if (meds.isNotEmpty) {
        buf.writeln('Meds: ${meds.map((m) => m['name']).join(', ')}');
      }
      final labs = p.lines('labs');
      if (labs.isNotEmpty) {
        buf.writeln('Recent labs: ${labs.take(12).join('; ')}');
      }
      final alerts = patientClinicalAlerts(p);
      if (alerts.isNotEmpty) {
        buf.writeln('Alerts: ${alerts.map((a) => a.displayText).join(', ')}');
      }
      final todos = p.records('todos').where((t) => t['done'] != true).toList();
      if (todos.isNotEmpty) {
        buf.writeln('Pending To-Dos: ${todos.map((t) => t['task']).join('; ')}');
      }
      return buf.toString();
    }

    final deptId = appState.selectedDeptId;
    final deptName = appState.selectedDeptName;
    final active = patientStore
        .forDepartment(deptId)
        .where((x) => !x.isArchived)
        .toList();
    buf.writeln('Department: $deptName (${active.length} active cases)');
    for (final pt in active.take(15)) {
      final alerts = patientClinicalAlerts(pt);
      final todos = pt.records('todos').where((t) => t['done'] != true).length;
      buf.writeln(
        '- Bed ${pt.g('bed').isEmpty ? '-' : pt.g('bed')} | ${pt.g('name')} | ${pt.status} | Dx: ${pt.g('dx')} | Vent: ${pt.g('vent_type')} | Photo: ${pt.g('photo_devices')} | Alerts: ${alerts.length} | Pending To-Dos: $todos',
      );
    }
    return buf.toString();
  }

  Future<void> _send(String rawQuestion) async {
    final q = rawQuestion.trim();
    if (q.isEmpty || _loading) return;
    _input.clear();
    setState(() {
      _messages.add(_ChatMsg(isUser: true, text: q));
      _loading = true;
      _error = null;
    });
    _scrollToBottom();
    try {
      final reply = await askNicuAssistant(
        apiKey: appState.geminiApiKey,
        question: q,
        contextSummary: _buildContext(),
        arabic: _arabic,
      );
      if (mounted) {
        setState(() {
          _messages.add(_ChatMsg(isUser: false, text: reply));
          _loading = false;
        });
        _scrollToBottom();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Bad state: ', '');
          _loading = false;
        });
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent + 120,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.focusPatient;
    final hasKey = appState.hasGeminiApiKey;
    final viewInsets = MediaQuery.of(context).viewInsets.bottom;
    final quickPrompts = p != null
        ? [
            _arabic ? 'ملخص سريع للحالة وأهم أولوية' : 'Quick case summary & priority',
            _arabic ? 'فسّر آخر غاز دم وتحاليل' : 'Interpret latest gas & labs',
            _arabic ? 'أهم نقاط تسليم الشيفت (ISBAR)' : 'Draft ISBAR handover note',
            _arabic ? 'إيه أهم علامات الخطر هنا؟' : 'Key red flags to watch',
          ]
        : [
            _arabic ? 'رتّب الحالات حسب الأولوية في الشيفت' : 'Prioritize shift cases',
            _arabic ? 'ملخص المهام المعلّقة في القسم' : 'Summarize pending To-Dos',
            _arabic ? 'علامات تدهور التنفس في الحضانة' : 'Signs of neonatal distress',
            _arabic ? 'إرشادات سريعة لمراجعة المضادات' : 'Antibiotic review checklist',
          ];

    return Container(
      margin: EdgeInsets.only(top: 56, bottom: viewInsets),
      decoration: BoxDecoration(
        color: MC.surfaceOf(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          // Drag handle + header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 10, 8),
            child: Column(
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: MC.borderOf(context),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 10),
                Row(children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF6D28D9), Color(0xFF0EA5E9)],
                      ),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(Icons.auto_awesome_rounded,
                        color: Colors.white, size: 19),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'AI Nursing Assistant',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: MC.headingOf(context),
                          ),
                        ),
                        Text(
                          p != null
                              ? 'Focused: ${p.g('name')}'
                              : '${appState.selectedDeptName} · $kGeminiModel',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: MC.mutedOf(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  ChoiceChip(
                    label: const Text('ع', style: TextStyle(fontSize: 11)),
                    visualDensity: VisualDensity.compact,
                    selected: _arabic,
                    onSelected: (_) => setState(() => _arabic = true),
                  ),
                  const SizedBox(width: 4),
                  ChoiceChip(
                    label: const Text('EN', style: TextStyle(fontSize: 11)),
                    visualDensity: VisualDensity.compact,
                    selected: !_arabic,
                    onSelected: (_) => setState(() => _arabic = false),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ]),
              ],
            ),
          ),
          const Divider(height: 1),

          if (!hasKey)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.4),
                ),
              ),
              child: const Text(
                'Add your Gemini API key in Account → AI Photo Scanning (Gemini) to activate the AI Assistant.',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),

          // Quick prompt chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            child: Row(children: [
              for (final qp in quickPrompts)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ActionChip(
                    label: Text(qp, style: const TextStyle(fontSize: 11.5)),
                    onPressed: _loading ? null : () => _send(qp),
                  ),
                ),
            ]),
          ),

          // Messages
          Expanded(
            child: _messages.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _arabic
                            ? 'اسأل أي سؤال عن الشيفت، الحالات، التحاليل، العلاجات أو التمريض — وسأساعدك فوراً.'
                            : 'Ask anything about your shift, patients, labs, meds, or nursing care.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: MC.mutedOf(context)),
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.all(12),
                    itemCount: _messages.length,
                    itemBuilder: (_, idx) {
                      final m = _messages[idx];
                      final align = m.isUser
                          ? Alignment.centerRight
                          : Alignment.centerLeft;
                      final bg = m.isUser
                          ? MC.accentOf(context)
                          : MC.softAccentOf(context);
                      final fg = m.isUser ? Colors.white : MC.textOf(context);
                      return Align(
                        alignment: align,
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 520),
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: bg,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Directionality(
                                textDirection: _arabic && !m.isUser
                                    ? TextDirection.rtl
                                    : TextDirection.ltr,
                                child: Text(
                                  m.text,
                                  style: TextStyle(
                                    color: fg,
                                    fontSize: 13,
                                    height: 1.5,
                                  ),
                                ),
                              ),
                              if (!m.isUser)
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: IconButton(
                                    visualDensity: VisualDensity.compact,
                                    constraints: const BoxConstraints(
                                        minWidth: 28, minHeight: 28),
                                    padding: EdgeInsets.zero,
                                    tooltip: 'Copy answer',
                                    icon: Icon(Icons.copy_rounded,
                                        size: 15, color: MC.mutedOf(context)),
                                    onPressed: () async {
                                      await Clipboard.setData(
                                          ClipboardData(text: m.text));
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          const SnackBar(
                                              content: Text('Copied!')),
                                        );
                                      }
                                    },
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),

          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: LinearProgressIndicator(minHeight: 2.5),
            ),

          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Text(
                _error!,
                style: const TextStyle(color: Colors.red, fontSize: 12),
              ),
            ),

          // Input bar
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
              child: Row(children: [
                Expanded(
                  child: TextField(
                    controller: _input,
                    textInputAction: TextInputAction.send,
                    onSubmitted: _send,
                    decoration: InputDecoration(
                      hintText: _arabic
                          ? 'اكتب سؤالك هنا...'
                          : 'Ask a nursing question...',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 10),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _loading ? null : () => _send(_input.text),
                  icon: const Icon(Icons.send_rounded, size: 19),
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}
