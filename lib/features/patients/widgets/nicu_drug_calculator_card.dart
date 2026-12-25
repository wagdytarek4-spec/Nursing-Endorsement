import 'package:material_ui/material_ui.dart';
import '../../../core/clinical/clinical_calculators.dart';
import '../../../core/theme/medicus_theme.dart';
import '../../../models/patient.dart';
import 'patient_common.dart';

class NicuDrugSpec {
  final String name;
  final String category;
  final double defaultDosePerKg;
  final String doseUnit; // 'mg', 'mcg', 'mL'
  final String interval;
  final String route;
  final double? defaultConcMgPerMl;
  final String guidance;

  const NicuDrugSpec({
    required this.name,
    required this.category,
    required this.defaultDosePerKg,
    this.doseUnit = 'mg',
    required this.interval,
    required this.route,
    this.defaultConcMgPerMl,
    required this.guidance,
  });
}

/// Curated NICU reference dosing table (always verify against unit formulary / Neofax).
const List<NicuDrugSpec> kNicuDrugFormulary = [
  // Antibiotics
  NicuDrugSpec(
    name: 'Ampicillin',
    category: 'Antibiotics',
    defaultDosePerKg: 50,
    interval: 'q8h–q12h (per PNA/GA)',
    route: 'IV',
    defaultConcMgPerMl: 100,
    guidance: 'Meningitis / GBS: up to 75–100 mg/kg/dose.',
  ),
  NicuDrugSpec(
    name: 'Garamycin (Gentamicin)',
    category: 'Antibiotics',
    defaultDosePerKg: 4.0,
    interval: 'q24h–q48h (per GA)',
    route: 'IV',
    defaultConcMgPerMl: 10,
    guidance: 'Monitor renal function & trough level if >48h.',
  ),
  NicuDrugSpec(
    name: 'Vancomycin',
    category: 'Antibiotics',
    defaultDosePerKg: 15,
    interval: 'q8h–q24h (per PMA/Cr)',
    route: 'IV over 60 min',
    defaultConcMgPerMl: 5,
    guidance: 'Infuse slowly over 60 min (max 5 mg/mL). Check trough.',
  ),
  NicuDrugSpec(
    name: 'Cefotaxime',
    category: 'Antibiotics',
    defaultDosePerKg: 50,
    interval: 'q8h–q12h',
    route: 'IV',
    defaultConcMgPerMl: 100,
    guidance: 'Safe alternative in hyperbilirubinemia / renal stress.',
  ),
  NicuDrugSpec(
    name: 'Meropenem',
    category: 'Antibiotics',
    defaultDosePerKg: 20,
    interval: 'q8h–q12h',
    route: 'IV over 30 min',
    defaultConcMgPerMl: 20,
    guidance: '40 mg/kg/dose for meningitis.',
  ),
  NicuDrugSpec(
    name: 'Unasyn (Amp/Sulbactam)',
    category: 'Antibiotics',
    defaultDosePerKg: 50,
    interval: 'q8h–q12h',
    route: 'IV',
    defaultConcMgPerMl: 50,
    guidance: 'Calculated on ampicillin component.',
  ),
  NicuDrugSpec(
    name: 'Maxipime (Cefepime)',
    category: 'Antibiotics',
    defaultDosePerKg: 30,
    interval: 'q12h',
    route: 'IV over 30 min',
    defaultConcMgPerMl: 40,
    guidance: '50 mg/kg/dose for severe sepsis / meningitis.',
  ),
  NicuDrugSpec(
    name: 'Flagyl (Metronidazole)',
    category: 'Antibiotics',
    defaultDosePerKg: 7.5,
    interval: 'q12h–q24h',
    route: 'IV over 30–60 min',
    defaultConcMgPerMl: 5,
    guidance: '15 mg/kg loading dose often used first.',
  ),
  NicuDrugSpec(
    name: 'Linezolid',
    category: 'Antibiotics',
    defaultDosePerKg: 10,
    interval: 'q8h–q12h',
    route: 'IV / Oral',
    defaultConcMgPerMl: 2,
    guidance: 'Infuse over 30–120 min. Monitor platelets.',
  ),
  NicuDrugSpec(
    name: 'Dalacin (Clindamycin)',
    category: 'Antibiotics',
    defaultDosePerKg: 5,
    interval: 'q6h–q12h',
    route: 'IV',
    defaultConcMgPerMl: 10,
    guidance: 'Infuse over 20–30 min. Watch for loose stools.',
  ),
  // Respiratory
  NicuDrugSpec(
    name: 'Caffeine Citrate (Loading)',
    category: 'Respiratory',
    defaultDosePerKg: 20,
    interval: 'Single load',
    route: 'IV / Oral',
    defaultConcMgPerMl: 20,
    guidance: 'Infuse over 30 min. Start maintenance 24h later.',
  ),
  NicuDrugSpec(
    name: 'Caffeine Citrate (Maintenance)',
    category: 'Respiratory',
    defaultDosePerKg: 5,
    interval: 'q24h',
    route: 'IV / Oral',
    defaultConcMgPerMl: 20,
    guidance: 'May increase up to 10 mg/kg/day per consultant.',
  ),
  // Sedation / Neuro
  NicuDrugSpec(
    name: 'Phenobarbitone (Loading)',
    category: 'Neuro / Sedation',
    defaultDosePerKg: 20,
    interval: 'Single load',
    route: 'IV over 20 min',
    defaultConcMgPerMl: 20,
    guidance: 'Monitor RR, HR & BP during infusion.',
  ),
  NicuDrugSpec(
    name: 'Phenobarbitone (Maintenance)',
    category: 'Neuro / Sedation',
    defaultDosePerKg: 4,
    interval: 'q12h–q24h',
    route: 'IV / Oral',
    defaultConcMgPerMl: 20,
    guidance: 'Typical range 3–5 mg/kg/day.',
  ),
  NicuDrugSpec(
    name: 'Dormicum (Midazolam)',
    category: 'Neuro / Sedation',
    defaultDosePerKg: 0.1,
    interval: 'Bolus / PRN',
    route: 'IV slow push',
    defaultConcMgPerMl: 1,
    guidance: 'Watch for hypotension & respiratory depression.',
  ),
  NicuDrugSpec(
    name: 'Fentanyl',
    category: 'Neuro / Sedation',
    defaultDosePerKg: 1.0,
    doseUnit: 'mcg',
    interval: 'q2h–q4h PRN',
    route: 'IV slow push',
    defaultConcMgPerMl: null,
    guidance: 'Slow push over 3–5 min to avoid chest wall rigidity.',
  ),
  // Other
  NicuDrugSpec(
    name: 'Calcium Gluconate 10%',
    category: 'Other',
    defaultDosePerKg: 1.0,
    doseUnit: 'mL',
    interval: 'Single / PRN',
    route: 'IV diluted over 30–60 min',
    defaultConcMgPerMl: null,
    guidance: 'Dilute 1:1 with D5W/NS. Monitor ECG & IV site.',
  ),
  NicuDrugSpec(
    name: 'Paracetamol (IV)',
    category: 'Other',
    defaultDosePerKg: 7.5,
    interval: 'q6h–q8h',
    route: 'IV over 15 min',
    defaultConcMgPerMl: 10,
    guidance: 'Term/older neonates: up to 10–15 mg/kg/dose.',
  ),
  NicuDrugSpec(
    name: 'Nexium (Esomeprazole)',
    category: 'Other',
    defaultDosePerKg: 0.5,
    interval: 'q24h',
    route: 'Oral / IV',
    defaultConcMgPerMl: null,
    guidance: 'Confirm unit protocol for neonatal GERD dosing.',
  ),
];

({double dose, double? volumeMl}) computeNicuDrugDose({
  required double weightKg,
  required double dosePerKg,
  double? concentrationPerMl,
}) {
  final totalDose = weightKg * dosePerKg;
  final vol = (concentrationPerMl != null && concentrationPerMl > 0)
      ? totalDose / concentrationPerMl
      : null;
  return (dose: totalDose, volumeMl: vol);
}

class NicuDrugDoseCalculatorCard extends StatefulWidget {
  final Patient patient;

  const NicuDrugDoseCalculatorCard({super.key, required this.patient});

  @override
  State<NicuDrugDoseCalculatorCard> createState() =>
      _NicuDrugDoseCalculatorCardState();
}

class _NicuDrugDoseCalculatorCardState
    extends State<NicuDrugDoseCalculatorCard> {
  NicuDrugSpec _selected = kNicuDrugFormulary.first;
  late final TextEditingController _wtCtrl;
  late final TextEditingController _dosePerKgCtrl;
  late final TextEditingController _concCtrl;

  @override
  void initState() {
    super.initState();
    final kg = parseWeightKg(widget.patient.g('weight'));
    _wtCtrl = TextEditingController(
        text: kg != null ? kg.toStringAsFixed(3) : '');
    _dosePerKgCtrl =
        TextEditingController(text: '${_selected.defaultDosePerKg}');
    _concCtrl = TextEditingController(
      text: _selected.defaultConcMgPerMl != null
          ? '${_selected.defaultConcMgPerMl}'
          : '',
    );
  }

  @override
  void dispose() {
    _wtCtrl.dispose();
    _dosePerKgCtrl.dispose();
    _concCtrl.dispose();
    super.dispose();
  }

  void _pickDrug(NicuDrugSpec drug) {
    setState(() {
      _selected = drug;
      _dosePerKgCtrl.text = '${drug.defaultDosePerKg}';
      _concCtrl.text =
          drug.defaultConcMgPerMl != null ? '${drug.defaultConcMgPerMl}' : '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final wt = double.tryParse(_wtCtrl.text.trim()) ?? 0;
    final dpk = double.tryParse(_dosePerKgCtrl.text.trim()) ?? 0;
    final conc = double.tryParse(_concCtrl.text.trim());
    final res = wt > 0 && dpk > 0
        ? computeNicuDrugDose(
            weightKg: wt,
            dosePerKg: dpk,
            concentrationPerMl: conc,
          )
        : null;

    return SectionCard(
      title: 'NICU Drug Dose Calculator (حسب الوزن)',
      trailing: const StatusChip('Quick Ref', Color(0xFF7C3AED)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DropdownButtonFormField<NicuDrugSpec>(
            initialValue: _selected,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Select medication',
              prefixIcon: Icon(Icons.medication_outlined, size: 19),
            ),
            items: [
              for (final d in kNicuDrugFormulary)
                DropdownMenuItem(
                  value: d,
                  child: Text(
                    '${d.name} (${d.category})',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
            ],
            onChanged: (v) {
              if (v != null) _pickDrug(v);
            },
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _wtCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Weight (kg)'),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _dosePerKgCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Dose (${_selected.doseUnit}/kg)',
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _concCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Conc (${_selected.doseUnit}/mL)',
                  hintText: 'Optional',
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          if (res != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: MC.softAccentOf(context),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: MC.accentOf(context).withValues(alpha: 0.35),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Calculated Dose',
                            style: TextStyle(
                              fontSize: 11,
                              color: MC.mutedOf(context),
                            ),
                          ),
                          Text(
                            '${res.dose >= 10 ? res.dose.toStringAsFixed(1) : res.dose.toStringAsFixed(2)} ${_selected.doseUnit}',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: MC.headingOf(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (res.volumeMl != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: MC.accentOf(context),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'Draw ${res.volumeMl! >= 1 ? res.volumeMl!.toStringAsFixed(2) : res.volumeMl!.toStringAsFixed(3)} mL',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ),
                  ]),
                  const SizedBox(height: 6),
                  Wrap(spacing: 6, runSpacing: 4, children: [
                    StatusChip(_selected.route, const Color(0xFF0284C7)),
                    StatusChip(_selected.interval, const Color(0xFF0D9488)),
                  ]),
                  const SizedBox(height: 6),
                  Text(
                    _selected.guidance,
                    style: TextStyle(fontSize: 11.5, color: MC.textOf(context)),
                  ),
                ],
              ),
            )
          else
            Text(
              'Enter baby weight (kg) to calculate the dose immediately.',
              style: TextStyle(color: MC.mutedOf(context), fontSize: 12),
            ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Text(
              'Reference only — always double-check doses against Neofax / unit protocol & consultant order before administration.',
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
