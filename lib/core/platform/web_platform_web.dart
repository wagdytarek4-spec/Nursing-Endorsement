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
