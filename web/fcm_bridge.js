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

  function waitForActiveWorker(reg, timeoutMs) {
    if (reg.active && reg.active.state === 'activated') {
      return Promise.resolve(reg);
    }
    return new Promise(function (resolve) {
      var done = false;
      function finish() {
        if (done) return;
        done = true;
        resolve(reg);
      }
      var timer = setTimeout(finish, timeoutMs || 8000);
      var worker = reg.installing || reg.waiting || reg.active;
      if (!worker) {
        clearTimeout(timer);
        finish();
        return;
      }
      worker.addEventListener('statechange', function () {
        if (worker.state === 'activated' || worker.state === 'redundant') {
          clearTimeout(timer);
          finish();
        }
      });
    });
  }

  function withTimeout(promise, ms, label) {
    return Promise.race([
      promise,
      new Promise(function (_, reject) {
        setTimeout(function () {
          reject(new Error(label + ' timed out'));
        }, ms);
      }),
    ]);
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

        // Request permission FIRST while the user-tap gesture is still fresh.
        var perm = Notification.permission;
        if (perm === 'default' && requestPermission) {
          perm = await Notification.requestPermission();
        }
        if (perm !== 'granted') {
          return JSON.stringify({ error: 'permission_' + perm });
        }

        await withTimeout(ensureFirebaseSdk(), 12000, 'Loading Firebase Push SDK');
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

        // Register dedicated push SW at isolated scope and wait directly for THAT worker.
        var reg = await navigator.serviceWorker.register(SW_PATH, { scope: SW_SCOPE });
        await waitForActiveWorker(reg, 8000);

        var token = await withTimeout(
          messaging.getToken({
            vapidKey: key,
            serviceWorkerRegistration: reg,
          }),
          15000,
          'Getting push token'
        );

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
