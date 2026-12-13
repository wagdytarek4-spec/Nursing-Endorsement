import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/theme/medicus_theme.dart';
import '../../../models/patient.dart';
import '../../../models/shift_handover.dart';
import '../../../state/app_state.dart';
import '../../../state/patient_store.dart';
import 'patient_common.dart';

class IsbarHandoverTab extends StatefulWidget {
  final Patient patient;
  final bool readOnly;

  const IsbarHandoverTab({
    super.key,
    required this.patient,
    this.readOnly = false,
  });

  @override
  State<IsbarHandoverTab> createState() => _IsbarHandoverTabState();
}

class _IsbarHandoverTabState extends State<IsbarHandoverTab> {
  String _shift = shiftOptions.first;
  bool _saving = false;

  late final TextEditingController _idCtrl;
  late final TextEditingController _sitCtrl;
  late final TextEditingController _bgCtrl;
  late final TextEditingController _assessCtrl;
  late final TextEditingController _recCtrl;

  @override
  void initState() {
    super.initState();
    final draft = IsbarDraft.fromPatient(
      widget.patient,
      departmentName: appState.departmentName(widget.patient.deptId),
    );
    _idCtrl = TextEditingController(text: draft.identification);
    _sitCtrl = TextEditingController(text: draft.situation);
    _bgCtrl = TextEditingController(text: draft.background);
    _assessCtrl = TextEditingController(text: draft.assessment);
    _recCtrl = TextEditingController(text: draft.recommendation);
  }

  @override
  void dispose() {
    _idCtrl.dispose();
    _sitCtrl.dispose();
    _bgCtrl.dispose();
    _assessCtrl.dispose();
    _recCtrl.dispose();
    super.dispose();
  }

  void _refreshFromPatient() {
    final draft = IsbarDraft.fromPatient(
      widget.patient,
      departmentName: appState.departmentName(widget.patient.deptId),
    );
    setState(() {
      _idCtrl.text = draft.identification;
      _sitCtrl.text = draft.situation;
      _bgCtrl.text = draft.background;
      _assessCtrl.text = draft.assessment;
      _recCtrl.text = draft.recommendation;
    });
  }

  Future<void> _copySbar() async {
    final draft = IsbarDraft(
      identification: _idCtrl.text.trim(),
      situation: _sitCtrl.text.trim(),
      background: _bgCtrl.text.trim(),
      assessment: _assessCtrl.text.trim(),
      recommendation: _recCtrl.text.trim(),
    );
    final text = draft.toPlainText(
      shift: _shift,
      handedBy: appState.currentUserName,
    );
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ISBAR handover summary copied to clipboard')),
      );
    }
  }

  Future<void> _signOff() async {
    setState(() => _saving = true);
    final err = await patientStore.recordShiftHandover(
      widget.patient,
      shift: _shift,
      identification: _idCtrl.text,
      situation: _sitCtrl.text,
      background: _bgCtrl.text,
      assessment: _assessCtrl.text,
      recommendation: _recCtrl.text,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(err ?? '$_shift handover signed off and archived!'),
      ),
    );
  }

  String _formatDateTime(int epochMs) {
    if (epochMs <= 0) return '-';
    final dt = DateTime.fromMillisecondsSinceEpoch(epochMs);
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$d/$m/${dt.year} $h:$min';
  }

  Widget _isbarField(
    String badge,
    String title,
    TextEditingController ctrl, {
    int lines = 2,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: ctrl,
          readOnly: widget.readOnly,
          minLines: lines,
          maxLines: lines + 4,
          decoration: InputDecoration(
            labelText: '$badge — $title',
            fillColor: widget.readOnly
                ? (MC.isDark(context)
                    ? const Color(0xFF0F172A)
                    : const Color(0xFFF8FAFC))
                : null,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionCard(
          title: 'ISBAR Shift Handover Sign-Off',
          trailing: TextButton.icon(
            onPressed: _refreshFromPatient,
            icon: const Icon(Icons.refresh, size: 16),
            label: const Text('Sync latest data'),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DropdownButtonFormField<String>(
                initialValue: _shift,
                decoration: const InputDecoration(labelText: 'Shift'),
                items: [
                  for (final s in shiftOptions)
                    DropdownMenuItem(value: s, child: Text(s)),
                ],
                onChanged: widget.readOnly
                    ? null
                    : (v) {
                        if (v != null) setState(() => _shift = v);
                      },
              ),
              const SizedBox(height: 12),
              _isbarField('I', 'Identification', _idCtrl, lines: 1),
              _isbarField('S', 'Situation', _sitCtrl, lines: 2),
              _isbarField('B', 'Background', _bgCtrl, lines: 2),
              _isbarField('A', 'Assessment (Vent / Labs / Feeding / Lines)',
                  _assessCtrl,
                  lines: 3),
              _isbarField('R', 'Recommendation & Action Plan', _recCtrl,
                  lines: 2),
              const SizedBox(height: 6),
              Wrap(spacing: 10, runSpacing: 8, children: [
                if (!widget.readOnly)
                  FilledButton.icon(
                    onPressed: _saving ? null : _signOff,
                    icon: const Icon(Icons.fact_check_outlined, size: 18),
                    label: Text(
                      _saving ? 'Signing off...' : 'Sign Off Shift Handover',
                    ),
                  ),
                OutlinedButton.icon(
                  onPressed: _copySbar,
                  icon: const Icon(Icons.copy_outlined, size: 18),
                  label: const Text('Copy SBAR Summary'),
                ),
              ]),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Historical signed handovers
        SectionCard(
          title: 'Shift Handover Archive',
          child: StreamBuilder<List<ShiftHandover>>(
            stream: patientStore.watchHandovers(widget.patient.id),
            builder: (context, snap) {
              if (snap.hasError) {
                return Text(
                  'Could not load handover archive: ${snap.error}',
                  style: const TextStyle(color: Colors.red, fontSize: 12.5),
                );
              }
              if (!snap.hasData) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: CircularProgressIndicator(),
                  ),
                );
              }
              final handovers = snap.data!;
              if (handovers.isEmpty) {
                return const Text(
                  'No signed shift handovers yet. Use "Sign Off Shift Handover" above at shift change.',
                  style: TextStyle(color: MC.muted),
                );
              }
              return Column(
                children: [
                  for (final h in handovers)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  StatusChip(h.shift, MC.blue),
                                  StatusChip(h.acuity, statusColor(h.acuity)),
                                  if (h.isAcknowledged)
                                    StatusChip(
                                      'Co-signed by ${h.toName}',
                                      const Color(0xFF1FA37A),
                                      icon: Icons.verified_outlined,
                                    )
                                  else
                                    const StatusChip(
                                      'Awaiting incoming nurse sign-off',
                                      Color(0xFFE8A317),
                                      icon: Icons.pending_outlined,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'From ${h.fromName} · ${_formatDateTime(h.handedOverAt)} (${timeAgo(h.handedOverAt.toString())})',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: MC.muted,
                                ),
                              ),
                              const Divider(height: 14),
                              _row('I', h.identification),
                              _row('S', h.situation),
                              _row('B', h.background),
                              _row('A', h.assessment),
                              _row('R', h.recommendation),
                              const SizedBox(height: 8),
                              Wrap(spacing: 8, runSpacing: 6, children: [
                                if (!widget.readOnly &&
                                    !h.isAcknowledged &&
                                    h.fromUid != appState.currentUid)
                                  FilledButton.tonalIcon(
                                    onPressed: () async {
                                      final err = await patientStore
                                          .acknowledgeHandover(
                                        widget.patient,
                                        h,
                                      );
                                      if (err != null && context.mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(content: Text(err)),
                                        );
                                      }
                                    },
                                    icon: const Icon(
                                        Icons.how_to_reg_outlined,
                                        size: 16),
                                    label: const Text('Acknowledge Receipt'),
                                  ),
                                TextButton.icon(
                                  onPressed: () async {
                                    final text = IsbarDraft(
                                      identification: h.identification,
                                      situation: h.situation,
                                      background: h.background,
                                      assessment: h.assessment,
                                      recommendation: h.recommendation,
                                    ).toPlainText(
                                      shift: h.shift,
                                      handedBy: h.fromName,
                                    );
                                    await Clipboard.setData(
                                      ClipboardData(text: text),
                                    );
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        const SnackBar(
                                          content: Text('Handover copied'),
                                        ),
                                      );
                                    }
                                  },
                                  icon: const Icon(Icons.copy, size: 15),
                                  label: const Text('Copy'),
                                ),
                              ]),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _row(String letter, String value) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: RichText(
        text: TextSpan(
          style: TextStyle(
            color: MC.textOf(context),
            fontSize: 12.5,
            height: 1.35,
          ),
          children: [
            TextSpan(
              text: '[$letter] ',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: MC.headingOf(context),
              ),
            ),
            TextSpan(text: value),
          ],
        ),
      ),
    );
  }
}
