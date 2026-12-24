import 'dart:async';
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

Future<void> showBrowserNotification({
  required String title,
  required String body,
  required String tag,
}) async {
  if (!_notificationSupported || getNotificationPermission() != 'granted') {
    return;
  }

  // Prefer ServiceWorker notification (works reliably on mobile PWAs).
  var shown = false;
  try {
    final nav = web.window.navigator;
    if (nav.has('serviceWorker')) {
      final reg = await nav.serviceWorker.ready.toDart
          .timeout(const Duration(seconds: 2));
      await reg
          .showNotification(
            title,
            web.NotificationOptions(
              body: body,
              tag: tag,
              renotify: true,
            ),
          )
          .toDart;
      shown = true;
    }
  } catch (_) {}

  if (!shown) {
    try {
      web.Notification(
        title,
        web.NotificationOptions(body: body, tag: tag),
      );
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
