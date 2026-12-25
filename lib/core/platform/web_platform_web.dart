import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'package:web/web.dart' as web;

typedef UnloadDisposer = void Function();

bool get _notificationSupported {
  try {
    return globalContext.has('Notification');
  } catch (_) {
    return false;
  }
}

String getNotificationPermission() {
  try {
    if (!_notificationSupported) return 'unsupported';
    final p = web.Notification.permission;
    return p.isEmpty ? 'default' : p;
  } catch (_) {
    return 'unsupported';
  }
}

Future<String> requestNotificationPermission() async {
  try {
    if (!_notificationSupported) return 'unsupported';
    final result = await web.Notification.requestPermission().toDart;
    return result.toDart;
  } catch (_) {
    return 'denied';
  }
}

void playNotificationSound() {
  try {
    // Gentle two-tone WhatsApp-like chime synthesized locally (no audio asset required).
    globalContext.callMethod(
      'eval'.toJS,
      '''
      (function(){
        try {
          var Ctx = window.AudioContext || window.webkitAudioContext;
          if (!Ctx) return;
          var a = new Ctx();
          var now = a.currentTime;
          var notes = [660, 880];
          notes.forEach(function(freq, idx){
            var o = a.createOscillator();
            var g = a.createGain();
            o.type = 'sine';
            o.frequency.value = freq;
            g.gain.setValueAtTime(0.0001, now + idx * 0.11);
            g.gain.exponentialRampToValueAtTime(0.18, now + idx * 0.11 + 0.02);
            g.gain.exponentialRampToValueAtTime(0.0001, now + idx * 0.11 + 0.22);
            o.connect(g);
            g.connect(a.destination);
            o.start(now + idx * 0.11);
            o.stop(now + idx * 0.11 + 0.24);
          });
          setTimeout(function(){ try { a.close(); } catch(_){} }, 600);
        } catch(_){}
      })();
      '''
          .toJS,
    );
  } catch (_) {}
  try {
    final nav = web.window.navigator;
    if (nav.has('vibrate')) {
      (nav as JSObject).callMethod(
        'vibrate'.toJS,
        <JSNumber>[160.toJS, 80.toJS, 160.toJS].toJS,
      );
    }
  } catch (_) {}
}

Future<void> showBrowserNotification({
  required String title,
  required String body,
  required String tag,
  bool withSound = true,
}) async {
  if (!_notificationSupported || getNotificationPermission() != 'granted') {
    return;
  }

  final opts = web.NotificationOptions(
    body: body,
    tag: tag,
    icon: 'icons/Icon-192.png',
    badge: 'icons/Icon-192.png',
    renotify: true,
    silent: !withSound,
  );
  if (withSound) {
    try {
      (opts as JSObject).setProperty(
        'vibrate'.toJS,
        <JSNumber>[160.toJS, 80.toJS, 160.toJS].toJS,
      );
    } catch (_) {}
  }

  // Prefer ServiceWorker notification (required for Android/mobile Chrome & PWAs).
  var shown = false;
  try {
    final nav = web.window.navigator;
    if (nav.has('serviceWorker')) {
      final reg = await nav.serviceWorker.ready.toDart
          .timeout(const Duration(seconds: 2));
      await reg.showNotification(title, opts).toDart;
      shown = true;
    }
  } catch (_) {}

  if (!shown) {
    try {
      web.Notification(title, opts);
    } catch (_) {}
  }
}

UnloadDisposer registerBeforeUnload(void Function() onBeforeUnload) {
  final listener = ((web.Event _) {
    onBeforeUnload();
  }).toJS;
  web.window.addEventListener('beforeunload', listener);
  return () {
    try {
      web.window.removeEventListener('beforeunload', listener);
    } catch (_) {}
  };
}

bool isBrowserOnline() {
  try {
    return web.window.navigator.onLine;
  } catch (_) {
    return true;
  }
}

UnloadDisposer registerConnectivityListeners(
  void Function(bool isOnline) onChanged,
) {
  final onOnline = ((web.Event _) => onChanged(true)).toJS;
  final onOffline = ((web.Event _) => onChanged(false)).toJS;
  web.window.addEventListener('online', onOnline);
  web.window.addEventListener('offline', onOffline);
  return () {
    try {
      web.window.removeEventListener('online', onOnline);
      web.window.removeEventListener('offline', onOffline);
    } catch (_) {}
  };
}

bool openHtmlForPrint(
  String htmlContent, {
  String windowName = 'nicuEndorsementPrint',
}) {
  try {
    final parts = <JSAny>[htmlContent.toJS].toJS;
    final blob = web.Blob(
      parts,
      web.BlobPropertyBag(type: 'text/html;charset=utf-8'),
    );
    final url = web.URL.createObjectURL(blob);
    final opened = web.window.open(url, windowName);
    // Revoke after a safe delay so the new tab finishes loading and printing.
    Timer(const Duration(minutes: 3), () {
      try {
        web.URL.revokeObjectURL(url);
      } catch (_) {}
    });
    return opened != null;
  } catch (_) {
    return false;
  }
}

bool downloadTextFile({
  required String content,
  required String fileName,
  String mimeType = 'text/html;charset=utf-8',
}) {
  try {
    final blob = web.Blob(
      <JSAny>[content.toJS].toJS,
      web.BlobPropertyBag(type: mimeType),
    );
    final url = web.URL.createObjectURL(blob);
    final anchor = web.HTMLAnchorElement()
      ..href = url
      ..download = fileName;
    web.document.body?.append(anchor);
    anchor.click();
    anchor.remove();
    Timer(const Duration(seconds: 30), () {
      try {
        web.URL.revokeObjectURL(url);
      } catch (_) {}
    });
    return true;
  } catch (_) {
    return false;
  }
}

bool openExternalUrl(String url) {
  try {
    web.window.open(url, '_blank', 'noopener,noreferrer');
    return true;
  } catch (_) {
    return false;
  }
}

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

Future<PickedImage?> pickImageBase64({bool preferCamera = false}) async {
  final completer = Completer<PickedImage?>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = 'image/*';
  if (preferCamera) {
    input.setAttribute('capture', 'environment');
  }

  void completeOnce(PickedImage? value) {
    if (!completer.isCompleted) completer.complete(value);
  }

  input.addEventListener(
    'cancel',
    ((web.Event _) {
      completeOnce(null);
    }).toJS,
  );

  input.addEventListener(
    'change',
    ((web.Event _) {
      final files = input.files;
      if (files == null || files.length == 0) {
        completeOnce(null);
        return;
      }
      final file = files.item(0);
      if (file == null) {
        completeOnce(null);
        return;
      }
      final reader = web.FileReader();
      reader.addEventListener(
        'load',
        ((web.Event _) {
          final res = reader.result;
          final dataUrl = (res as JSString?)?.toDart ?? '';
          final commaIdx = dataUrl.indexOf(',');
          if (commaIdx <= 0) {
            completeOnce(null);
            return;
          }
          final header = dataUrl.substring(0, commaIdx);
          final base64Data = dataUrl.substring(commaIdx + 1);
          final mimeMatch = RegExp(r'data:([^;]+);base64').firstMatch(header);
          final mime = mimeMatch?.group(1) ??
              (file.type.isNotEmpty ? file.type : 'image/jpeg');
          completeOnce(
            PickedImage(
              mimeType: mime,
              base64Data: base64Data,
              fileName: file.name,
            ),
          );
        }).toJS,
      );
      reader.addEventListener(
        'error',
        ((web.Event _) => completeOnce(null)).toJS,
      );
      reader.readAsDataURL(file);
    }).toJS,
  );

  input.click();
  return completer.future.timeout(
    const Duration(minutes: 2),
    onTimeout: () => null,
  );
}

Future<({int status, String body})> postJson(
  String url,
  String jsonBody,
) async {
  final headers = web.Headers();
  headers.append('Content-Type', 'application/json');
  final response = await web.window
      .fetch(
        url.toJS,
        web.RequestInit(
          method: 'POST',
          headers: headers,
          body: jsonBody.toJS,
        ),
      )
      .toDart;
  final text = (await response.text().toDart).toDart;
  return (status: response.status, body: text);
}

Future<bool> isBiometricAvailable() async {
  try {
    if (!globalContext.has('PublicKeyCredential')) return false;
    final res = await globalContext
        .callMethod<JSPromise<JSAny?>>(
          'eval'.toJS,
          'PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable()'
              .toJS,
        )
        .toDart;
    return (res as JSBoolean?)?.toDart ?? false;
  } catch (_) {
    return false;
  }
}

Future<String?> registerBiometricCredential({
  required String userId,
  required String userEmail,
}) async {
  try {
    if (!await isBiometricAvailable()) return null;
    final safeEmail = userEmail.replaceAll("'", '');
    final safeUid = userId.replaceAll("'", '');
    final script = '''
      (async function() {
        var challenge = new Uint8Array(32);
        crypto.getRandomValues(challenge);
        var userBytes = new TextEncoder().encode('$safeUid');
        var cred = await navigator.credentials.create({
          publicKey: {
            challenge: challenge,
            rp: { name: 'Nursing Endorsement', id: location.hostname },
            user: {
              id: userBytes,
              name: '$safeEmail',
              displayName: '$safeEmail'
            },
            pubKeyCredParams: [
              { type: 'public-key', alg: -7 },
              { type: 'public-key', alg: -257 }
            ],
            authenticatorSelection: {
              authenticatorAttachment: 'platform',
              userVerification: 'required'
            },
            timeout: 60000
          }
        });
        if (!cred) return null;
        var bytes = new Uint8Array(cred.rawId);
        var bin = '';
        for (var i = 0; i < bytes.length; i++) bin += String.fromCharCode(bytes[i]);
        return btoa(bin);
      })()
    ''';
    final res = await globalContext
        .callMethod<JSPromise<JSAny?>>('eval'.toJS, script.toJS)
        .toDart;
    return (res as JSString?)?.toDart;
  } catch (_) {
    return null;
  }
}

Future<bool> verifyBiometricCredential(String credentialId) async {
  try {
    if (credentialId.isEmpty || !await isBiometricAvailable()) return false;
    final safeId = credentialId.replaceAll("'", '');
    final script = '''
      (async function() {
        var challenge = new Uint8Array(32);
        crypto.getRandomValues(challenge);
        var bin = atob('$safeId');
        var rawId = new Uint8Array(bin.length);
        for (var i = 0; i < bin.length; i++) rawId[i] = bin.charCodeAt(i);
        var assertion = await navigator.credentials.get({
          publicKey: {
            challenge: challenge,
            rpId: location.hostname,
            allowCredentials: [{ type: 'public-key', id: rawId }],
            userVerification: 'required',
            timeout: 60000
          }
        });
        return !!assertion;
      })()
    ''';
    final res = await globalContext
        .callMethod<JSPromise<JSAny?>>('eval'.toJS, script.toJS)
        .toDart;
    return (res as JSBoolean?)?.toDart ?? false;
  } catch (_) {
    return false;
  }
}

bool isPushSupported() {
  try {
    if (!globalContext.has('Notification')) return false;
    if (!globalContext.has('PushManager')) return false;
    return web.window.navigator.has('serviceWorker');
  } catch (_) {
    return false;
  }
}

String getInitialPatientIdFromUrl() {
  try {
    final uri = Uri.tryParse(web.window.location.href);
    return (uri?.queryParameters['patient'] ?? '').trim();
  } catch (_) {
    return '';
  }
}

void clearPatientIdFromUrl() {
  try {
    final uri = Uri.tryParse(web.window.location.href);
    if (uri == null || !uri.queryParameters.containsKey('patient')) return;
    final params = Map<String, String>.from(uri.queryParameters)
      ..remove('patient');
    final next = uri.replace(
      queryParameters: params.isEmpty ? null : params,
    );
    web.window.history.replaceState(null, '', next.toString());
  } catch (_) {}
}

Future<({String? token, String? error})> registerFcmWebToken({
  required String firebaseConfigJson,
  required String vapidKey,
  bool requestPermission = false,
}) async {
  try {
    if (!isPushSupported()) return (token: null, error: 'unsupported');
    if (!globalContext.has('nicuFcm')) {
      return (token: null, error: 'bridge_missing');
    }
    final bridge = globalContext.getProperty<JSObject>('nicuFcm'.toJS);
    final raw = await bridge
        .callMethod<JSPromise<JSString>>(
          'registerToken'.toJS,
          firebaseConfigJson.toJS,
          vapidKey.toJS,
          requestPermission.toJS,
        )
        .toDart;
    final decoded = jsonDecode(raw.toDart);
    if (decoded is Map) {
      final tok = (decoded['token'] ?? '').toString().trim();
      final err = (decoded['error'] ?? '').toString().trim();
      if (tok.isNotEmpty) return (token: tok, error: null);
      return (token: null, error: err.isEmpty ? 'unknown_error' : err);
    }
    return (token: null, error: 'invalid_response');
  } catch (e) {
    return (token: null, error: e.toString());
  }
}

Future<bool> deleteFcmWebToken({
  required String firebaseConfigJson,
}) async {
  try {
    if (!globalContext.has('nicuFcm')) return false;
    final bridge = globalContext.getProperty<JSObject>('nicuFcm'.toJS);
    final res = await bridge
        .callMethod<JSPromise<JSBoolean>>(
          'deleteToken'.toJS,
          firebaseConfigJson.toJS,
        )
        .toDart;
    return res.toDart;
  } catch (_) {
    return false;
  }
}

Future<({int status, String body})> postJsonWithAuth(
  String url,
  String jsonBody,
  String bearerToken,
) async {
  final headers = web.Headers();
  headers.append('Content-Type', 'application/json');
  if (bearerToken.trim().isNotEmpty) {
    headers.append('Authorization', 'Bearer ${bearerToken.trim()}');
  }
  final response = await web.window
      .fetch(
        url.toJS,
        web.RequestInit(
          method: 'POST',
          headers: headers,
          body: jsonBody.toJS,
        ),
      )
      .toDart;
  final text = (await response.text().toDart).toDart;
  return (status: response.status, body: text);
}
