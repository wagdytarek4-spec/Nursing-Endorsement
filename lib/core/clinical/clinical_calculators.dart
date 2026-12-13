import '../../models/patient.dart';

/// Parsed gestational age expressed in total days (e.g. `32+4` -> 228 days).
class GestationalAge {
  final int weeks;
  final int days;

  const GestationalAge(this.weeks, this.days);

  int get totalDays => weeks * 7 + days;
  String get formatted => '${weeks}w ${days}d';

  /// Parses formats like `33 wk`, `32+4`, `32w 4d`, `32.5`, `28 weeks`.
  static GestationalAge? parse(String raw) {
    final clean = raw.trim().toLowerCase();
    if (clean.isEmpty) return null;

    // Pattern 1: "32+4" or "32 + 4" or "32w 4d" or "32wk 4d"
    final plusMatch = RegExp(
      r'^(\d{2})\s*(?:w(?:k|ks|eek|eeks)?\s*)?[+\s]\s*(\d)\s*d?',
    ).firstMatch(clean);
    if (plusMatch != null) {
      final w = int.tryParse(plusMatch.group(1)!);
      final d = int.tryParse(plusMatch.group(2)!);
      if (w != null && d != null && w >= 20 && w <= 45 && d >= 0 && d <= 6) {
        return GestationalAge(w, d);
      }
    }

    // Pattern 2: decimal weeks like "32.5 wk"
    final decMatch = RegExp(r'^(\d{2})(?:\.(\d+))?\s*(?:w|wk|wks|week|weeks)?$')
        .firstMatch(clean);
    if (decMatch != null) {
      final w = int.tryParse(decMatch.group(1)!);
      final fracStr = decMatch.group(2);
      if (w != null && w >= 20 && w <= 45) {
        final extraDays = fracStr != null
            ? (double.parse('0.$fracStr') * 7).round().clamp(0, 6)
            : 0;
        return GestationalAge(w, extraDays);
      }
    }

    return null;
  }
}

class NeonatalAgeSummary {
  final int postnatalDays;
  final GestationalAge birthGa;
  final GestationalAge postmenstrualAge;
  final int? correctedDays; // null if term (GA >= 37w)

  const NeonatalAgeSummary({
    required this.postnatalDays,
    required this.birthGa,
    required this.postmenstrualAge,
    this.correctedDays,
  });

  String get pnaFormatted {
    final w = postnatalDays ~/ 7;
    final d = postnatalDays % 7;
    return w > 0 ? '${postnatalDays}d (${w}w ${d}d)' : '${postnatalDays}d';
  }

  String get pmaFormatted => postmenstrualAge.formatted;

  String? get correctedFormatted {
    final cd = correctedDays;
    if (cd == null) return null;
    if (cd < 0) {
      final absD = -cd;
      final w = absD ~/ 7;
      final d = absD % 7;
      return '${w}w ${d}d pre-term';
    }
    final w = cd ~/ 7;
    final d = cd % 7;
    return '${w}w ${d}d corrected';
  }
}

/// Computes PNA, PMA, and Corrected Age from patient's `birth_date` and `ga`.
NeonatalAgeSummary? computeNeonatalAge(Patient patient, {DateTime? now}) {
  final birth = parsePatientDate(patient.g('birth_date'));
  final ga = GestationalAge.parse(patient.g('ga'));
  if (birth == null || ga == null) return null;

  final today = now ?? DateTime.now();
  final pnaDays = DateTime(today.year, today.month, today.day)
      .difference(birth)
      .inDays;
  if (pnaDays < 0) return null;

  final pmaTotal = ga.totalDays + pnaDays;
  final pma = GestationalAge(pmaTotal ~/ 7, pmaTotal % 7);

  // Corrected age is clinically applicable for preterm infants (< 37w GA).
  final corrected = ga.weeks < 37 ? pmaTotal - (40 * 7) : null;

  return NeonatalAgeSummary(
    postnatalDays: pnaDays,
    birthGa: ga,
    postmenstrualAge: pma,
    correctedDays: corrected,
  );
}

/// Parses weight string into kilograms (kg).
///
/// Smartly distinguishes grams vs kilograms:
/// - `"1230 g"`, `"1450g"`, `"980"` (numeric >= 250 without unit -> grams -> kg)
/// - `"2.4 kg"`, `"12 kg"`, `"3.2"` (numeric < 250 without unit -> kg)
double? parseWeightKg(String raw) {
  final clean = raw.trim().toLowerCase();
  if (clean.isEmpty) return null;

  final match = RegExp(r'(\d+(?:\.\d+)?)\s*(kg|g|gm|grams?)?').firstMatch(clean);
  if (match == null) return null;

  final val = double.tryParse(match.group(1)!);
  if (val == null || val <= 0) return null;

  final unit = match.group(2) ?? '';
  if (unit == 'kg') return val;
  if (unit.startsWith('g')) return val / 1000.0;

  // Heuristic for unitless values: NICU weights >= 250 are entered in grams.
  return val >= 250 ? val / 1000.0 : val;
}

class FluidBalanceResult {
  final double totalIntakeMl;
  final double totalOutputMl;
  final double netBalanceMl;
  final double? tfiMlPerKgPerDay;
  final double? uopMlPerKgPerHr;
  final double periodHours;

  const FluidBalanceResult({
    required this.totalIntakeMl,
    required this.totalOutputMl,
    required this.netBalanceMl,
    required this.tfiMlPerKgPerDay,
    required this.uopMlPerKgPerHr,
    required this.periodHours,
  });

  bool get isOliguric => uopMlPerKgPerHr != null && uopMlPerKgPerHr! < 1.0;
  bool get isSevereOliguric =>
      uopMlPerKgPerHr != null && uopMlPerKgPerHr! < 0.5;
}

FluidBalanceResult computeFluidBalance({
  required double ivFluidsMl,
  required double feedsMl,
  required double medsAndBloodMl,
  required double urineMl,
  required double otherOutputMl,
  required double periodHours,
  double? weightKg,
}) {
  final safeHours = periodHours <= 0 ? 24.0 : periodHours;
  final totalIn = ivFluidsMl + feedsMl + medsAndBloodMl;
  final totalOut = urineMl + otherOutputMl;
  final net = totalIn - totalOut;

  double? tfi;
  double? uop;
  if (weightKg != null && weightKg > 0) {
    final dailyFactor = 24.0 / safeHours;
    tfi = (totalIn * dailyFactor) / weightKg;
    uop = urineMl / weightKg / safeHours;
  }

  return FluidBalanceResult(
    totalIntakeMl: totalIn,
    totalOutputMl: totalOut,
    netBalanceMl: net,
    tfiMlPerKgPerDay: tfi,
    uopMlPerKgPerHr: uop,
    periodHours: safeHours,
  );
}

enum InfusionDoseUnit {
  mcgPerKgPerMin('mcg/kg/min'),
  mcgPerKgPerHr('mcg/kg/hr'),
  mgPerKgPerHr('mg/kg/hr');

  final String label;
  const InfusionDoseUnit(this.label);
}

class InfusionCalculationResult {
  final double concentrationMcgPerMl;
  final double rateMlPerHr;
  final double totalMcgPerHr;

  const InfusionCalculationResult({
    required this.concentrationMcgPerMl,
    required this.rateMlPerHr,
    required this.totalMcgPerHr,
  });
}

/// Computes continuous syringe-pump infusion rate (`mL/hr`).
///
/// Formula:
/// - Concentration (mcg/mL) = (drugAmountMg * 1000) / diluentVolumeMl
/// - Required mcg/hr = dose * weightKg * (60 if /min else 1) * (1000 if mg else 1)
/// - Rate (mL/hr) = requiredMcgPerHr / concentrationMcgPerMl
InfusionCalculationResult? computeInfusionRate({
  required double weightKg,
  required double orderedDose,
  required InfusionDoseUnit unit,
  required double drugAmountMg,
  required double diluentVolumeMl,
}) {
  if (weightKg <= 0 ||
      orderedDose <= 0 ||
      drugAmountMg <= 0 ||
      diluentVolumeMl <= 0) {
    return null;
  }

  final concMcgPerMl = (drugAmountMg * 1000.0) / diluentVolumeMl;
  final totalMcgPerHr = switch (unit) {
    InfusionDoseUnit.mcgPerKgPerMin => orderedDose * weightKg * 60.0,
    InfusionDoseUnit.mcgPerKgPerHr => orderedDose * weightKg,
    InfusionDoseUnit.mgPerKgPerHr => orderedDose * weightKg * 1000.0,
  };
  final rateMlPerHr = totalMcgPerHr / concMcgPerMl;

  return InfusionCalculationResult(
    concentrationMcgPerMl: concMcgPerMl,
    rateMlPerHr: rateMlPerHr,
    totalMcgPerHr: totalMcgPerHr,
  );
}

/// Computes pediatric maintenance fluid using Holliday-Segar (4-2-1 rule).
class MaintenanceFluidResult {
  final double mlPerDay;
  final double mlPerHr;

  const MaintenanceFluidResult({
    required this.mlPerDay,
    required this.mlPerHr,
  });
}

MaintenanceFluidResult? computeHollidaySegar(double weightKg) {
  if (weightKg <= 0) return null;
  double daily;
  if (weightKg <= 10) {
    daily = weightKg * 100;
  } else if (weightKg <= 20) {
    daily = 1000 + (weightKg - 10) * 50;
  } else {
    daily = 1500 + (weightKg - 20) * 20;
  }
  return MaintenanceFluidResult(mlPerDay: daily, mlPerHr: daily / 24.0);
}
