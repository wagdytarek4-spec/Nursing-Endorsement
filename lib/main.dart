import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'core/app_env.dart';
import 'core/theme/medicus_theme.dart';
import 'features/auth/auth_gate.dart';
import 'features/patients/patient_detail_page.dart';
import 'features/patients/patient_list_page.dart';
import 'features/patients/todo_board_page.dart';
import 'firebase_options.dart';
import 'state/app_state.dart';
import 'state/patient_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await appState.loadPreferences();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  if (AppEnv.useEmulator) {
    await FirebaseAuth.instance.useAuthEmulator(
      AppEnv.emulatorHost,
      AppEnv.authEmulatorPort,
    );
    FirebaseFirestore.instance.useFirestoreEmulator(
      AppEnv.emulatorHost,
      AppEnv.firestoreEmulatorPort,
    );
  } else {
    // Enable Offline-First Firestore persistence with multi-tab web sync so
    // nurses can safely open multiple tabs and keep working during Wi-Fi drops.
    try {
      FirebaseFirestore.instance.settings = const Settings(
        persistenceEnabled: true,
        cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
        webPersistentTabManager: WebPersistentMultipleTabManager(),
      );
    } catch (_) {}
  }

  appState.onReconnected = () {
    patientStore.flushAll();
  };

  runApp(const App());
}

ThemeMode _resolveThemeMode(AppThemePreference pref) => switch (pref) {
      AppThemePreference.light => ThemeMode.light,
      AppThemePreference.dark => ThemeMode.dark,
      AppThemePreference.system => ThemeMode.system,
    };

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AppThemePreference>(
        valueListenable: appState.themeNotifier,
        child: const AuthGate(child: _MainShell()),
        builder: (context, pref, authRoot) =>
            ValueListenableBuilder<AppColorTheme>(
          valueListenable: appState.colorThemeNotifier,
          builder: (context, palette, _) => MaterialApp(
            title: 'Nursing Endorsement',
            theme: medicusTheme(palette: palette),
            darkTheme: medicusDarkTheme(palette: palette),
            themeMode: _resolveThemeMode(pref),
            home: authRoot,
          ),
        ),
      );
}

class _MainShell extends StatelessWidget {
  const _MainShell();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([appState, patientStore]),
      builder: (context, _) {
        final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
        final canManageUsers = appState.canManageUsers;
        final deptId = appState.selectedDeptId;
        final deptName = appState.selectedDeptName;
        var pendingTodos = 0;
        for (final p in patientStore.forDepartment(deptId)) {
          if (!p.isArchived) {
            pendingTodos +=
                p.records('todos').where((t) => t['done'] != true).length;
          }
        }
        return MedicusShell(
          key: ValueKey(uid),
          appName: 'Nursing Endorsement',
          todoPendingCount: pendingTodos,
          onOpenTodoBoard: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  ToDoBoardPage(deptId: deptId, deptName: deptName),
            ),
          ),
          onOpenFollowUpPatient: (patientId) {
            final p = patientStore.byId(patientId);
            if (p == null) return;
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => PatientDetailPage(
                  patientId: p.id,
                  initialPatient: p,
                  initialTab: 13,
                ),
              ),
            );
          },
          items: [
            const NavItem(
              Icons.groups_outlined,
              'Patients',
              PatientListPage(),
            ),
            if (canManageUsers)
              const NavItem(
                Icons.how_to_reg_outlined,
                'Approvals',
                ApprovalsPage(),
              ),
            const NavItem(
              Icons.account_circle_outlined,
              'Account',
              AccountPage(),
            ),
          ],
        );
      },
    );
  }
}
