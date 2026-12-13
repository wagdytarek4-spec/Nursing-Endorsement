import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nicu_endorse/core/theme/medicus_theme.dart';
import 'package:nicu_endorse/features/patients/widgets/patient_common.dart';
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
  });
}
