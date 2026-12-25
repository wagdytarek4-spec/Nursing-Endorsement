import 'package:material_ui/material_ui.dart';
import '../../../core/theme/medicus_theme.dart';
import '../../../models/patient.dart';
import '../../../state/patient_store.dart';
import 'patient_common.dart';

/// Structured bilingual perinatal/maternal/neonatal History module
/// preserving full compatibility with legacy `history` free-text notes.
class StructuredHistorySection extends StatefulWidget {
  final Patient patient;
  final bool readOnly;

  const StructuredHistorySection({
    super.key,
    required this.patient,
    this.readOnly = false,
  });

  @override
  State<StructuredHistorySection> createState() =>
      _StructuredHistorySectionState();
}

class _StructuredHistorySectionState extends State<StructuredHistorySection> {
  Patient get p => widget.patient;
  bool get readOnly => widget.readOnly;

  void _toggleMulti(String key, String option) {
    if (readOnly) return;
    final list = p
        .g(key)
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (list.contains(option)) {
      list.remove(option);
    } else {
      list.add(option);
    }
    patientStore.updateField(p, key, list.join(', '), immediate: true);
    setState(() {});
  }

  void _setImmediate(String key, String value) {
    if (readOnly) return;
    patientStore.updateField(p, key, value, immediate: true);
    setState(() {});
  }

  void _setDebounced(String key, String value) {
    if (readOnly) return;
    patientStore.updateField(p, key, value);
  }

  void _flush() {
    if (readOnly) return;
    patientStore.flushPatient(p.id);
  }

  Widget _multiChips(String key, List<String> options, {Color? activeColor}) {
    final selected = p
        .g(key)
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet();
    final color = activeColor ?? MC.accentOf(context);
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final opt in options)
          FilterChip(
            label: Text(
              opt,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight:
                    selected.contains(opt) ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            selected: selected.contains(opt),
            selectedColor: color.withValues(alpha: 0.16),
            checkmarkColor: color,
            onSelected: readOnly ? null : (_) => _toggleMulti(key, opt),
          ),
      ],
    );
  }

  Widget _singleChips(String key, List<String> options, {Color? activeColor}) {
    final current = p.g(key).trim();
    final color = activeColor ?? MC.accentOf(context);
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final opt in options)
          ChoiceChip(
            label: Text(
              opt,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: current == opt ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            selected: current == opt,
            selectedColor: color.withValues(alpha: 0.16),
            onSelected: readOnly
                ? null
                : (sel) => _setImmediate(key, sel ? opt : ''),
          ),
      ],
    );
  }

  Widget _field(String key, String label, {String? hint, int lines = 1}) =>
      SyncedTextField(
        value: p.g(key),
        label: label,
        hint: hint,
        lines: lines,
        readOnly: readOnly,
        lastEditedBy: p.meta[key]?.by,
        onChanged: (v) => _setDebounced(key, v),
        onFocusLost: _flush,
      );

  Widget _subGroup({
    required IconData icon,
    required Color color,
    required String title,
    required String arabic,
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: MC.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: MC.borderOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 16, color: color),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: MC.headingOf(context),
                    ),
                  ),
                  Text(
                    arabic,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: MC.mutedOf(context),
                    ),
                  ),
                ],
              ),
            ),
          ]),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  Widget _subLabel(String text) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 5),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: MC.mutedOf(context),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: 'History (التاريخ المرضي للطفل والأم)',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _subGroup(
            icon: Icons.pregnant_woman_rounded,
            color: const Color(0xFF7C3AED),
            title: 'Maternal Illnesses & Complications',
            arabic: 'أمراض الأم ومضاعفات الحمل',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _subLabel('Maternal chronic diseases'),
                _multiChips(
                  'hx_mat_chronic',
                  const [
                    'Hypertension (PIH)',
                    'Gestational Diabetes (GDM)',
                    'Heart Disease',
                    'Thyroid Disorder',
                    'Anemia',
                    'None',
                  ],
                  activeColor: const Color(0xFF7C3AED),
                ),
                _subLabel('Pregnancy & infection risks'),
                _multiChips(
                  'hx_mat_risks',
                  const [
                    'PROM > 18 hrs',
                    'Maternal Fever',
                    'Chorioamnionitis',
                    'GBS Positive',
                    'GBS Negative',
                    'Oligohydramnios',
                    'Polyhydramnios',
                  ],
                  activeColor: const Color(0xFFE11D48),
                ),
                const SizedBox(height: 8),
                _field(
                  'hx_mat_serology',
                  'Maternal blood & serology',
                  hint: 'e.g. O+ · Rh compatible · VDRL/HBsAg Negative',
                ),
              ],
            ),
          ),
          _subGroup(
            icon: Icons.medication_outlined,
            color: const Color(0xFF0284C7),
            title: 'Antenatal Medications Given to Mother',
            arabic: 'أدوية الأم قبل الولادة',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _multiChips(
                  'hx_antenatal_meds',
                  const [
                    'Steroids (Dexamethasone)',
                    'MgSO4 (Neuroprotection)',
                    'IV Antibiotics',
                    'Antihypertensives',
                    'Insulin',
                  ],
                  activeColor: const Color(0xFF0284C7),
                ),
                const SizedBox(height: 8),
                _field(
                  'hx_antenatal_notes',
                  'Doses / timing',
                  hint: 'e.g. Dexamethasone x2 doses — complete',
                ),
              ],
            ),
          ),
          _subGroup(
            icon: Icons.child_friendly_outlined,
            color: const Color(0xFF0D9488),
            title: 'Perinatal & Birth History',
            arabic: 'تفاصيل الولادة',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _subLabel('Delivery mode'),
                _singleChips(
                  'hx_delivery_mode',
                  const [
                    'NVD',
                    'CS (Elective)',
                    'CS (Emergency)',
                    'Assisted / Vacuum',
                  ],
                  activeColor: const Color(0xFF0D9488),
                ),
                _subLabel('Amniotic fluid'),
                _singleChips(
                  'hx_amniotic',
                  const [
                    'Clear',
                    'Meconium-stained',
                    'Blood-stained',
                    'Foul-smelling',
                  ],
                  activeColor: const Color(0xFFD97706),
                ),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(child: _field('hx_apgar_1', 'Apgar 1m', hint: '6')),
                  const SizedBox(width: 8),
                  Expanded(child: _field('hx_apgar_5', 'Apgar 5m', hint: '8')),
                  const SizedBox(width: 8),
                  Expanded(child: _field('hx_apgar_10', 'Apgar 10m', hint: '9')),
                ]),
                _subLabel('Delivery room resuscitation'),
                _multiChips(
                  'hx_resus',
                  const [
                    'Tactile stimulation',
                    'Suctioned',
                    'PPV / Ambu bag',
                    'CPAP initiated',
                    'Intubation',
                    'Chest compressions',
                    'Adrenaline',
                  ],
                  activeColor: const Color(0xFF0D9488),
                ),
              ],
            ),
          ),
          _subGroup(
            icon: Icons.child_care_rounded,
            color: const Color(0xFFEA580C),
            title: 'Neonatal Medical & Conditions',
            arabic: 'أمراض ومشاكل الطفل',
            child: _multiChips(
              'hx_neo_conditions',
              const [
                'Prematurity',
                'RDS / RD',
                'Suspected Early Sepsis',
                'Late-Onset Sepsis',
                'Jaundice',
                'Congenital Anomalies',
                'Surgical History',
                'Hypoglycemia',
              ],
              activeColor: const Color(0xFFEA580C),
            ),
          ),
          _subGroup(
            icon: Icons.family_restroom_outlined,
            color: const Color(0xFF16A34A),
            title: 'Family & Genetic History',
            arabic: 'التاريخ العائلي والوراثي',
            child: _field(
              'hx_family',
              'Family / sibling NICU history',
              hint: 'e.g. No sibling NICU admissions, no genetic diseases',
              lines: 2,
            ),
          ),
          _field(
            'history',
            'Clinical Notes / Handover History',
            hint: 'Summary of maternal & perinatal handover history...',
            lines: 4,
          ),
        ],
      ),
    );
  }
}
