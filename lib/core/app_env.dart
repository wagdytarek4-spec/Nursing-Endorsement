/// Compile-time runtime environment configuration.
///
/// Defaults to production (`prod`) without local emulators.
/// To run safely against local Firebase Emulators without touching live data:
///   flutter run -d chrome --dart-define=APP_ENV=dev --dart-define=USE_EMULATOR=true
///
/// To target a staging build visually:
///   flutter run -d chrome --dart-define=APP_ENV=staging
class AppEnv {
  static const String env = String.fromEnvironment(
    'APP_ENV',
    defaultValue: 'prod',
  );

  static const bool useEmulator = bool.fromEnvironment(
    'USE_EMULATOR',
    defaultValue: false,
  );

  static const String emulatorHost = String.fromEnvironment(
    'EMULATOR_HOST',
    defaultValue: '127.0.0.1',
  );

  static const int authEmulatorPort = int.fromEnvironment(
    'AUTH_EMULATOR_PORT',
    defaultValue: 9099,
  );

  static const int firestoreEmulatorPort = int.fromEnvironment(
    'FIRESTORE_EMULATOR_PORT',
    defaultValue: 8081,
  );

  static bool get isProd => env.toLowerCase() == 'prod' && !useEmulator;

  static String get bannerLabel {
    if (useEmulator) return 'LOCAL EMULATOR (${env.toUpperCase()})';
    return env.toUpperCase();
  }
}
