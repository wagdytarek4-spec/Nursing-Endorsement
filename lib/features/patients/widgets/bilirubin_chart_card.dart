import 'package:material_ui/material_ui.dart';
import '../../../core/clinical/clinical_calculators.dart';
import '../../../core/theme/medicus_theme.dart';
import '../../../models/patient.dart';
import 'patient_common.dart';

/// Calculated NICE CG98 phototherapy and exchange transfusion thresholds.
class NiceBilirubinThresholds {
  final int gaWeeks;
  final int ageHours;
  final double photoUmol;
  final double exchangeUmol;

  const NiceBilirubinThresholds({
    required this.gaWeeks,
    required this.ageHours,
    required this.photoUmol,
    required this.exchangeUmol,
  });

  double get photoMgDl => photoUmol / 17.1;
  double get exchangeMgDl => exchangeUmol / 17.1;

  String classifyMgDl(double tsbMgDl) {
    final umol = tsbMgDl * 17.1;
    if (umol >= exchangeUmol) return 'ABOVE EXCHANGE THRESHOLD';
    if (umol >= exchangeUmol - 35) return 'Near Exchange Threshold';
    if (umol >= photoUmol) return 'Above Phototherapy Threshold';
    if (umol >= photoUmol - 25) return 'Close to Phototherapy Line';
    return 'Below Phototherapy Line';
  }
}

/// Computes NICE CG98 thresholds for preterm (23–37 wk) and term (>=38 wk)
/// newborns across postnatal age 0–168 hours.
NiceBilirubinThresholds niceCg98Thresholds({
  required int gaWeeks,
  required int ageHours,
}) {
  final ga = gaWeeks.clamp(23, 42);
  final h = ageHours.clamp(0, 168);

  if (ga < 38) {
    final t = (h / 72.0).clamp(0.0, 1.0);
    final photo72 = (10.0 * ga - 100.0).clamp(130.0, 270.0);
    final exch72 = (10.0 * ga).clamp(230.0, 380.0);
    return NiceBilirubinThresholds(
      gaWeeks: ga,
      ageHours: h,
      photoUmol: 40.0 + (photo72 - 40.0) * t,
      exchangeUmol: 80.0 + (exch72 - 80.0) * t,
    );
  }

  // Term (>= 38 wk) NICE CG98 consensus linear segments
  double interp(List<(double, double)> pts, double x) {
    if (x <= pts.first.$1) return pts.first.$2;
    for (var i = 1; i < pts.length; i++) {
      final (x0, y0) = pts[i - 1];
      final (x1, y1) = pts[i];
      if (x <= x1) {
        final f = (x - x0) / (x1 - x0);
        return y0 + (y1 - y0) * f;
      }
    }
    return pts.last.$2;
  }

  const photoPts = <(double, double)>[
    (0, 100),
    (24, 200),
    (48, 250),
    (72, 300),
    (96, 350),
    (168, 350),
  ];
  const exchPts = <(double, double)>[
    (0, 100),
    (24, 300),
    (48, 350),
    (72, 400),
    (96, 450),
    (168, 450),
  ];
  return NiceBilirubinThresholds(
    gaWeeks: ga,
    ageHours: h,
    photoUmol: interp(photoPts, h.toDouble()),
    exchangeUmol: interp(exchPts, h.toDouble()),
  );
}

/// Interactive NICE CG98 Bilirubin / Phototherapy Chart widget pulling GA,
/// postnatal age in hours, and latest TSB directly from [patient].
class BilirubinChartCard extends StatefulWidget {
  final Patient patient;

  const BilirubinChartCard({super.key, required this.patient});

  @override
  State<BilirubinChartCard> createState() => _BilirubinChartCardState();
}

class _BilirubinChartCardState extends State<BilirubinChartCard> {
  bool _useMgDl = true;
  late final TextEditingController _gaCtrl;
  late final TextEditingController _ageHrCtrl;
  late final TextEditingController _tsbCtrl;

  Patient get p => widget.patient;

  @override
  void initState() {
    super.initState();
    final ga = GestationalAge.parse(p.g('ga'));
    final gaWk = ga?.weeks ?? 34;

    int ageHours = 48;
    final birth = parsePatientDate(p.g('birth_date'));
    if (birth != null) {
      ageHours = DateTime.now().difference(birth).inHours.clamp(0, 168);
    } else {
      final ageStr = p.g('age').toLowerCase();
      final dMatch = RegExp(r'(\d+)\s*d').firstMatch(ageStr);
      final hMatch = RegExp(r'(\d+)\s*h').firstMatch(ageStr);
      if (dMatch != null || hMatch != null) {
        final d = int.tryParse(dMatch?.group(1) ?? '0') ?? 0;
        final h = int.tryParse(hMatch?.group(1) ?? '0') ?? 0;
        ageHours = (d * 24 + h).clamp(0, 168);
      }
    }

    String tsbInitial = p.g('photo_tsb').trim();
    if (tsbInitial.isEmpty) {
      for (final line in p.lines('labs').reversed) {
        final parts = line.split('|');
        if (parts.length >= 2 &&
            parts[0].trim().toLowerCase().contains('tsb')) {
          tsbInitial = parts[1].trim();
          break;
        }
      }
    }

    _gaCtrl = TextEditingController(text: '$gaWk');
    _ageHrCtrl = TextEditingController(text: '$ageHours');
    _tsbCtrl = TextEditingController(text: tsbInitial);
  }

  @override
  void dispose() {
    _gaCtrl.dispose();
    _ageHrCtrl.dispose();
    _tsbCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gaWeeks = (int.tryParse(_gaCtrl.text.trim()) ?? 34).clamp(23, 42);
    final ageHours = (int.tryParse(_ageHrCtrl.text.trim()) ?? 48).clamp(0, 168);
    final rawTsb = double.tryParse(
        _tsbCtrl.text.trim().replaceAll(RegExp(r'[^0-9.]'), ''));
    final tsbMgDl = rawTsb == null
        ? null
        : (_useMgDl ? rawTsb : rawTsb / 17.1);

    final th = niceCg98Thresholds(gaWeeks: gaWeeks, ageHours: ageHours);
    final photoDisplay = _useMgDl
        ? '${th.photoMgDl.toStringAsFixed(1)} mg/dL'
        : '${th.photoUmol.round()} µmol/L';
    final exchDisplay = _useMgDl
        ? '${th.exchangeMgDl.toStringAsFixed(1)} mg/dL'
        : '${th.exchangeUmol.round()} µmol/L';

    final status = tsbMgDl != null ? th.classifyMgDl(tsbMgDl) : null;
    final statusColor = status == null
        ? MC.mutedOf(context)
        : status.contains('EXCHANGE')
            ? const Color(0xFFDC2626)
            : status.contains('Near')
                ? const Color(0xFFE11D48)
                : status.contains('Above')
                    ? const Color(0xFFD97706)
                    : status.contains('Close')
                        ? const Color(0xFF0284C7)
                        : const Color(0xFF16A34A);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: MC.isDark(context)
            ? const Color(0xFF0F1F2E)
            : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: MC.borderOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.show_chart_rounded,
                size: 18, color: Color(0xFF0284C7)),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'NICE CG98 Bilirubin Chart',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: MC.headingOf(context),
                ),
              ),
            ),
            ChoiceChip(
              label: const Text('mg/dL', style: TextStyle(fontSize: 11)),
              visualDensity: VisualDensity.compact,
              selected: _useMgDl,
              onSelected: (_) => setState(() => _useMgDl = true),
            ),
            const SizedBox(width: 4),
            ChoiceChip(
              label: const Text('µmol/L', style: TextStyle(fontSize: 11)),
              visualDensity: VisualDensity.compact,
              selected: !_useMgDl,
              onSelected: (_) => setState(() => _useMgDl = false),
            ),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _gaCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'GA (wk)',
                  isDense: true,
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _ageHrCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Age (hrs)',
                  isDense: true,
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _tsbCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: _useMgDl ? 'TSB (mg/dL)' : 'TSB (µmol/L)',
                  isDense: true,
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ]),
          const SizedBox(height: 10),
          SizedBox(
            height: 195,
            width: double.infinity,
            child: CustomPaint(
              painter: _NiceBilirubinPainter(
                gaWeeks: gaWeeks,
                ageHours: ageHours,
                tsbUmol: tsbMgDl != null ? tsbMgDl * 17.1 : null,
                useMgDl: _useMgDl,
                labelColor: MC.textOf(context),
                mutedColor: MC.mutedOf(context),
                gridColor: MC.borderOf(context),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 6, children: [
            StatusChip(
              'Photo line: $photoDisplay',
              const Color(0xFF0284C7),
              icon: Icons.wb_sunny_outlined,
            ),
            StatusChip(
              'Exchange line: $exchDisplay',
              const Color(0xFFDC2626),
              icon: Icons.bloodtype_outlined,
            ),
            if (status != null) StatusChip(status, statusColor),
          ]),
          const SizedBox(height: 6),
          Text(
            'Educational approximation of NICE CG98 curves. Always confirm clinical decisions against your official unit chart.',
            style: TextStyle(fontSize: 10, color: MC.mutedOf(context)),
          ),
        ],
      ),
    );
  }
}

class _NiceBilirubinPainter extends CustomPainter {
  final int gaWeeks;
  final int ageHours;
  final double? tsbUmol;
  final bool useMgDl;
  final Color labelColor;
  final Color mutedColor;
  final Color gridColor;

  _NiceBilirubinPainter({
    required this.gaWeeks,
    required this.ageHours,
    required this.tsbUmol,
    required this.useMgDl,
    required this.labelColor,
    required this.mutedColor,
    required this.gridColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 36.0;
    const rightPad = 14.0;
    const topPad = 14.0;
    const bottomPad = 24.0;
    final cw = size.width - leftPad - rightPad;
    final ch = size.height - topPad - bottomPad;
    const maxH = 120.0;
    const maxUmol = 480.0;

    Offset pt(double h, double umol) {
      final x = leftPad + (h.clamp(0, maxH) / maxH) * cw;
      final y = topPad + ch - (umol.clamp(0, maxUmol) / maxUmol) * ch;
      return Offset(x, y);
    }

    final gridPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.7)
      ..strokeWidth = 0.8;

    // Horizontal Y-axis grid & labels
    final yTicks = useMgDl ? [0, 5, 10, 15, 20, 25] : [0, 100, 200, 300, 400];
    for (final v in yTicks) {
      final umol = useMgDl ? v * 17.1 : v.toDouble();
      if (umol > maxUmol) continue;
      final y = pt(0, umol).dy;
      canvas.drawLine(Offset(leftPad, y), Offset(leftPad + cw, y), gridPaint);
      final tp = TextPainter(
        text: TextSpan(
          text: '$v',
          style: TextStyle(fontSize: 9, color: mutedColor),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(leftPad - tp.width - 5, y - tp.height / 2));
    }

    // Vertical X-axis hours ticks (0, 24, 48, 72, 96, 120h)
    for (var h = 0; h <= 120; h += 24) {
      final x = pt(h.toDouble(), 0).dx;
      canvas.drawLine(Offset(x, topPad), Offset(x, topPad + ch), gridPaint);
      final tp = TextPainter(
        text: TextSpan(
          text: '${h}h',
          style: TextStyle(fontSize: 9, color: mutedColor),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x - tp.width / 2, topPad + ch + 5));
    }

    // Build Phototherapy & Exchange curves
    final photoPath = Path();
    final exchPath = Path();
    for (var h = 0; h <= 120; h += 6) {
      final th = niceCg98Thresholds(gaWeeks: gaWeeks, ageHours: h);
      final pp = pt(h.toDouble(), th.photoUmol);
      final ep = pt(h.toDouble(), th.exchangeUmol);
      if (h == 0) {
        photoPath.moveTo(pp.dx, pp.dy);
        exchPath.moveTo(ep.dx, ep.dy);
      } else {
        photoPath.lineTo(pp.dx, pp.dy);
        exchPath.lineTo(ep.dx, ep.dy);
      }
    }

    canvas.drawPath(
      photoPath,
      Paint()
        ..color = const Color(0xFF0284C7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );
    canvas.drawPath(
      exchPath,
      Paint()
        ..color = const Color(0xFFDC2626)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );

    // Baby's actual plotted TSB dot
    if (tsbUmol != null) {
      final babyPt = pt(ageHours.toDouble(), tsbUmol!);
      final thNow = niceCg98Thresholds(gaWeeks: gaWeeks, ageHours: ageHours);
      final dotColor = tsbUmol! >= thNow.exchangeUmol
          ? const Color(0xFFDC2626)
          : tsbUmol! >= thNow.photoUmol
              ? const Color(0xFFD97706)
              : const Color(0xFF16A34A);

      canvas.drawCircle(babyPt, 8.5, Paint()..color = dotColor.withValues(alpha: 0.25));
      canvas.drawCircle(babyPt, 5.5, Paint()..color = Colors.white);
      canvas.drawCircle(babyPt, 3.8, Paint()..color = dotColor);

      final labelVal = useMgDl
          ? (tsbUmol! / 17.1).toStringAsFixed(1)
          : '${tsbUmol!.round()}';
      final tp = TextPainter(
        text: TextSpan(
          text: 'TSB $labelVal',
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w800,
            color: labelColor,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final tx = (babyPt.dx - tp.width / 2).clamp(leftPad, size.width - tp.width - 2);
      final ty = (babyPt.dy - tp.height - 9).clamp(0.0, topPad + ch - tp.height);
      tp.paint(canvas, Offset(tx, ty));
    }
  }

  @override
  bool shouldRepaint(covariant _NiceBilirubinPainter oldDelegate) => true;
}
