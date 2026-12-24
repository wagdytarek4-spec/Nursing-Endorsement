import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:nicu_endorse/core/ai/gemini_scanner.dart';
import 'package:nicu_endorse/core/clinical/clinical_alerts.dart';
import 'package:nicu_endorse/core/clinical/clinical_calculators.dart';
import 'package:nicu_endorse/features/patients/widgets/patient_print_exporter.dart';
import 'package:nicu_endorse/models/patient.dart';
import 'package:nicu_endorse/models/shift_handover.dart';

void main() {
  group('Clinical calculators (PMA, Weight, I/O, Infusion, Maintenance)', () {
    test('parses GA formats and computes PNA, PMA, and Corrected Age', () {
      expect(GestationalAge.parse('32+4')?.formatted, '32w 4d');
      expect(GestationalAge.parse('33 wk')?.formatted, '33w 0d');
      expect(GestationalAge.parse('28w 5d')?.formatted, '28w 5d');

      final baby = Patient('b1', {
        'birth_date': '2026-12-01',
        'ga': '32+2',
      });
      final age = computeNeonatalAge(baby, now: DateTime(2026, 12, 15));
      expect(age, isNotNull);
      expect(age!.postnatalDays, 14);
      expect(age.pmaFormatted, '34w 2d');
      expect(age.correctedFormatted, '5w 5d pre-term');
    });

    test('parses weights in grams and kilograms accurately', () {
      expect(parseWeightKg('1230 g'), closeTo(1.23, 0.001));
      expect(parseWeightKg('1450'), closeTo(1.45, 0.001));
      expect(parseWeightKg('2.4 kg'), closeTo(2.4, 0.001));
      expect(parseWeightKg('12.5'), closeTo(12.5, 0.001));
    });

    test('computes Fluid Balance (I/O), TFI, UOP, and oliguria alerts', () {
      final res = computeFluidBalance(
        ivFluidsMl: 120,
        feedsMl: 60,
        medsAndBloodMl: 20,
        urineMl: 18,
        otherOutputMl: 12,
        periodHours: 24,
        weightKg: 1.5,
      );
      expect(res.totalIntakeMl, 200);
      expect(res.totalOutputMl, 30);
      expect(res.netBalanceMl, 170);
      expect(res.tfiMlPerKgPerDay, closeTo(133.33, 0.1));
      // 18 mL / 1.5 kg / 24h = 0.5 mL/kg/hr (oliguria!)
      expect(res.uopMlPerKgPerHr, closeTo(0.5, 0.01));
      expect(res.isOliguric, isTrue);
    });

    test('computes IV continuous syringe pump infusion rate accurately', () {
      // Dopamine example: 5 mcg/kg/min for 2 kg baby, 30 mg in 50 mL (600 mcg/mL)
      // Required = 5 * 2 * 60 = 600 mcg/hr -> Rate = 1.00 mL/hr
      final inf = computeInfusionRate(
        weightKg: 2.0,
        orderedDose: 5.0,
        unit: InfusionDoseUnit.mcgPerKgPerMin,
        drugAmountMg: 30.0,
        diluentVolumeMl: 50.0,
      );
      expect(inf, isNotNull);
      expect(inf!.concentrationMcgPerMl, closeTo(600.0, 0.01));
      expect(inf.rateMlPerHr, closeTo(1.0, 0.001));

      // Holliday-Segar check for 15 kg child: 1000 + 5*50 = 1250 mL/day
      final maint = computeHollidaySegar(15.0);
      expect(maint!.mlPerDay, closeTo(1250.0, 0.01));
      expect(maint.mlPerHr, closeTo(52.08, 0.05));
    });
  });

  group('Critical Lab & Blood Gas screening engine', () {
    test('flags critical and abnormal lab values including raw PLT counts and ionized Ca', () {
      expect(evaluateLabValue('K', '6.9')?.severity, ClinicalSeverity.criticalHigh);
      expect(evaluateLabValue('Na', '122')?.severity, ClinicalSeverity.criticalLow);
      expect(evaluateLabValue('CRP', '65')?.severity, ClinicalSeverity.criticalHigh);
      expect(evaluateLabValue('PLT', '42000')?.severity, ClinicalSeverity.criticalLow);
      expect(evaluateLabValue('Ca', '0.82')?.severity, ClinicalSeverity.criticalLow);
      expect(evaluateLabValue('Na', '140')?.severity, ClinicalSeverity.normal);
    });

    test('parses free-text ABG/VBG strings and orders critical alerts first', () {
      final flags = evaluateBloodGas('pH 7.18, pCO2 64, HCO3 18, Lac 4.5, SpO2 86%');
      expect(flags.length, 5);
      expect(flags.where((f) => f.severity.isCritical).length, 4);
    });

    test('extracts patient clinical alerts from latest lab date and gas', () {
      final p = Patient('p1', {
        'labs': 'K|6.8|2026-12-13 06:00\nNa|138|2026-12-13 06:00\nHb|7.0|2026-12-10 06:00',
        'gas': 'pH 7.25, Lac 3.2',
      });
      final alerts = patientClinicalAlerts(p);
      // Old Hb from 12-10 is ignored; K 6.8 (critical) comes first, then pH & Lac
      expect(alerts.first.parameter, 'K');
      expect(alerts.first.severity, ClinicalSeverity.criticalHigh);
      expect(alerts.any((a) => a.parameter == 'Hb'), isFalse);
      expect(alerts.any((a) => a.parameter == 'pH'), isTrue);
      expect(alerts.any((a) => a.parameter == 'Lactate'), isTrue);
    });
  });

  group('ISBAR Shift Handover & Enhanced Printout', () {
    test('builds pre-filled ISBAR draft and sorts department shift brief by acuity', () {
      final stable = Patient('p1', {
        'name': 'Baby Stable',
        'status': 'Stable',
        'dx': 'Observation',
      });
      final critical = Patient('p2', {
        'name': 'Baby Critical',
        'mrn': '999',
        'status': 'Critical',
        'birth_date': '2026-12-01',
        'ga': '30+0',
        'vent_type': 'Ventilator',
        'vent_fio2': '50',
        'labs': 'K|6.9|2026-12-13 05:00',
        'follow_ups': jsonEncode([
          {'note': 'Repeat K in 2h', 'done': false},
        ]),
      });

      final draft = IsbarDraft.fromPatient(critical, departmentName: 'NICU');
      expect(draft.identification, contains('Baby Critical'));
      expect(draft.assessment, contains('Ventilator'));
      expect(draft.assessment, contains('K 6.9 (CRIT HIGH)'));
      expect(draft.recommendation, contains('Repeat K in 2h'));

      final brief = buildDepartmentShiftBrief(
        patients: [stable, critical],
        departmentName: 'NICU',
        chargeNurse: 'Nurse Hoda',
      );
      expect(brief.indexOf('Baby Critical'), lessThan(brief.indexOf('Baby Stable')));
    });

    test('highlights critical labs and includes charge nurse & shift in print HTML', () {
      final p = Patient('p1', {
        'name': 'Baby Print',
        'labs': 'K|6.8|2026-12-13',
        'last_handover': 'Night Shift by Nurse Mona',
      });
      final html = buildEndorsementPrintHtml(
        patients: [p],
        departmentName: 'NICU',
        showNicuSticker: true,
        chargeNurse: 'Hussein',
        shift: 'Morning Shift',
      );
      expect(html, contains('Charge Nurse: Hussein'));
      expect(html, contains('Shift: Morning Shift'));
      expect(html, contains('class="crit"'));
      expect(html, contains('Night Shift by Nurse Mona'));
    });

    test('omits empty fields, strips years, simplifies meds, and pairs labs with Hb date only', () {
      final p = Patient('p2', {
        'name': 'Baby Compact',
        'birth_date': '2026-12-05',
        'admission_date': '06/12/2026',
        'med_records': jsonEncode([
          {
            'category': 'Medication IV',
            'name': 'Ampicillin',
            'start': '2026-12-10',
            'stop': '',
            'notes': 'q12h',
          },
        ]),
        'labs': [
          'Hb|12.4|2026-12-14 08:30',
          'PLT|210|2026-12-14 08:30',
          'CRP|4|2026-12-14 08:30',
        ].join('\n'),
        'feed_milk': '',
      });
      final html = buildEndorsementPrintHtml(
        patients: [p],
        departmentName: 'NICU',
        showNicuSticker: true,
      );
      expect(html, contains('Birth: 05/12'));
      expect(html, contains('Admission: 06/12'));
      expect(html, isNot(contains('2026')));
      expect(html, contains('Ampicillin (10/12)'));
      expect(html, isNot(contains('Medication IV')));
      expect(html, isNot(contains('Ongoing')));
      expect(html, isNot(contains('Milk:')));
      expect(html, contains('Hb: 12.4 (14/12)'));
      expect(html, contains('<tr><td>Hb: 12.4 (14/12)</td><td>PLT: 210</td></tr>'));
      expect(html, contains('<tr><td>CRP: 4</td><td></td></tr>'));
      expect(html, isNot(contains('PLT: 210 (14/12)')));
      expect(html, contains('class="labs-grid"'));
    });

    test('parses fenced Gemini lab and imaging scan JSON responses cleanly', () {
      final labRes = parseLabScanJson(
        '```json\n{"date":"2026-12-24","labs":{"Hb":"11.8","PLT":"195","CRP":""}}\n```',
      );
      expect(labRes.dateIso, '2026-12-24');
      expect(labRes.values['Hb'], '11.8');
      expect(labRes.values['PLT'], '195');
      expect(labRes.values.containsKey('CRP'), isFalse);

      final imgRes = parseImagingScanJson(
        '{"type":"echocardiogram","date":"2026-12-24 10:00","consultant":"Dr. Aya","result":"PFO, no PDA"}',
      );
      expect(imgRes.type, 'Echo');
      expect(imgRes.consultant, 'Dr. Aya');
      expect(imgRes.result, 'PFO, no PDA');
    });
  });
}
