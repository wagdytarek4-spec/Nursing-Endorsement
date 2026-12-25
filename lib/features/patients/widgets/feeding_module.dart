import 'package:material_ui/material_ui.dart';
import '../../../core/clinical/clinical_calculators.dart';
import '../../../core/theme/medicus_theme.dart';
import '../../../models/patient.dart';
import '../../../state/patient_store.dart';
import 'patient_common.dart';

/// Polished Feeding Plan & Feeding Advancement Plan module with categorized
/// milk types, live mL/kg/day calculator, tube verification, tolerance checks,
/// and escalation hold rules. TPN remains managed under Medications -> Fluids & TPN.
class FeedingModule extends StatefulWidget {
  final Patient patient;
  final bool readOnly;

  const FeedingModule({
    super.key,
    required this.patient,
    this.readOnly = false,
  });

  @override
  State<FeedingModule> createState() => _FeedingModuleState();
}

class _FeedingModuleState extends State<FeedingModule> {
  static const _routes = [
    ('NPO', 'NPO (Nil Per Os)', Icons.block_rounded, Color(0xFFDC2626)),
    ('Oral feeding', 'Oral Feeding', Icons.baby_changing_station_rounded, Color(0xFF0284C7)),
    ('Ryle tube', 'Ryle Tube (NG)', Icons.cable_rounded, Color(0xFF0D9488)),
    ('Gastric tube', 'Gastric Tube (OG)', Icons.medication_liquid_outlined, Color(0xFF7C3AED)),
  ];

  static const _milkCategories = [
    (
      'Breast Milk',
      [
        'EBM',
        'Fortified EBM (HMF)',
        'Donor Milk (DBM)',
      ],
    ),
    (
      'Preterm Formulas (NICU)',
      [
        'Pre Nan',
        'Pre S-26',
        'Bebelac Premature',
        'Aptamil Premature',
      ],
    ),
    (
      'Specialized / Therapeutic',
      [
        'LF (Lactose-Free)',
        'HA (Hypoallergenic)',
        'Pepti-Junior',
        'Neocate',
      ],
    ),
    (
      'Standard Formulas',
      [
        'Nan 1',
        'Aptamil 1',
        'Bebelac 1',
        'Hero Baby',
        'S-26 Gold',
      ],
    ),
  ];

  static const _intervals = ['q2h', 'q3h', 'q4h', 'q6h', 'Continuous'];
  static const _methods = ['Gravity / Syringe', 'Bolus', 'Infusion Pump'];
  static const _residuals = [
    'None / Minimal (<1 mL)',
    'Moderate',
    'Large / Bilious',
    'Checked & tolerated',
  ];
  static const _holdRules = [
    'Gastric residual > 50% of feed volume',
    'Abdominal distension / discoloration',
    'Bilious / vomiting',
    'Apnea or Bradycardia episode',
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
    _setImmediate(key, list.join(', '));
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

  double? _parseNumber(String raw) {
    final m = RegExp(r'([0-9]+(?:\.[0-9]+)?)').firstMatch(raw);
    return m != null ? double.tryParse(m.group(1)!) : null;
  }

  int? _feedsPerDay(String freq) {
    final f = freq.trim().toLowerCase();
    if (f.contains('q2h') || f.contains('2 hour')) return 12;
    if (f.contains('q3h') || f.contains('3 hour')) return 8;
    if (f.contains('q4h') || f.contains('4 hour')) return 6;
    if (f.contains('q6h') || f.contains('6 hour')) return 4;
    if (f.contains('continuous')) return 24;
    return null;
  }

  void _adjustFeedAmount(double delta) {
    final current = _parseNumber(p.g('feed_amount')) ?? 0;
    final next = (current + delta).clamp(0, 200);
    final str = next == next.roundToDouble()
        ? '${next.toInt()} ml'
        : '${next.toStringAsFixed(1)} ml';
    _setImmediate('feed_amount', str);
  }

  void _adjustStep(double delta) {
    final current = _parseNumber(p.g('feed_plan_step')) ?? 0;
    final next = (current + delta).clamp(0, 30);
    final str = next == next.roundToDouble()
        ? '+${next.toInt()} ml'
        : '+${next.toStringAsFixed(1)} ml';
    _setImmediate('feed_plan_step', str);
  }

  Widget _routeGrid() {
    final current = p.g('feed_route').trim();
    return LayoutBuilder(builder: (context, constraints) {
      const gap = 8.0;
      final w = (constraints.maxWidth - gap) / 2;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final (value, label, icon, color) in _routes)
            SizedBox(
              width: w,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: readOnly ? null : () => _setImmediate('feed_route', value),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  decoration: BoxDecoration(
                    color: current == value
                        ? color.withValues(
                            alpha: MC.isDark(context) ? 0.25 : 0.14)
                        : MC.surfaceOf(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: current == value ? color : MC.borderOf(context),
                      width: current == value ? 1.9 : 1.0,
                    ),
                  ),
                  child: Row(children: [
                    Icon(
                      current == value ? Icons.check_circle_rounded : icon,
                      size: 18,
                      color: color,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: current == value
                              ? FontWeight.w800
                              : FontWeight.w600,
                          color: current == value ? color : MC.textOf(context),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
        ],
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final route = p.g('feed_route').trim();
    final isTube = route == 'Ryle tube' || route == 'Gastric tube';
    final amountVal = _parseNumber(p.g('feed_amount'));
    final feedsDay = _feedsPerDay(p.g('feed_freq'));
    final weightKg = parseWeightKg(p.g('weight'));

    String? calcSummary;
    if (amountVal != null && feedsDay != null && amountVal > 0) {
      final totalMl = amountVal * feedsDay;
      if (weightKg != null && weightKg > 0) {
        final perKg = totalMl / weightKg;
        calcSummary =
            'Calculated: ${amountVal.round()} mL ${p.g('feed_freq')} = ${totalMl.round()} mL/day (~${perKg.toStringAsFixed(1)} mL/kg/day based on ${(weightKg * 1000).round()} g)';
      } else {
        calcSummary =
            'Calculated: ${amountVal.round()} mL ${p.g('feed_freq')} = ${totalMl.round()} mL/day';
      }
    }

    final activeHoldRules = p
        .g('feed_hold_rules')
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Feeding Status / Route
        SectionCard(
          title: 'Feeding Status / Route (طريقة التغذية)',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _routeGrid(),
              if (isTube) ...[
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                    child: _field('feed_tube_size', 'Tube Size', hint: 'e.g. 5Fr'),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _field('feed_tube_depth', 'Insertion Depth',
                        hint: 'e.g. 14 cm'),
                  ),
                ]),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: p.g('feed_placement_verified') == 'true',
                  onChanged: readOnly
                      ? null
                      : (v) => _setImmediate(
                            'feed_placement_verified',
                            (v ?? false) ? 'true' : 'false',
                          ),
                  title: const Text(
                    'Placement verified before feed ✓',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2. Categorized Milk Type
        SectionCard(
          title: 'Milk Type (نوع اللبن)',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _field(
                'feed_milk',
                'Selected milk / custom type',
                hint: 'Breast milk / Pre Nan / Formula / ...',
              ),
              if (!readOnly)
                for (final (catTitle, items) in _milkCategories) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 4),
                    child: Text(
                      catTitle,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: MC.mutedOf(context),
                      ),
                    ),
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 5,
                    children: [
                      for (final m in items)
                        ChoiceChip(
                          label: Text(m, style: const TextStyle(fontSize: 11.5)),
                          selected: p.g('feed_milk').trim() == m,
                          selectedColor:
                              MC.accentOf(context).withValues(alpha: 0.16),
                          onSelected: (_) => _setImmediate('feed_milk', m),
                        ),
                    ],
                  ),
                ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 3. Quantity, Method, Interval & Live mL/kg/day calculator
        SectionCard(
          title: 'Quantity & Schedule (الكمية والتكرار)',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(
                  child: _field('feed_amount', 'Volume per feed (mL)',
                      hint: 'e.g. 15 ml'),
                ),
                if (!readOnly) ...[
                  const SizedBox(width: 6),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(children: [
                      IconButton.filledTonal(
                        tooltip: 'Decrease 1 mL',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _adjustFeedAmount(-1),
                        icon: const Icon(Icons.remove, size: 18),
                      ),
                      const SizedBox(width: 4),
                      IconButton.filledTonal(
                        tooltip: 'Increase 1 mL',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _adjustFeedAmount(1),
                        icon: const Icon(Icons.add, size: 18),
                      ),
                    ]),
                  ),
                ],
              ]),
              if (calcSummary != null)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 10),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: MC.softAccentOf(context),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    calcSummary,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: MC.headingOf(context),
                    ),
                  ),
                ),
              Text(
                'Feeding method',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: MC.mutedOf(context),
                ),
              ),
              const SizedBox(height: 5),
              Wrap(spacing: 6, runSpacing: 5, children: [
                for (final meth in _methods)
                  ChoiceChip(
                    label: Text(meth, style: const TextStyle(fontSize: 11.5)),
                    selected: p.g('feed_method').trim() == meth,
                    selectedColor: MC.accentOf(context).withValues(alpha: 0.16),
                    onSelected: readOnly
                        ? null
                        : (_) => _setImmediate('feed_method', meth),
                  ),
              ]),
              const SizedBox(height: 10),
              Text(
                'Interval (التكرار)',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: MC.mutedOf(context),
                ),
              ),
              const SizedBox(height: 5),
              Wrap(spacing: 6, runSpacing: 5, children: [
                for (final f in _intervals)
                  ChoiceChip(
                    label: Text(f, style: const TextStyle(fontSize: 11.5)),
                    selected: p.g('feed_freq').trim() == f,
                    selectedColor: MC.accentOf(context).withValues(alpha: 0.16),
                    onSelected:
                        readOnly ? null : (_) => _setImmediate('feed_freq', f),
                  ),
              ]),
              if (feedsDay != null) ...[
                const SizedBox(height: 4),
                Text(
                  '$feedsDay feeds/day',
                  style: TextStyle(fontSize: 11, color: MC.mutedOf(context)),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 4. Gastric Residual & Tolerance + Notes
        SectionCard(
          title: 'Gastric Residual & Notes (ملاحظات التغذية)',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(spacing: 6, runSpacing: 5, children: [
                for (final r in _residuals)
                  ChoiceChip(
                    label: Text(r, style: const TextStyle(fontSize: 11.5)),
                    selected: p.g('feed_residual').trim() == r,
                    selectedColor: MC.accentOf(context).withValues(alpha: 0.16),
                    onSelected: readOnly
                        ? null
                        : (_) => _setImmediate('feed_residual', r),
                  ),
              ]),
              const SizedBox(height: 10),
              if (!readOnly) ...[
                Wrap(spacing: 6, runSpacing: 5, children: [
                  for (final tag in const [
                    'Feeding Tolerated',
                    'No Distension',
                    'No Emesis',
                  ])
                    ActionChip(
                      label: Text(tag, style: const TextStyle(fontSize: 11)),
                      onPressed: () {
                        final cur = p.g('feed_notes').trim();
                        final next = cur.isEmpty
                            ? tag
                            : cur.contains(tag)
                                ? cur
                                : '$cur · $tag';
                        _setImmediate('feed_notes', next);
                      },
                    ),
                ]),
                const SizedBox(height: 8),
              ],
              _field(
                'feed_notes',
                'Feeding clinical notes',
                hint: 'e.g. Tolerated well with minimal residual...',
                lines: 2,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 5. Feeding Advancement Plan
        SectionCard(
          title: 'Feeding Advancement Plan (خطة زيادة الرضاعة)',
          trailing: const StatusChip(
            'Escalation',
            Color(0xFFEA580C),
            icon: Icons.trending_up_rounded,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(
                  child: _field(
                    'feed_plan_step',
                    'Increase by (volume)',
                    hint: 'e.g. +2 ml per step',
                  ),
                ),
                if (!readOnly) ...[
                  const SizedBox(width: 6),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(children: [
                      IconButton.filledTonal(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _adjustStep(-1),
                        icon: const Icon(Icons.remove, size: 18),
                      ),
                      const SizedBox(width: 4),
                      IconButton.filledTonal(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _adjustStep(1),
                        icon: const Icon(Icons.add, size: 18),
                      ),
                    ]),
                  ),
                ],
              ]),
              if (!readOnly) ...[
                Wrap(spacing: 6, runSpacing: 4, children: [
                  for (final s in const [
                    '+1 ml',
                    '+2 ml',
                    '+3 ml',
                    '+5 ml',
                    '+10 ml',
                  ])
                    ChoiceChip(
                      label: Text(s, style: const TextStyle(fontSize: 11.5)),
                      selected: p.g('feed_plan_step').trim() == s,
                      selectedColor:
                          const Color(0xFFEA580C).withValues(alpha: 0.16),
                      onSelected: (_) => _setImmediate('feed_plan_step', s),
                    ),
                ]),
                const SizedBox(height: 10),
              ],
              _field(
                'feed_plan_every',
                'Frequency / Advancement Interval',
                hint: 'e.g. Every feed / Every 2 feeds / Daily',
              ),
              if (!readOnly) ...[
                Wrap(spacing: 6, runSpacing: 4, children: [
                  for (final e in const [
                    'Every feed',
                    'Every 2 feeds',
                    'q12h',
                    'Daily (q24h)',
                  ])
                    ChoiceChip(
                      label: Text(e, style: const TextStyle(fontSize: 11.5)),
                      selected: p.g('feed_plan_every').trim() == e,
                      selectedColor:
                          const Color(0xFFEA580C).withValues(alpha: 0.16),
                      onSelected: (_) => _setImmediate('feed_plan_every', e),
                    ),
                ]),
                const SizedBox(height: 10),
              ],
              _field(
                'feed_plan_target',
                'Target Volume / Goal (الحجم المستهدف)',
                hint: 'e.g. 22 mL/feed (150 mL/kg/day)',
              ),
              Text(
                'Hold Rules & Plan Criteria (شروط إيقاف / تأجيل الرضاعة)',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: MC.mutedOf(context),
                ),
              ),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 5, children: [
                for (final rule in _holdRules)
                  FilterChip(
                    label: Text(rule, style: const TextStyle(fontSize: 11.5)),
                    selected: activeHoldRules.contains(rule),
                    selectedColor:
                        const Color(0xFFD97706).withValues(alpha: 0.16),
                    checkmarkColor: const Color(0xFFD97706),
                    onSelected: readOnly
                        ? null
                        : (_) => _toggleMulti('feed_hold_rules', rule),
                  ),
              ]),
              const SizedBox(height: 10),
              _field(
                'feed_plan_notes',
                'Additional hold / escalation criteria',
                hint: 'e.g. Hold feed & notify consultant if bilious...',
                lines: 2,
              ),
              const SizedBox(height: 4),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: MC.softAccentOf(context).withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(children: [
                  Icon(Icons.lightbulb_outline,
                      size: 16, color: MC.accentOf(context)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Note: TPN (Total Parenteral Nutrition) is managed under Medications → Fluids & TPN.',
                      style: TextStyle(
                        fontSize: 11.2,
                        color: MC.headingOf(context),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ]),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
