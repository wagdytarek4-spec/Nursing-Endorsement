import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import '../../../core/clinical/clinical_calculators.dart';
import '../../../core/theme/medicus_theme.dart';
import '../../../models/patient.dart';
import '../../../state/app_state.dart';
import '../../../state/patient_store.dart';
import 'bilirubin_chart_card.dart';
import 'nicu_drug_calculator_card.dart';
import 'patient_common.dart';

class ClinicalCalculatorsTab extends StatefulWidget {
  final Patient patient;
  final bool readOnly;

  const ClinicalCalculatorsTab({
    super.key,
    required this.patient,
    this.readOnly = false,
  });

  @override
  State<ClinicalCalculatorsTab> createState() => _ClinicalCalculatorsTabState();
}

class _ClinicalCalculatorsTabState extends State<ClinicalCalculatorsTab> {
  // I/O controllers
  late final TextEditingController _weightCtrl;
  final _ivCtrl = TextEditingController();
  final _feedCtrl = TextEditingController();
  final _medsCtrl = TextEditingController();
  final _urineCtrl = TextEditingController();
  final _otherOutCtrl = TextEditingController();
  double _periodHours = 24.0;

  // Infusion calculator controllers
  final _doseCtrl = TextEditingController();
  final _drugMgCtrl = TextEditingController();
  final _diluentMlCtrl = TextEditingController(text: '50');
  InfusionDoseUnit _doseUnit = InfusionDoseUnit.mcgPerKgPerMin;

  @override
  void initState() {
    super.initState();
    final parsedKg = parseWeightKg(widget.patient.g('weight'));
    _weightCtrl = TextEditingController(
      text: parsedKg != null ? parsedKg.toStringAsFixed(3) : '',
    );
  }

  @override
  void didUpdateWidget(covariant ClinicalCalculatorsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.patient.id != widget.patient.id) {
      final parsedKg = parseWeightKg(widget.patient.g('weight'));
      _weightCtrl.text = parsedKg != null ? parsedKg.toStringAsFixed(3) : '';
    }
  }

  @override
  void dispose() {
    _weightCtrl.dispose();
    _ivCtrl.dispose();
    _feedCtrl.dispose();
    _medsCtrl.dispose();
    _urineCtrl.dispose();
    _otherOutCtrl.dispose();
    _doseCtrl.dispose();
    _drugMgCtrl.dispose();
    _diluentMlCtrl.dispose();
    super.dispose();
  }

  double _num(TextEditingController c) =>
      double.tryParse(c.text.trim()) ?? 0.0;

  double? get _weightKg {
    final v = double.tryParse(_weightCtrl.text.trim());
    return (v != null && v > 0) ? v : null;
  }

  void _saveIoRecord(FluidBalanceResult res) {
    final now = DateTime.now();
    final stamp =
        '${now.day.toString().padLeft(2, "0")}/${now.month.toString().padLeft(2, "0")}/${now.year} ${now.hour.toString().padLeft(2, "0")}:${now.minute.toString().padLeft(2, "0")}';
    final summaryParts = <String>[
      'In ${res.totalIntakeMl.toStringAsFixed(1)} mL',
      'Out ${res.totalOutputMl.toStringAsFixed(1)} mL',
      'Net ${res.netBalanceMl >= 0 ? '+' : ''}${res.netBalanceMl.toStringAsFixed(1)} mL (${res.periodHours.toStringAsFixed(0)}h)',
      if (res.tfiMlPerKgPerDay != null)
        'TFI ${res.tfiMlPerKgPerDay!.toStringAsFixed(1)} mL/kg/d',
      if (res.uopMlPerKgPerHr != null)
        'UOP ${res.uopMlPerKgPerHr!.toStringAsFixed(2)} mL/kg/h',
    ];
    final items = widget.patient.records('io_records')
      ..add({
        'timestamp': stamp,
        'periodHours': res.periodHours,
        'intakeMl': res.totalIntakeMl,
        'outputMl': res.totalOutputMl,
        'netMl': res.netBalanceMl,
        'tfi': res.tfiMlPerKgPerDay,
        'uop': res.uopMlPerKgPerHr,
        'summary': summaryParts.join(' · '),
        'by': appState.currentUserName,
        'createdAt': now.millisecondsSinceEpoch,
      });
    patientStore.updateField(
      widget.patient,
      'io_records',
      jsonEncode(items),
      immediate: true,
    );
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Fluid balance (I/O) saved to patient record')),
    );
  }

  Widget _numField(TextEditingController c, String label, {String? hint}) =>
      TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: label, hintText: hint),
        onChanged: (_) => setState(() {}),
      );

  Widget _metricTile(String label, String value, {Color color = MC.navy}) =>
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 11, color: MC.muted)),
            const SizedBox(height: 2),
            Text(
              value,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = widget.patient;
    final ageSummary = computeNeonatalAge(p);
    final wtKg = _weightKg;
    final io = computeFluidBalance(
      ivFluidsMl: _num(_ivCtrl),
      feedsMl: _num(_feedCtrl),
      medsAndBloodMl: _num(_medsCtrl),
      urineMl: _num(_urineCtrl),
      otherOutputMl: _num(_otherOutCtrl),
      periodHours: _periodHours,
      weightKg: wtKg,
    );
    final maint = wtKg != null ? computeHollidaySegar(wtKg) : null;
    final infusion = wtKg != null
        ? computeInfusionRate(
            weightKg: wtKg,
            orderedDose: _num(_doseCtrl),
            unit: _doseUnit,
            drugAmountMg: _num(_drugMgCtrl),
            diluentVolumeMl: _num(_diluentMlCtrl),
          )
        : null;
    final savedIo = p.records('io_records');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Neonatal Age / PMA Calculator
        SectionCard(
          title: 'Postmenstrual & Corrected Age (NICU)',
          child: ageSummary == null
              ? const Text(
                  'Enter both Birth Date (DD/MM/YYYY) and GA (e.g. 32+4 or 33 wk) in Patient Info to automatically calculate PNA, PMA, and Corrected Age.',
                  style: TextStyle(color: MC.muted, fontSize: 12.5),
                )
              : responsiveWrap([
                  _metricTile('Birth GA', ageSummary.birthGa.formatted),
                  _metricTile(
                    'Chronological Age (PNA)',
                    ageSummary.pnaFormatted,
                  ),
                  _metricTile(
                    'Postmenstrual Age (PMA)',
                    ageSummary.pmaFormatted,
                    color: MC.blue,
                  ),
                  if (ageSummary.correctedFormatted != null)
                    _metricTile(
                      'Corrected Age',
                      ageSummary.correctedFormatted!,
                      color: const Color(0xFF00897B),
                    ),
                ], maxCols: 2),
        ),
        const SizedBox(height: 12),

        // 2. Fluid Balance (I/O) & TFI / UOP
        SectionCard(
          title: 'Fluid Balance (I/O) & TFI Calculator',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 170,
                    child: _numField(
                      _weightCtrl,
                      'Weight (kg)',
                      hint: 'e.g. 1.25',
                    ),
                  ),
                  Wrap(spacing: 6, children: [
                    for (final h in const [8.0, 12.0, 24.0])
                      ChoiceChip(
                        label: Text('${h.toStringAsFixed(0)}h'),
                        selected: _periodHours == h,
                        onSelected: (_) => setState(() => _periodHours = h),
                      ),
                  ]),
                ],
              ),
              const SizedBox(height: 12),
              responsiveWrap([
                _numField(_ivCtrl, 'IV Fluids (mL)'),
                _numField(_feedCtrl, 'Feeds / Enteral (mL)'),
                _numField(_medsCtrl, 'Meds / Blood (mL)'),
                _numField(_urineCtrl, 'Urine Output (mL)'),
                _numField(_otherOutCtrl, 'Stool / Drains / Other (mL)'),
              ], maxCols: 3),
              const SizedBox(height: 14),
              responsiveWrap([
                _metricTile(
                  'Total Intake',
                  '${io.totalIntakeMl.toStringAsFixed(1)} mL',
                  color: MC.blue,
                ),
                _metricTile(
                  'Total Output',
                  '${io.totalOutputMl.toStringAsFixed(1)} mL',
                  color: const Color(0xFF607D8B),
                ),
                _metricTile(
                  'Net Balance (${_periodHours.toStringAsFixed(0)}h)',
                  '${io.netBalanceMl >= 0 ? '+' : ''}${io.netBalanceMl.toStringAsFixed(1)} mL',
                  color: io.netBalanceMl >= 0
                      ? const Color(0xFF1FA37A)
                      : const Color(0xFFE8A317),
                ),
                _metricTile(
                  'TFI (mL/kg/day)',
                  io.tfiMlPerKgPerDay != null
                      ? '${io.tfiMlPerKgPerDay!.toStringAsFixed(1)} mL/kg/d'
                      : 'Enter weight',
                  color: MC.navy,
                ),
                _metricTile(
                  'Urine Output (UOP)',
                  io.uopMlPerKgPerHr != null
                      ? '${io.uopMlPerKgPerHr!.toStringAsFixed(2)} mL/kg/hr${io.isSevereOliguric ? ' · CRIT LOW' : io.isOliguric ? ' · LOW' : ''}'
                      : 'Enter weight',
                  color: io.isSevereOliguric
                      ? const Color(0xFFD64545)
                      : io.isOliguric
                          ? const Color(0xFFE8A317)
                          : const Color(0xFF1FA37A),
                ),
                if (maint != null)
                  _metricTile(
                    'Holliday-Segar Maint.',
                    '${maint.mlPerDay.toStringAsFixed(0)} mL/d (${maint.mlPerHr.toStringAsFixed(1)} mL/h)',
                    color: const Color(0xFF547C9B),
                  ),
              ], maxCols: 3),
              if (!widget.readOnly) ...[
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed:
                      (io.totalIntakeMl > 0 || io.totalOutputMl > 0)
                          ? () => _saveIoRecord(io)
                          : null,
                  icon: const Icon(Icons.save_outlined, size: 18),
                  label: const Text('Save I/O Record to Patient'),
                ),
              ],
              if (savedIo.isNotEmpty) ...[
                const Divider(height: 24),
                const Text(
                  'Saved I/O History',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: MC.navy,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 8),
                for (var i = savedIo.length - 1; i >= 0; i--)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Card(
                      child: ListTile(
                        dense: true,
                        leading: const Icon(
                          Icons.water_drop_outlined,
                          color: MC.blue,
                        ),
                        title: Text(
                          (savedIo[i]['summary'] ?? '').toString(),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          '${savedIo[i]['timestamp'] ?? ''}${(savedIo[i]['by'] ?? '').toString().isNotEmpty ? ' · by ${savedIo[i]['by']}' : ''}',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        trailing: widget.readOnly
                            ? null
                            : IconButton(
                                icon: const Icon(Icons.delete_outline, size: 18),
                                onPressed: () {
                                  final next = p.records('io_records')
                                    ..removeAt(i);
                                  patientStore.updateField(
                                    p,
                                    'io_records',
                                    jsonEncode(next),
                                    immediate: true,
                                  );
                                },
                              ),
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 3. Continuous IV Infusion Rate Calculator
        SectionCard(
          title: 'IV Infusion Pump Rate Calculator',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              responsiveWrap([
                _numField(_doseCtrl, 'Ordered Dose', hint: 'e.g. 5'),
                DropdownButtonFormField<InfusionDoseUnit>(
                  initialValue: _doseUnit,
                  decoration: const InputDecoration(labelText: 'Dose Unit'),
                  items: [
                    for (final u in InfusionDoseUnit.values)
                      DropdownMenuItem(value: u, child: Text(u.label)),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _doseUnit = v);
                  },
                ),
                _numField(_drugMgCtrl, 'Drug in Syringe (mg)', hint: 'e.g. 30'),
                _numField(_diluentMlCtrl, 'Total Volume (mL)', hint: 'e.g. 50'),
              ], maxCols: 2),
              const SizedBox(height: 12),
              if (infusion != null)
                responsiveWrap([
                  _metricTile(
                    'Syringe Pump Rate',
                    '${infusion.rateMlPerHr.toStringAsFixed(2)} mL/hr',
                    color: MC.blue,
                  ),
                  _metricTile(
                    'Concentration',
                    '${infusion.concentrationMcgPerMl.toStringAsFixed(1)} mcg/mL',
                    color: MC.navy,
                  ),
                  _metricTile(
                    'Delivery Rate',
                    '${infusion.totalMcgPerHr.toStringAsFixed(1)} mcg/hr',
                    color: const Color(0xFF00897B),
                  ),
                ], maxCols: 3)
              else
                const Text(
                  'Enter Weight (above), Ordered Dose, Drug Amount (mg), and Total Volume (mL) to compute infusion rate.',
                  style: TextStyle(color: MC.muted, fontSize: 12.5),
                ),
              const SizedBox(height: 10),
              const Text(
                'Safety note: Always verify drug concentrations and pump rates independently per institutional double-check policy.',
                style: TextStyle(
                  color: Color(0xFFB45309),
                  fontSize: 11.5,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 4. Quick NICU Drug Dose Calculator (weight-based)
        NicuDrugDoseCalculatorCard(patient: widget.patient),
        const SizedBox(height: 12),

        // 5. NICE CG98 Bilirubin / Phototherapy Chart
        SectionCard(
          title: 'Jaundice / Phototherapy Curve (NICE CG98)',
          child: BilirubinChartCard(patient: widget.patient),
        ),
      ],
    );
  }
}
