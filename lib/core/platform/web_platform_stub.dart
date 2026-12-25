// Non-web (Android, iOS, Windows, macOS, Linux, VM tests) stub implementation.
// Keeps the app cross-platform without depending on `dart:html`.

typedef UnloadDisposer = void Function();

String getNotificationPermission() => 'unsupported';

Future<String> requestNotificationPermission() async => 'unsupported';

Future<void> showBrowserNotification({
  required String title,
  required String body,
  required String tag,
  bool withSound = true,
}) async {}

void playNotificationSound() {}

UnloadDisposer registerBeforeUnload(void Function() onBeforeUnload) {
  return () {};
}

bool isBrowserOnline() => true;

UnloadDisposer registerConnectivityListeners(
  void Function(bool isOnline) onChanged,
) {
  return () {};
}

/// Returns `true` if a print window was opened; `false` on non-web platforms.
bool openHtmlForPrint(
  String htmlContent, {
  String windowName = 'nicuEndorsementPrint',
}) {
  return false;
}

/// Downloads a text/HTML file straight to the device; returns `false` on non-web.
bool downloadTextFile({
  required String content,
  required String fileName,
  String mimeType = 'text/html;charset=utf-8',
}) =>
    false;

/// Opens an external URL (e.g. WhatsApp share link); returns `false` on non-web.
bool openExternalUrl(String url) => false;

class PickedImage {
  final String mimeType;
  final String base64Data;
  final String fileName;
  const PickedImage({
    required this.mimeType,
    required this.base64Data,
    required this.fileName,
  });
}

Future<PickedImage?> pickImageBase64({bool preferCamera = false}) async =>
    null;

Future<({int status, String body})> postJson(
  String url,
  String jsonBody,
) async =>
    (status: 0, body: 'Not supported on this platform');

Future<bool> isBiometricAvailable() async => false;

Future<String?> registerBiometricCredential({
  required String userId,
  required String userEmail,
}) async =>
    null;

Future<bool> verifyBiometricCredential(String credentialId) async => false;

bool isPushSupported() => false;

String getInitialPatientIdFromUrl() => '';

void clearPatientIdFromUrl() {}

Future<({String? token, String? error})> registerFcmWebToken({
  required String firebaseConfigJson,
  required String vapidKey,
  bool requestPermission = false,
}) async =>
    (token: null, error: 'unsupported');

Future<bool> deleteFcmWebToken({
  required String firebaseConfigJson,
}) async =>
    false;

Future<({int status, String body})> postJsonWithAuth(
  String url,
  String jsonBody,
  String bearerToken,
) async =>
    (status: 0, body: 'Not supported on this platform');
