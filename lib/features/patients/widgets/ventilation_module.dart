import 'package:material_ui/material_ui.dart';
import '../../../core/theme/medicus_theme.dart';
import '../../../models/patient.dart';
import '../../../state/patient_store.dart';
import 'patient_common.dart';

/// Dynamic multi-mode Respiratory Support / Ventilation module modeled after
/// modern NICU handover sheets (Ventilator, CPAP/BiPAP, Head Box, Nasal Cannula,
/// High Flow, Incubator O2, Room Air).
class VentilationModule extends StatefulWidget {
  final Patient patient;
  final bool readOnly;

  const VentilationModule({
    super.key,
    required this.patient,
    this.readOnly = false,
  });

  @override
  State<VentilationModule> createState() => _VentilationModuleState();
}

class _VentilationModuleState extends State<VentilationModule> {
  static const _modes = [
    ('Ventilator', 'Ventilator', 'A/C · SIMV', Icons.air_rounded, Color(0xFF0284C7)),
    ('CPAP', 'CPAP / BiPAP', 'Non-invasive', Icons.masks_outlined, Color(0xFF7C3AED)),
    ('Head Box', 'Head Box', 'O2 Hood', Icons.all_inbox_outlined, Color(0xFF0D9488)),
    ('Nasal Cannula', 'Nasal', 'Low Flow', Icons.waves_rounded, Color(0xFF059669)),
    ('High Flow', 'High Flow', 'HFNC', Icons.grain_rounded, Color(0xFFD97706)),
    ('Incubator', 'Incubator', 'O2 Port', Icons.crib_outlined, Color(0xFFE11D48)),
    ('Room Air', 'Room Air', 'FiO2 21%', Icons.eco_outlined, Color(0xFF16A34A)),
  ];

  Patient get p => widget.patient;
  bool get readOnly => widget.readOnly;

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

  Widget _field(
    String key,
    String label, {
    String? hint,
    int lines = 1,
  }) =>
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

  Widget _chips(String key, List<String> options) {
    final current = p.g(key).trim();
    final accent = MC.accentOf(context);
    return Wrap(
      spacing: 7,
      runSpacing: 6,
      children: [
        for (final opt in options)
          ChoiceChip(
            label: Text(
              opt,
              style: TextStyle(
                fontSize: 12,
                fontWeight: current == opt ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            selected: current == opt,
            selectedColor: accent.withValues(alpha: 0.16),
            onSelected: readOnly
                ? null
                : (sel) => _setImmediate(key, sel ? opt : ''),
          ),
      ],
    );
  }

  Widget _stepperField({
    required String key,
    required String label,
    required String unit,
    required double step,
    required double min,
    required double max,
  }) {
    final raw = p.g(key).trim();
    final currentVal = double.tryParse(raw.replaceAll(RegExp(r'[^0-9.]'), '')) ?? 0;

    void adjust(double delta) {
      if (readOnly) return;
      final next = (currentVal + delta).clamp(min, max);
      final formatted = next == next.roundToDouble()
          ? next.toInt().toString()
          : next.toStringAsFixed(step < 0.5 ? 2 : 1).replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
      _setImmediate(key, formatted);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: SyncedTextField(
              value: p.g(key),
              label: '$label ($unit)',
              readOnly: readOnly,
              lastEditedBy: p.meta[key]?.by,
              onChanged: (v) => _setDebounced(key, v),
              onFocusLost: _flush,
            ),
          ),
          if (!readOnly) ...[
            const SizedBox(width: 6),
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton.filledTonal(
                    tooltip: 'Decrease $label',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => adjust(-step),
                    icon: const Icon(Icons.remove, size: 18),
                  ),
                  const SizedBox(width: 4),
                  IconButton.filledTonal(
                    tooltip: 'Increase $label',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => adjust(step),
                    icon: const Icon(Icons.add, size: 18),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _subCard({
    required String title,
    required IconData icon,
    required Color color,
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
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
            Text(
              title,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: MC.headingOf(context),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _grid(List<Widget> fields) => LayoutBuilder(
        builder: (context, constraints) {
          final cols = constraints.maxWidth >= 520 ? 3 : 2;
          const gap = 10.0;
          final w = (constraints.maxWidth - gap * (cols - 1)) / cols;
          return Wrap(
            spacing: gap,
            runSpacing: 0,
            children: [
              for (final f in fields) SizedBox(width: w, child: f),
            ],
          );
        },
      );

  Widget _modeSelector(String current) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          for (final (value, label, sub, icon, color) in _modes)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: readOnly ? null : () => _setImmediate('vent_type', value),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 96,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                  decoration: BoxDecoration(
                    color: current == value
                        ? color.withValues(alpha: MC.isDark(context) ? 0.24 : 0.12)
                        : MC.surfaceOf(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: current == value ? color : MC.borderOf(context),
                      width: current == value ? 2.0 : 1.0,
                    ),
                    boxShadow: current == value
                        ? [
                            BoxShadow(
                              color: color.withValues(alpha: 0.22),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ]
                        : null,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: current == value
                                  ? color
                                  : color.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              icon,
                              size: 19,
                              color: current == value ? Colors.white : color,
                            ),
                          ),
                          if (current == value)
                            Positioned(
                              right: -6,
                              top: -6,
                              child: Icon(Icons.check_circle,
                                  size: 15, color: color),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: current == value
                              ? FontWeight.w800
                              : FontWeight.w600,
                          color: current == value ? color : MC.textOf(context),
                        ),
                      ),
                      Text(
                        sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 9.5,
                          color: MC.mutedOf(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _suctionPicker() {
    final ctrl = TextEditingController(text: p.g('vent_suction'));
    return DatePickerTextField(
      controller: ctrl,
      label: 'Last suction / secretions',
      hint: 'e.g. 2026-12-25 14:00 · Clear/Thin',
      includeTime: true,
      onPicked: () => _setImmediate('vent_suction', ctrl.text.trim()),
    );
  }

  Widget _bodyForMode(String type) {
    switch (type) {
      case 'Ventilator':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _subCard(
              title: 'Ventilator Mode',
              icon: Icons.tune_rounded,
              color: const Color(0xFF0284C7),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _chips('vent_mode', const ['A/C', 'SIMV', 'PSV', 'PRVC', 'HFO']),
                  const SizedBox(height: 10),
                  _field('vent_mode', 'Mode (custom)', hint: 'e.g. A/C · SIMV'),
                ],
              ),
            ),
            _subCard(
              title: 'ET Tube Safety',
              icon: Icons.health_and_safety_outlined,
              color: const Color(0xFFD97706),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _grid([
                    _field('vent_ett_size', 'ETT Size (ID)', hint: 'e.g. 3.0 mm'),
                    _field('vent_ett_depth', 'Fixation Depth', hint: 'e.g. 7.5 cm lip'),
                    _field('vent_secretions', 'Secretions', hint: 'Clear / Thin'),
                  ]),
                  Text(
                    'Bilateral air entry',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: MC.mutedOf(context),
                    ),
                  ),
                  const SizedBox(height: 6),
                  _chips(
                    'vent_air_entry',
                    const ['Equal bilaterally', 'Decreased Right', 'Decreased Left'],
                  ),
                  const SizedBox(height: 10),
                  if (!readOnly) _suctionPicker() else _field('vent_suction', 'Last suction'),
                ],
              ),
            ),
            _subCard(
              title: 'Set Parameters (Machine)',
              icon: Icons.settings_input_component_outlined,
              color: const Color(0xFF7C3AED),
              child: _grid([
                _field('vent_pip', 'PIP (cmH2O)', hint: 'e.g. 18'),
                _field('vent_peep', 'PEEP (cmH2O)', hint: 'e.g. 5.0'),
                _field('vent_rate', 'Rate (bpm)', hint: 'e.g. 45'),
                _field('vent_fio2', 'FiO2 (%)', hint: 'e.g. 35'),
                _field('vent_ti', 'Ti (s)', hint: 'e.g. 0.35'),
                _field('vent_flow', 'Flow (L/min)', hint: 'e.g. 6.0'),
              ]),
            ),
            _subCard(
              title: 'Measured Patient Values',
              icon: Icons.monitor_heart_outlined,
              color: const Color(0xFF16A34A),
              child: _grid([
                _field('vent_vt', 'VT Exhaled', hint: 'e.g. 9.8 mL'),
                _field('vent_total_rr', 'Total RR', hint: 'e.g. 48'),
                _field('vent_spo2', 'SpO2 (%)', hint: 'e.g. 94%'),
                _field('vent_etco2', 'ETCO2 (mmHg)', hint: 'e.g. 42'),
              ]),
            ),
          ],
        );

      case 'CPAP':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _subCard(
              title: 'Interface Type',
              icon: Icons.masks_outlined,
              color: const Color(0xFF7C3AED),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _chips(
                    'vent_interface',
                    const ['Nasal Prongs', 'Nasal Mask', 'RAM Cannula', 'BiPAP'],
                  ),
                  const SizedBox(height: 10),
                  _field('vent_interface_size', 'Interface size', hint: 'e.g. Size 1'),
                ],
              ),
            ),
            _subCard(
              title: 'CPAP / BiPAP Settings (Set)',
              icon: Icons.tune_rounded,
              color: const Color(0xFF0284C7),
              child: _grid([
                _field('vent_peep', 'PEEP / Pressure', hint: 'e.g. 5.5 cmH2O'),
                _field('vent_fio2', 'FiO2 (%)', hint: 'e.g. 30'),
                _field('vent_flow', 'Flow (L/min)', hint: 'e.g. 6.0'),
              ]),
            ),
            _subCard(
              title: 'Nursing Assessment & Care',
              icon: Icons.verified_user_outlined,
              color: const Color(0xFF16A34A),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Nasal septum status',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: MC.mutedOf(context),
                    ),
                  ),
                  const SizedBox(height: 6),
                  _chips(
                    'vent_septum',
                    const ['Intact, no redness', 'Mild erythema', 'Breakdown'],
                  ),
                  const SizedBox(height: 10),
                  _grid([
                    _field('vent_humidifier', 'Humidifier', hint: 'Active 37.0°C'),
                    _field('vent_spo2', 'SpO2 (%)', hint: 'e.g. 95%'),
                    _field('vent_total_rr', 'RR (bpm)', hint: 'e.g. 46'),
                  ]),
                ],
              ),
            ),
          ],
        );

      case 'Head Box':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _subCard(
              title: 'Head Box Settings',
              icon: Icons.all_inbox_outlined,
              color: const Color(0xFF0D9488),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _stepperField(
                    key: 'vent_flow',
                    label: 'Flow Rate',
                    unit: 'L/min',
                    step: 1.0,
                    min: 0,
                    max: 20,
                  ),
                  _field('vent_fio2', 'FiO2 / Target O2 (%)', hint: 'e.g. 35'),
                ],
              ),
            ),
            _subCard(
              title: 'Nursing Checks & Environment',
              icon: Icons.fact_check_outlined,
              color: const Color(0xFF16A34A),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _grid([
                    _field('vent_humidifier', 'Humidifier', hint: 'Connected & bubbling'),
                    _field('vent_spo2', 'SpO2 (%)', hint: 'e.g. 96%'),
                    _field('vent_total_rr', 'RR (bpm)', hint: 'e.g. 48'),
                  ]),
                  Text(
                    'Respiratory effort',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: MC.mutedOf(context),
                    ),
                  ),
                  const SizedBox(height: 6),
                  _chips(
                    'vent_effort',
                    const ['Comfortable', 'Mild retractions', 'Moderate / Severe'],
                  ),
                ],
              ),
            ),
          ],
        );

      case 'Nasal Cannula':
        // Strictly NO FiO2 field for Nasal Cannula per user instruction.
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _subCard(
              title: 'Low Flow Nasal Settings',
              icon: Icons.waves_rounded,
              color: const Color(0xFF059669),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _stepperField(
                    key: 'vent_flow',
                    label: 'Flow Rate',
                    unit: 'L/min',
                    step: 0.5,
                    min: 0,
                    max: 5,
                  ),
                  Text(
                    'Oxygen source',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: MC.mutedOf(context),
                    ),
                  ),
                  const SizedBox(height: 6),
                  _chips(
                    'vent_o2_source',
                    const ['100% O2', 'Micro-flowmeter', 'Blender'],
                  ),
                ],
              ),
            ),
            _subCard(
              title: 'Patient Assessment',
              icon: Icons.monitor_heart_outlined,
              color: const Color(0xFF16A34A),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Cannula placement',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: MC.mutedOf(context),
                    ),
                  ),
                  const SizedBox(height: 6),
                  _chips(
                    'vent_placement',
                    const ['Secure & patent', 'Adjusted', 'Needs re-taping'],
                  ),
                  const SizedBox(height: 10),
                  _grid([
                    _field('vent_spo2', 'SpO2 (%)', hint: 'e.g. 97%'),
                    _field('vent_total_rr', 'RR (bpm)', hint: 'e.g. 46'),
                  ]),
                  _chips(
                    'vent_effort',
                    const ['Clear chest rise', 'Mild retractions', 'Tachypnea'],
                  ),
                ],
              ),
            ),
          ],
        );

      case 'High Flow':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _subCard(
              title: 'High Flow (HFNC) Settings',
              icon: Icons.grain_rounded,
              color: const Color(0xFFD97706),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _stepperField(
                    key: 'vent_flow',
                    label: 'Flow Rate',
                    unit: 'L/min',
                    step: 0.5,
                    min: 0,
                    max: 15,
                  ),
                  _grid([
                    _field('vent_fio2', 'FiO2 (%)', hint: 'e.g. 30'),
                    _field('vent_interface_size', 'Prongs size', hint: 'e.g. S'),
                    _field('vent_humidifier', 'Humidifier', hint: '37.0°C'),
                  ]),
                ],
              ),
            ),
            _subCard(
              title: 'Patient Assessment',
              icon: Icons.monitor_heart_outlined,
              color: const Color(0xFF16A34A),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _grid([
                    _field('vent_spo2', 'SpO2 (%)', hint: 'e.g. 96%'),
                    _field('vent_total_rr', 'RR (bpm)', hint: 'e.g. 46'),
                  ]),
                  _chips(
                    'vent_effort',
                    const ['Comfortable', 'Mild retractions', 'Moderate / Severe'],
                  ),
                ],
              ),
            ),
          ],
        );

      case 'Incubator':
        // Strictly NO Incubator temperature field per user instruction.
        return _subCard(
          title: 'Incubator O2 Settings',
          icon: Icons.crib_outlined,
          color: const Color(0xFFE11D48),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _grid([
                _field('vent_fio2', 'FiO2 (%)', hint: 'e.g. 30'),
                _field('vent_spo2', 'SpO2 (%)', hint: 'e.g. 96%'),
                _field('vent_total_rr', 'RR (bpm)', hint: 'e.g. 46'),
              ]),
              _chips(
                'vent_effort',
                const ['Comfortable', 'Mild retractions', 'Tachypnea'],
              ),
            ],
          ),
        );

      case 'Room Air':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF16A34A).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: const Color(0xFF16A34A).withValues(alpha: 0.35),
                ),
              ),
              child: const Row(children: [
                Icon(Icons.check_circle_rounded,
                    color: Color(0xFF16A34A), size: 22),
                SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Patient breathing Room Air (FiO2 21%)',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                          color: Color(0xFF15803D),
                        ),
                      ),
                      Text(
                        'No oxygen or respiratory support required.',
                        style: TextStyle(fontSize: 12, color: Color(0xFF166534)),
                      ),
                    ],
                  ),
                ),
              ]),
            ),
            _subCard(
              title: 'Nursing Respiratory Assessment',
              icon: Icons.monitor_heart_outlined,
              color: const Color(0xFF16A34A),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _grid([
                    _field('vent_total_rr', 'RR (bpm)', hint: 'e.g. 44'),
                    _field('vent_spo2', 'SpO2 (%)', hint: 'e.g. 97%'),
                  ]),
                  Text(
                    'Respiratory effort',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: MC.mutedOf(context),
                    ),
                  ),
                  const SizedBox(height: 6),
                  _chips(
                    'vent_effort',
                    const ['Eupneic / Comfortable', 'Mild retractions', 'Tachypnea'],
                  ),
                  const SizedBox(height: 10),
                  _field(
                    'vent_weaning_note',
                    'Weaning note',
                    hint: 'e.g. Tolerating well since off support',
                  ),
                ],
              ),
            ),
          ],
        );

      default:
        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: MC.softAccentOf(context).withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: MC.borderOf(context)),
          ),
          child: Text(
            'Select the current respiratory support above to show its dynamic settings and nursing checks.',
            style: TextStyle(color: MC.mutedOf(context)),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final type = p.g('vent_type').trim();
    return SectionCard(
      title: 'Ventilation & Oxygen Support',
      trailing: type.isNotEmpty
          ? StatusChip(
              type,
              MC.accentOf(context),
              icon: Icons.air_rounded,
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _modeSelector(type),
          const SizedBox(height: 14),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: KeyedSubtree(
              key: ValueKey(type),
              child: _bodyForMode(type),
            ),
          ),
          _field('vent_notes', 'Additional respiratory notes', lines: 2),
        ],
      ),
    );
  }
}
