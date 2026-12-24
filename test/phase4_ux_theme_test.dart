import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nicu_endorse/core/theme/medicus_theme.dart';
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

    test('supports Emerald green, Ocean blue, and Royal violet palettes', () {
      expect(AppColorTheme.fromString('emerald'), AppColorTheme.emerald);
      expect(AppColorTheme.fromString('ocean'), AppColorTheme.ocean);
      expect(AppColorTheme.fromString('violet'), AppColorTheme.violet);
      expect(AppColorTheme.fromString(null), AppColorTheme.violet);
      final em = medicusTheme(palette: AppColorTheme.emerald);
      final oc = medicusTheme(palette: AppColorTheme.ocean);
      expect(em.scaffoldBackgroundColor, isNot(oc.scaffoldBackgroundColor));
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
  });
}
