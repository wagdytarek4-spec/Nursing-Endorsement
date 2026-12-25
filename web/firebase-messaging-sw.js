/* eslint-disable no-undef */
// Background Web Push handler for Nursing Endorsement (Firebase Cloud Messaging).
// Displays lock-screen / phone notifications even when the browser or PWA is closed.
// Registered at scope /firebase-cloud-messaging-push-scope so it never conflicts
// with Flutter's service worker.

self.addEventListener('install', function () {
  self.skipWaiting();
});

self.addEventListener('activate', function (event) {
  event.waitUntil(self.clients.claim());
});

self.addEventListener('push', function (event) {
  let payload = {};
  try {
    payload = event.data ? event.data.json() : {};
  } catch (_) {
    payload = {
      notification: {
        title: 'Nursing Endorsement',
        body: event.data ? event.data.text() : 'New patient update',
      },
    };
  }

  const notif = payload.notification || {};
  const data = payload.data || {};
  const title = notif.title || data.title || 'Nursing Endorsement';
  const body = notif.body || data.body || 'Tap to open the app and review the update.';
  const patientId = (data.patientId || '').toString();
  const origin = self.location.origin;
  const targetUrl = patientId
    ? origin + '/?patient=' + encodeURIComponent(patientId)
    : origin + '/';
  const tag = (data.tag || notif.tag || 'nicu-update-' + Date.now()).toString();

  const options = {
    body: body,
    icon: origin + '/icons/Icon-192.png',
    badge: origin + '/icons/Icon-192.png',
    vibrate: [200, 100, 200, 100, 200],
    tag: tag,
    renotify: true,
    requireInteraction: false,
    actions: [{ action: 'open', title: 'Open App' }],
    data: {
      patientId: patientId,
      url: targetUrl,
    },
  };

  event.waitUntil(
    self.clients
      .matchAll({ type: 'window', includeUncontrolled: true })
      .then(function (clientList) {
        // Avoid duplicate OS popup when the app is actively open & focused on screen.
        const hasFocusedApp = clientList.some(function (c) {
          return c.focused && c.visibilityState === 'visible';
        });
        if (hasFocusedApp && data.forceShow !== 'true') {
          return;
        }
        return self.registration.showNotification(title, options);
      })
  );
});

self.addEventListener('notificationclick', function (event) {
  event.notification.close();
  const notifData = (event.notification && event.notification.data) || {};
  const origin = self.location.origin;
  const patientId = (notifData.patientId || '').toString();
  const targetUrl = notifData.url || (patientId ? origin + '/?patient=' + encodeURIComponent(patientId) : origin + '/');

  event.waitUntil(
    self.clients
      .matchAll({ type: 'window', includeUncontrolled: true })
      .then(function (clientList) {
        for (const client of clientList) {
          if (client.url && client.url.indexOf(origin) === 0 && 'focus' in client) {
            if (patientId && 'navigate' in client) {
              return client.navigate(targetUrl).then(function (c) {
                return c ? c.focus() : client.focus();
              }).catch(function () {
                return client.focus();
              });
            }
            return client.focus();
          }
        }
        if (self.clients.openWindow) {
          return self.clients.openWindow(targetUrl);
        }
      })
  );
});
