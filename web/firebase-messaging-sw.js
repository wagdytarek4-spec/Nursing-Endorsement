/* eslint-disable no-undef */
// Background push handler for Nursing Endorsement (Firebase Cloud Messaging).
// Displays WhatsApp-style notifications even when the browser/PWA tab is closed.
//
// To activate closed-app push notifications:
// 1. Add your Firebase Web config below (from Firebase Console -> Project Settings).
// 2. Deploy `functions/` (requires Firebase Blaze plan).
// 3. Save your Web Push VAPID token in Firestore `users/{uid}.fcmTokens`.

self.addEventListener('push', function (event) {
  let payload = {};
  try {
    payload = event.data ? event.data.json() : {};
  } catch (_) {
    payload = { notification: { title: 'Nursing Endorsement', body: event.data ? event.data.text() : '' } };
  }

  const notif = payload.notification || payload.data || {};
  const title = notif.title || 'Nursing Endorsement';
  const options = {
    body: notif.body || 'New patient update',
    icon: 'icons/Icon-192.png',
    badge: 'icons/Icon-192.png',
    vibrate: [160, 80, 160],
    tag: notif.tag || 'nicu-update-' + Date.now(),
    renotify: true,
    data: { patientId: (payload.data && payload.data.patientId) || '' },
  };

  event.waitUntil(self.registration.showNotification(title, options));
});

self.addEventListener('notificationclick', function (event) {
  event.notification.close();
  event.waitUntil(
    clients.matchAll({ type: 'window', includeUncontrolled: true }).then(function (list) {
      for (const client of list) {
        if ('focus' in client) return client.focus();
      }
      if (clients.openWindow) return clients.openWindow('./');
    })
  );
});
