// Lightweight Firebase Cloud Messaging (Web Push) bridge for Nursing Endorsement.
// Loads Firebase compat SDK lazily only when subscribing/unsubscribing to push alerts.
(function () {
  var APP_NAME = 'nicu-fcm-push';
  var SW_PATH = '/firebase-messaging-sw.js';
  var SW_SCOPE = '/firebase-cloud-messaging-push-scope';
  var SDK_VERSION = '11.6.1';
  var sdkPromise = null;

  function loadScript(src) {
    return new Promise(function (resolve, reject) {
      var existing = document.querySelector('script[src="' + src + '"]');
      if (existing) {
        if (existing.getAttribute('data-loaded') === 'true') return resolve();
        existing.addEventListener('load', function () { resolve(); });
        existing.addEventListener('error', function () { reject(new Error('Failed to load ' + src)); });
        return;
      }
      var s = document.createElement('script');
      s.src = src;
      s.async = true;
      s.crossOrigin = 'anonymous';
      s.onload = function () {
        s.setAttribute('data-loaded', 'true');
        resolve();
      };
      s.onerror = function () {
        reject(new Error('Failed to load ' + src));
      };
      document.head.appendChild(s);
    });
  }

  function ensureFirebaseSdk() {
    if (window.firebase && window.firebase.messaging) {
      return Promise.resolve();
    }
    if (!sdkPromise) {
      var base = 'https://www.gstatic.com/firebasejs/' + SDK_VERSION + '/';
      sdkPromise = loadScript(base + 'firebase-app-compat.js').then(function () {
        return loadScript(base + 'firebase-messaging-compat.js');
      });
    }
    return sdkPromise;
  }

  function getOrInitApp(config) {
    var existing = (window.firebase.apps || []).find(function (a) {
      return a && a.name === APP_NAME;
    });
    if (existing) return existing;
    return window.firebase.initializeApp(config, APP_NAME);
  }

  function isSupportedEnv() {
    return (
      typeof window !== 'undefined' &&
      'Notification' in window &&
      'serviceWorker' in navigator &&
      'PushManager' in window
    );
  }

  window.nicuFcm = {
    isSupported: function () {
      return isSupportedEnv();
    },

    registerToken: async function (configJson, vapidKey, requestPermission) {
      try {
        if (!isSupportedEnv()) {
          return JSON.stringify({ error: 'unsupported' });
        }
        var key = (vapidKey || '').trim();
        if (!key) {
          return JSON.stringify({ error: 'missing_vapid_key' });
        }
        var perm = Notification.permission;
        if (perm === 'default' && requestPermission) {
          perm = await Notification.requestPermission();
        }
        if (perm !== 'granted') {
          return JSON.stringify({ error: 'permission_' + perm });
        }

        await ensureFirebaseSdk();
        var supported = true;
        try {
          supported = await window.firebase.messaging.isSupported();
        } catch (_) {
          supported = isSupportedEnv();
        }
        if (!supported) {
          return JSON.stringify({ error: 'unsupported' });
        }

        var config = typeof configJson === 'string' ? JSON.parse(configJson) : configJson;
        var app = getOrInitApp(config);
        var messaging = window.firebase.messaging(app);

        // Register dedicated push SW at isolated scope so it never conflicts with Flutter's SW.
        var reg = await navigator.serviceWorker.register(SW_PATH, { scope: SW_SCOPE });
        await navigator.serviceWorker.ready.catch(function () {});

        var token = await messaging.getToken({
          vapidKey: key,
          serviceWorkerRegistration: reg,
        });

        if (!token) {
          return JSON.stringify({ error: 'empty_token' });
        }
        return JSON.stringify({ token: token });
      } catch (err) {
        var msg = (err && (err.message || err.code || String(err))) || 'unknown_error';
        return JSON.stringify({ error: msg });
      }
    },

    deleteToken: async function (configJson) {
      try {
        if (!isSupportedEnv()) return true;
        await ensureFirebaseSdk();
        var config = typeof configJson === 'string' ? JSON.parse(configJson) : configJson;
        var app = getOrInitApp(config);
        var messaging = window.firebase.messaging(app);
        await messaging.deleteToken();
        return true;
      } catch (_) {
        return false;
      }
    },
  };
})();
