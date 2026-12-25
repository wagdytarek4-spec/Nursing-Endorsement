import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/ai/gemini_scanner.dart';
import '../../../core/theme/medicus_theme.dart';
import '../../../models/patient.dart';
import '../../../state/app_state.dart';
import 'patient_common.dart';

/// AI-powered educational tab explaining the baby's diagnosis, risk factors,
/// lines/connections, medications, and blood products rationale.
class AiCaseExplainerTab extends StatefulWidget {
  final Patient patient;

  const AiCaseExplainerTab({super.key, required this.patient});

  @override
  State<AiCaseExplainerTab> createState() => _AiCaseExplainerTabState();
}

class _AiCaseExplainerTabState extends State<AiCaseExplainerTab> {
  bool _arabic = true;
  bool _loading = false;
  String? _error;
  CaseExplanation? _result;

  Patient get p => widget.patient;

  String _buildSnapshot() {
    final buf = StringBuffer();
    void line(String label, String val) {
      final clean = val.trim();
      if (clean.isNotEmpty) buf.writeln('$label: $clean');
    }

    line('Name', p.g('name'));
    line('Status', p.status);
    line('Sex', p.g('sex'));
    line('ABO', p.g('abo'));
    line('GA', p.g('ga'));
    line('Age', p.g('age'));
    line('Weight', p.g('weight'));
    line('Birth Weight', p.g('birth_weight'));
    line('Primary Diagnosis', p.g('dx'));
    line('History notes', p.g('history'));
    line('Maternal chronic', p.g('hx_mat_chronic'));
    line('Pregnancy/infection risks', p.g('hx_mat_risks'));
    line('Maternal serology', p.g('hx_mat_serology'));
    line('Antenatal meds', p.g('hx_antenatal_meds'));
    line('Delivery mode', p.g('hx_delivery_mode'));
    line('Amniotic fluid', p.g('hx_amniotic'));
    line('Resuscitation', p.g('hx_resus'));
    line('Neonatal conditions', p.g('hx_neo_conditions'));

    final problems = p.records('problems');
    if (problems.isNotEmpty) {
      line(
        'Problem list',
        problems.map((x) => (x['name'] ?? x['title'] ?? '').toString()).where((e) => e.isNotEmpty).join(', '),
      );
    }

    final ventType = p.g('vent_type');
    if (ventType.isNotEmpty) {
      line(
        'Ventilation',
        [
          ventType,
          if (p.g('vent_mode').isNotEmpty) 'Mode ${p.g('vent_mode')}',
          if (p.g('vent_pip').isNotEmpty) 'PIP ${p.g('vent_pip')}',
          if (p.g('vent_peep').isNotEmpty) 'PEEP ${p.g('vent_peep')}',
          if (p.g('vent_fio2').isNotEmpty) 'FiO2 ${p.g('vent_fio2')}',
          if (p.g('vent_flow').isNotEmpty) 'Flow ${p.g('vent_flow')}',
        ].join(' · '),
      );
    }

    final conns = p.records('connections');
    if (conns.isNotEmpty) {
      buf.writeln('Connections / Lines:');
      for (final c in conns) {
        buf.writeln(
          '- ${c['type'] ?? ''} @ ${c['location'] ?? 'unspecified'} (Size: ${c['size'] ?? '-'}, Depth: ${c['secured'] ?? '-'}, Infusion: ${c['infusion'] ?? '-'})',
        );
      }
    }
    if (p.g('photo_devices').isNotEmpty && p.g('photo_devices') != 'Off') {
      line(
        'Phototherapy',
        '${p.g('photo_devices')} · TSB ${p.g('photo_tsb')} · ${p.g('photo_curve')}',
      );
    }

    final meds = p.records('med_records');
    if (meds.isNotEmpty) {
      buf.writeln('Medications:');
      for (final m in meds) {
        final stopped = (m['stop'] ?? '').toString().trim().isNotEmpty;
        buf.writeln(
          '- ${m['name'] ?? ''} [${m['category'] ?? ''}] ${m['notes'] ?? ''} (${stopped ? 'stopped' : 'active'})',
        );
      }
    }
    for (final legacy in p.lines('meds')) {
      buf.writeln('- $legacy');
    }

    final bps = p.records('blood_products');
    if (bps.isNotEmpty) {
      buf.writeln('Blood Products given:');
      for (final bp in bps) {
        buf.writeln(
          '- ${bp['type'] ?? ''} · ${bp['volume'] ?? '-'} mL · ${bp['date'] ?? ''} · ${bp['notes'] ?? ''}',
        );
      }
    }

    final cultures = p.records('cultures');
    if (cultures.isNotEmpty) {
      buf.writeln('Cultures:');
      for (final c in cultures) {
        buf.writeln(
          '- ${c['type'] ?? ''} (${c['source'] ?? ''}): ${c['result'] ?? 'Pending'}',
        );
      }
    }

    final labs = p.lines('labs');
    if (labs.isNotEmpty) {
      buf.writeln('Recent Labs: ${labs.take(16).join(' ; ')}');
    }
    line('Latest Blood Gas', p.g('gas'));
    return buf.toString();
  }

  Future<void> _generate() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await explainPatientCase(
        apiKey: appState.geminiApiKey,
        clinicalSnapshot: _buildSnapshot(),
        arabic: _arabic,
      );
      if (mounted) {
        setState(() {
          _result = res;
          _loading = false;
        });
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

  Widget _sectionCard({
    required IconData icon,
    required Color color,
    required String title,
    required String body,
  }) {
    final isRtl = _arabic;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: MC.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border(
          left: isRtl ? BorderSide.none : BorderSide(color: color, width: 4),
          right: isRtl ? BorderSide(color: color, width: 4) : BorderSide.none,
        ),
      ),
      child: Directionality(
        textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, size: 17, color: color),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: MC.headingOf(context),
                  ),
                ),
              ),
            ]),
            const SizedBox(height: 8),
            Text(
              body.isEmpty ? '—' : body,
              style: TextStyle(
                fontSize: 13,
                height: 1.55,
                color: MC.textOf(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _localOverviewFallback() {
    final dx = p.g('dx').trim();
    final meds = p.records('med_records');
    final conns = p.records('connections');
    final bps = p.records('blood_products');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionCard(
          icon: Icons.medical_information_outlined,
          color: const Color(0xFF7C3AED),
          title: _arabic ? 'التشخيص المسجّل' : 'Recorded Diagnosis',
          body: dx.isNotEmpty ? dx : (_arabic ? 'لم يُسجّل تشخيص بعد.' : 'No diagnosis recorded yet.'),
        ),
        _sectionCard(
          icon: Icons.cable_rounded,
          color: const Color(0xFF0284C7),
          title: _arabic ? 'التركيبات والخطوط (${conns.length})' : 'Connections (${conns.length})',
          body: conns.isEmpty
              ? (_arabic ? 'لا توجد تركيبات مسجّلة.' : 'No connections recorded.')
              : conns
                  .map((c) => '• ${c['type'] ?? ''} — ${c['location'] ?? ''} ${c['size'] ?? ''}'.trim())
                  .join('\n'),
        ),
        _sectionCard(
          icon: Icons.medication_outlined,
          color: const Color(0xFF16A34A),
          title: _arabic ? 'العلاجات (${meds.length})' : 'Medications (${meds.length})',
          body: meds.isEmpty
              ? (_arabic ? 'لا توجد علاجات مسجّلة.' : 'No medications recorded.')
              : meds.map((m) => '• ${m['name'] ?? ''} (${m['category'] ?? ''})').join('\n'),
        ),
        _sectionCard(
          icon: Icons.bloodtype_outlined,
          color: const Color(0xFFDC2626),
          title: _arabic ? 'مشتقات الدم (${bps.length})' : 'Blood Products (${bps.length})',
          body: bps.isEmpty
              ? (_arabic ? 'لم تُسجّل مشتقات دم.' : 'No blood products recorded.')
              : bps.map((b) => '• ${b['type'] ?? ''} · ${b['volume'] ?? '-'} mL').join('\n'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasKey = appState.hasGeminiApiKey;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Hero AI header banner
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF6D28D9), Color(0xFF9333EA), Color(0xFF0EA5E9)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF7C3AED).withValues(alpha: 0.28),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.auto_awesome_rounded,
                      color: Colors.white, size: 22),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'AI Case Guide',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'شرح التشخيص · الريسك فاكتور · التركيبات · العلاجات · سبب الدم',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ChoiceChip(
                    label: const Text('عربي', style: TextStyle(fontSize: 12)),
                    selected: _arabic,
                    onSelected: (_) => setState(() => _arabic = true),
                  ),
                  ChoiceChip(
                    label: const Text('English', style: TextStyle(fontSize: 12)),
                    selected: !_arabic,
                    onSelected: (_) => setState(() => _arabic = false),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF6D28D9),
                    ),
                    onPressed: _loading ? null : _generate,
                    icon: _loading
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.auto_awesome_rounded, size: 17),
                    label: Text(
                      _loading
                          ? (_arabic ? 'جارٍ التحليل...' : 'Analyzing...')
                          : (_arabic ? 'اشرح الحالة بالـ AI' : 'Explain with AI'),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  if (_result != null)
                    IconButton.filledTonal(
                      tooltip: 'Copy explanation',
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.white.withValues(alpha: 0.2),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () async {
                        await Clipboard.setData(
                          ClipboardData(
                            text: _result!.toPlainText(arabic: _arabic),
                          ),
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('AI explanation copied!'),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.copy_rounded, size: 18),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        if (!hasKey)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF59E0B).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.4),
              ),
            ),
            child: const Row(children: [
              Icon(Icons.key_outlined, size: 18, color: Color(0xFFD97706)),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'To enable AI explanations, add your Gemini API key in Account → AI Photo Scanning (Gemini). Below is your quick local summary.',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ]),
          ),

        if (_error != null)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFDC2626).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              _error!,
              style: const TextStyle(
                color: Color(0xFFDC2626),
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),

        if (_result != null) ...[
          _sectionCard(
            icon: Icons.medical_information_outlined,
            color: const Color(0xFF7C3AED),
            title: _arabic ? '1) شرح التشخيص' : '1) Diagnosis Explanation',
            body: _result!.diagnosis,
          ),
          _sectionCard(
            icon: Icons.warning_amber_rounded,
            color: const Color(0xFFD97706),
            title: _arabic ? '2) عوامل الخطورة (Risk Factors)' : '2) Risk Factors',
            body: _result!.riskFactors,
          ),
          _sectionCard(
            icon: Icons.cable_rounded,
            color: const Color(0xFF0284C7),
            title: _arabic ? '3) التركيبات والخطوط' : '3) Connections & Lines',
            body: _result!.connections,
          ),
          _sectionCard(
            icon: Icons.medication_outlined,
            color: const Color(0xFF16A34A),
            title: _arabic ? '4) كل علاج ولزمته إيه' : '4) Medications Purpose',
            body: _result!.medications,
          ),
          _sectionCard(
            icon: Icons.bloodtype_outlined,
            color: const Color(0xFFDC2626),
            title: _arabic ? '5) ليه أدينا دم / مشتقات دم' : '5) Blood Products Rationale',
            body: _result!.bloodProducts,
          ),
          const StatusChip(
            'AI educational summary — always confirm with consultant & unit protocol',
            Color(0xFF64748B),
            icon: Icons.verified_user_outlined,
          ),
        ] else
          _localOverviewFallback(),
      ],
    );
  }
}
