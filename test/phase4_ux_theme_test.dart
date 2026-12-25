import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nicu_endorse/core/theme/medicus_theme.dart';
import 'package:nicu_endorse/features/patients/widgets/bilirubin_chart_card.dart';
import 'package:nicu_endorse/features/patients/widgets/nicu_drug_calculator_card.dart';
import 'package:nicu_endorse/features/patients/widgets/patient_common.dart';
import 'package:nicu_endorse/models/patient.dart';
import 'package:nicu_endorse/state/app_state.dart';

void main() {
  group('Theme preferences & Night-Shift Dark Mode', () {
    test('parses AppThemePreference values with light fallback', () {
      expect(AppThemePreference.fromString('dark'), AppThemePreference.dark);
      expect(AppThemePreference.fromString('system'), AppThemePreference.system);
      expect(AppThemePreference.fromString('light'), AppThemePreference.light);
      expect(AppThemePreference.fromString(null), AppThemePreference.light);
      expect(AppThemePreference.fromString('invalid'), AppThemePreference.light);
    });

    test('produces distinct light and dark Material themes', () {
      final light = medicusTheme();
      final dark = medicusDarkTheme();

      expect(light.brightness, Brightness.light);
      expect(dark.brightness, Brightness.dark);
      expect(dark.scaffoldBackgroundColor, MC.darkBg);
      expect(light.scaffoldBackgroundColor, MC.bg);
    });

    testWidgets('renders SectionCard and SyncedTextField cleanly in Dark Mode', (tester) async {
      String latest = 'initial';
      await tester.pumpWidget(
        MaterialApp(
          theme: medicusTheme(),
          darkTheme: medicusDarkTheme(),
          themeMode: ThemeMode.dark,
          home: Scaffold(
            body: SectionCard(
              title: 'Night Shift Note',
              child: SyncedTextField(
                value: latest,
                label: 'Rounds',
                onChanged: (v) => latest = v,
              ),
            ),
          ),
        ),
      );

      expect(find.text('Night Shift Note'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Quiet night shift');
      expect(latest, 'Quiet night shift');
    });

    test('supports all 6 modern color palettes', () {
      expect(AppColorTheme.fromString('emerald'), AppColorTheme.emerald);
      expect(AppColorTheme.fromString('ocean'), AppColorTheme.ocean);
      expect(AppColorTheme.fromString('violet'), AppColorTheme.violet);
      expect(AppColorTheme.fromString('rose'), AppColorTheme.rose);
      expect(AppColorTheme.fromString('teal'), AppColorTheme.teal);
      expect(AppColorTheme.fromString('amber'), AppColorTheme.amber);
      expect(AppColorTheme.fromString(null), AppColorTheme.violet);
      final em = medicusTheme(palette: AppColorTheme.emerald);
      final oc = medicusTheme(palette: AppColorTheme.ocean);
      final rs = medicusTheme(palette: AppColorTheme.rose);
      expect(em.scaffoldBackgroundColor, isNot(oc.scaffoldBackgroundColor));
      expect(rs.scaffoldBackgroundColor, isNot(em.scaffoldBackgroundColor));
    });

    test('triggers overdue To-Do alerts only when >1 hour late and not done', () {
      final now = DateTime(2026, 12, 24, 22, 0).millisecondsSinceEpoch;
      final snapshots = [
        {
          'id': 'p1',
          'name': 'Baby Ali',
          'followUps': <Map<String, dynamic>>[],
          'todos': [
            {
              'id': 't_late',
              'task': 'Repeat CBC',
              'due': '2026-12-24 20:30',
              'done': false,
              'by': 'Wagdy',
            },
            {
              'id': 't_recent',
              'task': 'Check temp',
              'due': '2026-12-24 21:30',
              'done': false,
              'by': 'Wagdy',
            },
            {
              'id': 't_done',
              'task': 'Send culture',
              'due': '2026-12-24 18:00',
              'done': true,
              'by': 'Wagdy',
            },
          ],
        },
      ];
      final alerts = AppState.computeActiveAlerts(snapshots, nowMs: now);
      expect(alerts.length, 1);
      expect(alerts.first.id, 'todo_overdue_p1_t_late');
      expect(alerts.first.note, contains('Repeat CBC'));
      expect(alerts.first.note, contains('Wagdy'));
    });

    test('auto-increments manual age after midnight and computes weight diffs', () {
      final p = Patient('p1', {
        'age': '9d',
        'age_set_date': '2026-12-20',
        'admission_date': '2026-12-18',
        'birth_weight': '2300 g',
        'weight_log': jsonEncode([
          {'date': '2026-12-22', 'weightG': 2430, 'at': 2},
          {'date': '2026-12-21', 'weightG': 2400, 'at': 1},
        ]),
      });
      expect(p.g('age', now: DateTime(2026, 12, 23, 0, 5)), '12d');
      expect(p.inUnitLabel(now: DateTime(2026, 12, 23, 0, 5)), '5d');
      expect(p.weightDiffFromPrevious, 30);
      expect(p.weightDiffFromBirth, 130);
      expect(p.hasWeightForDate('2026-12-22'), isTrue);
      expect(p.hasWeightForDate('2026-12-23'), isFalse);
    });

    test('computes NICE CG98 bilirubin thresholds and classifications', () {
      final preterm = niceCg98Thresholds(gaWeeks: 30, ageHours: 72);
      expect(preterm.photoUmol, closeTo(200, 0.1));
      expect(preterm.exchangeUmol, closeTo(300, 0.1));
      expect(preterm.classifyMgDl(8.0), 'Below Phototherapy Line');
      expect(preterm.classifyMgDl(13.0), 'Above Phototherapy Threshold');
      expect(preterm.classifyMgDl(18.5), 'ABOVE EXCHANGE THRESHOLD');

      final term = niceCg98Thresholds(gaWeeks: 40, ageHours: 48);
      expect(term.photoUmol, closeTo(250, 0.1));
      expect(term.exchangeUmol, closeTo(350, 0.1));
    });

    test('computes NICU drug doses and volume to draw accurately', () {
      final res = computeNicuDrugDose(
        weightKg: 1.5,
        dosePerKg: 50,
        concentrationPerMl: 100,
      );
      expect(res.dose, closeTo(75.0, 0.001));
      expect(res.volumeMl, closeTo(0.75, 0.001));
    });

    test('hashes app PIN deterministically with salt', () {
      final h1 = AppState.hashPin('2468', 'saltA');
      final h2 = AppState.hashPin('2468', 'saltA');
      final h3 = AppState.hashPin('2468', 'saltB');
      final h4 = AppState.hashPin('1234', 'saltA');
      expect(h1, h2);
      expect(h1, isNot(h3));
      expect(h1, isNot(h4));
      expect(h1, isNot(contains('2468')));
    });
  });
}
