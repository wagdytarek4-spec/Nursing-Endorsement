import '../../models/patient.dart';

enum ClinicalSeverity {
  normal,
  low,
  high,
  criticalLow,
  criticalHigh,
  unknown;

  bool get isCritical =>
      this == ClinicalSeverity.criticalLow ||
      this == ClinicalSeverity.criticalHigh;

  bool get isAbnormal =>
      this != ClinicalSeverity.normal && this != ClinicalSeverity.unknown;

  String get shortLabel => switch (this) {
        ClinicalSeverity.criticalLow => 'CRIT LOW',
        ClinicalSeverity.criticalHigh => 'CRIT HIGH',
        ClinicalSeverity.low => 'LOW',
        ClinicalSeverity.high => 'HIGH',
        ClinicalSeverity.normal => 'OK',
        ClinicalSeverity.unknown => '',
      };
}

class ClinicalFlag {
  final String parameter;
  final String rawValue;
  final ClinicalSeverity severity;
  final String referenceHint;

  const ClinicalFlag({
    required this.parameter,
    required this.rawValue,
    required this.severity,
    required this.referenceHint,
  });

  String get displayText => '$parameter $rawValue (${severity.shortLabel})';
}

class _LabThreshold {
  final double? critLow;
  final double? low;
  final double? high;
  final double? critHigh;
  final String unitHint;

  const _LabThreshold({
    this.critLow,
    this.low,
    this.high,
    this.critHigh,
    required this.unitHint,
  });

  ClinicalSeverity evaluate(double v) {
    if (critLow != null && v < critLow!) return ClinicalSeverity.criticalLow;
    if (critHigh != null && v > critHigh!) return ClinicalSeverity.criticalHigh;
    if (low != null && v < low!) return ClinicalSeverity.low;
    if (high != null && v > high!) return ClinicalSeverity.high;
    return ClinicalSeverity.normal;
  }
}

/// Reference screening ranges for common NICU / pediatric ICU labs.
/// Intended as visual decision-support prompts — always interpret alongside
/// postnatal age, gestational age, and institutional laboratory ranges.
const Map<String, _LabThreshold> _labThresholds = {
  'hb': _LabThreshold(critLow: 8.0, low: 11.0, high: 19.0, critHigh: 22.0, unitHint: '11–19 g/dL'),
  'hgb': _LabThreshold(critLow: 8.0, low: 11.0, high: 19.0, critHigh: 22.0, unitHint: '11–19 g/dL'),
  'hct': _LabThreshold(critLow: 24.0, low: 33.0, high: 60.0, critHigh: 65.0, unitHint: '33–60%'),
  'plt': _LabThreshold(critLow: 50.0, low: 150.0, high: 450.0, critHigh: 1000.0, unitHint: '150–450 ×10³/µL'),
  'platelets': _LabThreshold(critLow: 50.0, low: 150.0, high: 450.0, critHigh: 1000.0, unitHint: '150–450 ×10³/µL'),
  'tlc': _LabThreshold(critLow: 3.0, low: 5.0, high: 20.0, critHigh: 30.0, unitHint: '5–20 ×10³/µL'),
  'wbc': _LabThreshold(critLow: 3.0, low: 5.0, high: 20.0, critHigh: 30.0, unitHint: '5–20 ×10³/µL'),
  'crp': _LabThreshold(high: 10.0, critHigh: 50.0, unitHint: '<10 mg/L'),
  'procal': _LabThreshold(high: 0.5, critHigh: 2.0, unitHint: '<0.5 ng/mL'),
  'pct': _LabThreshold(high: 0.5, critHigh: 2.0, unitHint: '<0.5 ng/mL'),
  'na': _LabThreshold(critLow: 125.0, low: 135.0, high: 145.0, critHigh: 155.0, unitHint: '135–145 mmol/L'),
  'sodium': _LabThreshold(critLow: 125.0, low: 135.0, high: 145.0, critHigh: 155.0, unitHint: '135–145 mmol/L'),
  'k': _LabThreshold(critLow: 2.8, low: 3.5, high: 5.5, critHigh: 6.5, unitHint: '3.5–5.5 mmol/L'),
  'potassium': _LabThreshold(critLow: 2.8, low: 3.5, high: 5.5, critHigh: 6.5, unitHint: '3.5–5.5 mmol/L'),
  'mg': _LabThreshold(critLow: 1.2, low: 1.6, high: 2.6, critHigh: 4.0, unitHint: '1.6–2.6 mg/dL'),
  'creat': _LabThreshold(high: 1.0, critHigh: 1.8, unitHint: '<1.0 mg/dL'),
  'creatinine': _LabThreshold(high: 1.0, critHigh: 1.8, unitHint: '<1.0 mg/dL'),
  'tsb': _LabThreshold(high: 12.0, critHigh: 18.0, unitHint: '<12 mg/dL'),
  'bilirubin': _LabThreshold(high: 12.0, critHigh: 18.0, unitHint: '<12 mg/dL'),
  'albumin': _LabThreshold(critLow: 2.0, low: 3.0, high: 5.0, unitHint: '3.0–5.0 g/dL'),
  'rbs': _LabThreshold(critLow: 45.0, low: 60.0, high: 150.0, critHigh: 250.0, unitHint: '60–150 mg/dL'),
  'glucose': _LabThreshold(critLow: 45.0, low: 60.0, high: 150.0, critHigh: 250.0, unitHint: '60–150 mg/dL'),
  'inr': _LabThreshold(high: 1.4, critHigh: 2.5, unitHint: '≤1.4'),
};

const _totalCaThreshold = _LabThreshold(
  critLow: 7.0,
  low: 8.5,
  high: 10.5,
  critHigh: 12.0,
  unitHint: '8.5–10.5 mg/dL',
);

const _ionizedCaThreshold = _LabThreshold(
  critLow: 0.9,
  low: 1.1,
  high: 1.35,
  critHigh: 1.6,
  unitHint: '1.1–1.35 mmol/L',
);

double? _extractFirstNumber(String raw) {
  final match = RegExp(r'-?\d+(?:\.\d+)?').firstMatch(raw);
  if (match == null) return null;
  return double.tryParse(match.group(0)!);
}

/// Evaluates a single lab entry (`testName`, `rawValue`) against screening thresholds.
ClinicalFlag? evaluateLabValue(String testName, String rawValue) {
  final key = testName.trim().toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
  final numVal = _extractFirstNumber(rawValue);
  if (key.isEmpty || numVal == null) return null;

  // Special handling for Calcium (auto-detect ionized mmol/L vs total mg/dL).
  if (key == 'ca' || key == 'calcium' || key == 'ica') {
    final t = (key == 'ica' || numVal <= 2.5)
        ? _ionizedCaThreshold
        : _totalCaThreshold;
    return ClinicalFlag(
      parameter: testName.trim(),
      rawValue: rawValue.trim(),
      severity: t.evaluate(numVal),
      referenceHint: t.unitHint,
    );
  }

  // Handle platelets written in raw count (e.g. 45000 -> 45 ×10³/µL).
  if ((key == 'plt' || key == 'platelets') && numVal > 2000) {
    final scaled = numVal / 1000.0;
    final t = _labThresholds['plt']!;
    return ClinicalFlag(
      parameter: testName.trim(),
      rawValue: rawValue.trim(),
      severity: t.evaluate(scaled),
      referenceHint: t.unitHint,
    );
  }

  // Handle WBC/TLC written in raw count (e.g. 18000 -> 18 ×10³/µL).
  if ((key == 'tlc' || key == 'wbc') && numVal > 200) {
    final scaled = numVal / 1000.0;
    final t = _labThresholds['tlc']!;
    return ClinicalFlag(
      parameter: testName.trim(),
      rawValue: rawValue.trim(),
      severity: t.evaluate(scaled),
      referenceHint: t.unitHint,
    );
  }

  final threshold = _labThresholds[key];
  if (threshold == null) return null;

  return ClinicalFlag(
    parameter: testName.trim(),
    rawValue: rawValue.trim(),
    severity: threshold.evaluate(numVal),
    referenceHint: threshold.unitHint,
  );
}

/// Parses free-text blood gas strings (ABG/VBG/CBG) and flags abnormal values.
///
/// Examples:
/// - `"pH 7.21, pCO2 62, HCO3 20, Lac 4.2, SpO2 87%"`
/// - `"ph:7.48 co2:28 hco3:22"`
List<ClinicalFlag> evaluateBloodGas(String rawGas) {
  final text = rawGas.trim();
  if (text.isEmpty) return const [];

  final flags = <ClinicalFlag>[];

  void check(
    String label,
    RegExp pattern,
    _LabThreshold threshold,
  ) {
    final m = pattern.firstMatch(text);
    if (m == null) return;
    final raw = m.group(1)!;
    final val = double.tryParse(raw);
    if (val == null) return;
    final sev = threshold.evaluate(val);
    if (sev.isAbnormal) {
      flags.add(ClinicalFlag(
        parameter: label,
        rawValue: raw,
        severity: sev,
        referenceHint: threshold.unitHint,
      ));
    }
  }

  check(
    'pH',
    RegExp(r'\bph\s*[:=]?\s*(\d(?:\.\d+)?)', caseSensitive: false),
    const _LabThreshold(
      critLow: 7.20,
      low: 7.35,
      high: 7.45,
      critHigh: 7.55,
      unitHint: '7.35–7.45',
    ),
  );
  check(
    'pCO2',
    RegExp(r'\bp?co2\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
    const _LabThreshold(
      critLow: 25.0,
      low: 35.0,
      high: 45.0,
      critHigh: 60.0,
      unitHint: '35–45 mmHg',
    ),
  );
  check(
    'HCO3',
    RegExp(r'\bhco3\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
    const _LabThreshold(
      critLow: 15.0,
      low: 22.0,
      high: 26.0,
      critHigh: 32.0,
      unitHint: '22–26 mEq/L',
    ),
  );
  check(
    'Lactate',
    RegExp(r'\blac(?:tate)?\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
    const _LabThreshold(high: 2.0, critHigh: 4.0, unitHint: '<2.0 mmol/L'),
  );
  check(
    'SpO2',
    RegExp(r'\bs[pa]o2\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
    const _LabThreshold(critLow: 88.0, low: 92.0, unitHint: '≥92%'),
  );

  return flags;
}

/// Returns all abnormal flags from a patient's latest labs and blood gas.
List<ClinicalFlag> patientClinicalAlerts(Patient patient) {
  final alerts = <ClinicalFlag>[];

  // Check latest date's labs (or all if undated)
  final labLines = patient.lines('labs');
  var activeLines = labLines;
  if (labLines.isNotEmpty) {
    final dated = labLines
        .where((line) =>
            line.split('|').length > 2 && line.split('|')[2].trim().isNotEmpty)
        .toList();
    if (dated.isNotEmpty) {
      dated.sort((a, b) => a.split('|')[2].compareTo(b.split('|')[2]));
      final latestDate = dated.last.split('|')[2].trim();
      activeLines = labLines
          .where((line) =>
              line.split('|').length <= 2 ||
              line.split('|')[2].trim() == latestDate)
          .toList();
    }
  }

  for (final line in activeLines) {
    final parts = line.split('|');
    if (parts.length < 2) continue;
    final flag = evaluateLabValue(parts[0], parts[1]);
    if (flag != null && flag.severity.isAbnormal) {
      alerts.add(flag);
    }
  }

  alerts.addAll(evaluateBloodGas(patient.g('gas')));

  // Critical alerts first
  alerts.sort((a, b) {
    final ac = a.severity.isCritical ? 0 : 1;
    final bc = b.severity.isCritical ? 0 : 1;
    return ac.compareTo(bc);
  });

  return alerts;
}
