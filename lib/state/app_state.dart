import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/auth_helpers.dart';
import '../core/platform/web_platform.dart' as web_platform;
import '../firebase_options.dart';
import '../models/department.dart';
import '../models/patient.dart';
import '../models/user_role.dart';

enum AppThemePreference {
  light('light', 'Light'),
  dark('dark', 'Dark (Night Shift)'),
  system('system', 'System');

  final String key;
  final String label;
  const AppThemePreference(this.key, this.label);

  static AppThemePreference fromString(String? raw) {
    final clean = (raw ?? '').trim().toLowerCase();
    for (final v in AppThemePreference.values) {
      if (v.key == clean) return v;
    }
    return AppThemePreference.light;
  }
}

enum AppColorTheme {
  emerald('emerald', 'Emerald green'),
  ocean('ocean', 'Ocean blue'),
  violet('violet', 'Royal violet'),
  rose('rose', 'Rose quartz'),
  teal('teal', 'Teal mint'),
  amber('amber', 'Warm amber');

  final String key;
  final String label;
  const AppColorTheme(this.key, this.label);

  static AppColorTheme fromString(String? raw) {
    final clean = (raw ?? '').trim().toLowerCase();
    for (final v in AppColorTheme.values) {
      if (v.key == clean) return v;
    }
    return AppColorTheme.violet;
  }
}

class AppState extends ChangeNotifier {
  static const defaultDeptId = defaultDepartmentId;
  static const defaultDeptName = 'NICU';
  static const _themePrefKey = 'app_theme_preference';
  static const _colorThemePrefKey = 'app_color_theme';
  static const _notifEnabledKey = 'pref_notifications_enabled';
  static const _soundsEnabledKey = 'pref_sounds_enabled';
  static const _kindWordsKey = 'pref_kind_words_enabled';
  static const _geminiKeyPref = 'pref_gemini_api_key';
  static const _onDutyPrefKey = 'pref_on_duty';
  static const _fcmTokenPrefKey = 'pref_fcm_token';
  static const _vapidKeyPrefKey = 'pref_push_vapid_key';
  static const _sendTestPushUrl =
      'https://us-central1-endorsment-46b2c.cloudfunctions.net/sendTestPush';
  static const _savedEmailPrefKey = 'saved_login_email';
  static const _bioEnabledPrefKey = 'biometric_enabled';
  static const _bioCredPrefKey = 'biometric_cred_id';
  static const _bioEmailPrefKey = 'biometric_email';
  static const _appPinHashPrefKey = 'app_pin_hash';
  static const _appPinSaltPrefKey = 'app_pin_salt';
  static const _autoLockMinPrefKey = 'app_auto_lock_minutes';

  static const List<String> _motivationalMessages = [
    'You are doing amazing work today. Every small check keeps a baby safer.',
    'Deep breath — stay focused, stay hydrated, and take pride in your care.',
    'Your team is lucky to have you on shift. One step at a time!',
    'Gentle hands, sharp mind — thank you for everything you do for these babies.',
    'Hard shifts pass, and the difference you make stays forever.',
  ];
  static const List<String> defaultLabNames = [
    'Hb',
    'HCT',
    'PLT',
    'TLC',
    'CRP',
    'Procal',
    'Na',
    'K',
    'Ca',
    'Creat',
    'Urea',
    'TSB',
    'DSB',
    'ALT',
    'AST',
    'Albumin',
  ];

  bool _started = false;
  bool _prefsLoaded = false;
  String? _uid;
  String _userName = '';
  UserRole _role = UserRole.nurse;
  bool _allDepts = false;
  List<String> _allowedDeptIds = const [defaultDeptId];
  final ValueNotifier<AppThemePreference> themeNotifier =
      ValueNotifier<AppThemePreference>(AppThemePreference.light);
  final ValueNotifier<AppColorTheme> colorThemeNotifier =
      ValueNotifier<AppColorTheme>(AppColorTheme.violet);
  AppThemePreference get themePreference => themeNotifier.value;
  AppColorTheme get colorTheme => colorThemeNotifier.value;

  bool notificationsEnabled = true;
  bool soundsEnabled = true;
  bool kindWordsEnabled = true;
  bool onDuty = true;
  String pushVapidKey = '';
  String fcmToken = '';
  String pushStatus = 'idle'; // idle|active|needs_key|denied|unsupported|off_duty|error
  String pushError = '';
  Future<bool>? _pushSyncFuture;
  bool _motivationSentThisSession = false;
  FollowUpAlert? liveBannerAlert;
  Timer? _liveBannerTimer;
  String savedLoginEmail = '';
  bool biometricEnabled = false;
  String biometricCredentialId = '';
  String biometricEmail = '';
  bool biometricLocked = false;
  String _appPinHash = '';
  String _appPinSalt = '';
  int autoLockMinutes = 5;
  bool appLocked = false;
  Timer? _idleLockTimer;
  bool get appPinEnabled => _appPinHash.isNotEmpty;
  String geminiApiKey = '';
  bool get hasGeminiApiKey => geminiApiKey.trim().isNotEmpty;
  String _lastDayKey = '';
  Timer? _midnightTimer;
  bool isOnline = web_platform.isBrowserOnline();
  String selectedDeptId = defaultDeptId;
  String _currentPageLabel = 'Patients';
  String _currentPatientId = '';

  List<Department> departments = const [
    Department(id: defaultDeptId, name: defaultDeptName, order: 0),
  ];
  List<String> labNames = List<String>.from(defaultLabNames);
  Map<int, String> tabLabelOverrides = {};
  Set<int> hiddenTabIndices = {};
  List<PresenceUser> onlineUsers = [];
  List<FollowUpAlert> activeAlerts = [];

  /// Map of `"patientId|key" -> lastSeenEpochMs`
  Map<String, int> _seenMap = {};
  final Set<String> _notifiedAlertIds = {};
  final Set<String> _dismissedAlertIds = {};

  SharedPreferences? _prefs;
  StreamSubscription? _userSub;
  StreamSubscription? _deptSub;
  StreamSubscription? _labsSub;
  StreamSubscription? _tabsSub;
  StreamSubscription? _pushSub;
  StreamSubscription? _presenceSub;
  Timer? _heartbeatTimer;
  Timer? _reminderTimer;
  web_platform.UnloadDisposer? _unloadDisposer;
  web_platform.UnloadDisposer? _connectivityDisposer;
  List<Map<String, dynamic>> _latestPatientsSnapshot = [];

  /// Optional callback invoked on browser `beforeunload` to flush pending edits.
  VoidCallback? onBeforeUnload;

  /// Optional callback invoked when browser transitions from offline -> online.
  VoidCallback? onReconnected;

  Future<void> loadPreferences() async {
    if (_prefsLoaded) return;
    _prefsLoaded = true;
    try {
      _prefs ??= await SharedPreferences.getInstance();
      themeNotifier.value =
          AppThemePreference.fromString(_prefs!.getString(_themePrefKey));
      colorThemeNotifier.value =
          AppColorTheme.fromString(_prefs!.getString(_colorThemePrefKey));
      notificationsEnabled = _prefs!.getBool(_notifEnabledKey) ?? true;
      soundsEnabled = _prefs!.getBool(_soundsEnabledKey) ?? true;
      kindWordsEnabled = _prefs!.getBool(_kindWordsKey) ?? true;
      onDuty = _prefs!.getBool(_onDutyPrefKey) ?? true;
      pushVapidKey = _prefs!.getString(_vapidKeyPrefKey) ?? '';
      fcmToken = _prefs!.getString(_fcmTokenPrefKey) ?? '';
      geminiApiKey = _prefs!.getString(_geminiKeyPref) ?? '';
      savedLoginEmail = _prefs!.getString(_savedEmailPrefKey) ?? '';
      biometricEnabled = _prefs!.getBool(_bioEnabledPrefKey) ?? false;
      biometricCredentialId = _prefs!.getString(_bioCredPrefKey) ?? '';
      biometricEmail = _prefs!.getString(_bioEmailPrefKey) ?? '';
      biometricLocked = biometricEnabled && biometricCredentialId.isNotEmpty;
      _appPinHash = _prefs!.getString(_appPinHashPrefKey) ?? '';
      _appPinSalt = _prefs!.getString(_appPinSaltPrefKey) ?? '';
      autoLockMinutes = _prefs!.getInt(_autoLockMinPrefKey) ?? 5;
      if (_appPinHash.isNotEmpty) appLocked = true;
    } catch (_) {}
    _lastDayKey = _todayIso();
    _scheduleMidnightRefresh();
    isOnline = web_platform.isBrowserOnline();
    _connectivityDisposer ??=
        web_platform.registerConnectivityListeners(_handleConnectivityChange);
    notifyListeners();
  }

  void _handleConnectivityChange(bool online) {
    if (isOnline == online) return;
    final wasOffline = !isOnline;
    isOnline = online;
    notifyListeners();
    if (wasOffline && online) {
      onReconnected?.call();
      _updatePresence(online: true);
    }
  }

  Future<void> setThemePreference(AppThemePreference next) async {
    if (themeNotifier.value == next) return;
    themeNotifier.value = next;
    notifyListeners();
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs!.setString(_themePrefKey, next.key);
    } catch (_) {}
  }

  Future<void> setColorTheme(AppColorTheme next) async {
    if (colorThemeNotifier.value == next) return;
    colorThemeNotifier.value = next;
    notifyListeners();
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs!.setString(_colorThemePrefKey, next.key);
    } catch (_) {}
  }

  Future<void> setNotificationsEnabled(bool enabled) async {
    notificationsEnabled = enabled;
    notifyListeners();
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs!.setBool(_notifEnabledKey, enabled);
    } catch (_) {}
    if (enabled && onDuty) {
      unawaited(syncFcmToken(requestPermission: true));
    } else {
      unawaited(_unregisterFcmToken());
    }
  }

  Future<void> setSoundsEnabled(bool enabled) async {
    soundsEnabled = enabled;
    notifyListeners();
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs!.setBool(_soundsEnabledKey, enabled);
    } catch (_) {}
  }

  Future<void> setKindWordsEnabled(bool enabled) async {
    kindWordsEnabled = enabled;
    notifyListeners();
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs!.setBool(_kindWordsKey, enabled);
    } catch (_) {}
  }

  Future<void> saveLoginEmail(String? emailValue) async {
    final cleaned = (emailValue ?? '').trim();
    savedLoginEmail = cleaned;
    notifyListeners();
    try {
      _prefs ??= await SharedPreferences.getInstance();
      if (cleaned.isEmpty) {
        await _prefs!.remove(_savedEmailPrefKey);
      } else {
        await _prefs!.setString(_savedEmailPrefKey, cleaned);
      }
    } catch (_) {}
  }

  Future<bool> enableBiometric({
    required String userId,
    required String userEmail,
  }) async {
    final credId = await web_platform.registerBiometricCredential(
      userId: userId,
      userEmail: userEmail,
    );
    if (credId == null || credId.isEmpty) return false;
    biometricEnabled = true;
    biometricCredentialId = credId;
    biometricEmail = userEmail;
    biometricLocked = false;
    notifyListeners();
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs!.setBool(_bioEnabledPrefKey, true);
      await _prefs!.setString(_bioCredPrefKey, credId);
      await _prefs!.setString(_bioEmailPrefKey, userEmail);
    } catch (_) {}
    return true;
  }

  Future<void> disableBiometric() async {
    biometricEnabled = false;
    biometricCredentialId = '';
    biometricEmail = '';
    biometricLocked = false;
    notifyListeners();
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs!.setBool(_bioEnabledPrefKey, false);
      await _prefs!.remove(_bioCredPrefKey);
      await _prefs!.remove(_bioEmailPrefKey);
    } catch (_) {}
  }

  Future<bool> unlockWithBiometric() async {
    if (!biometricEnabled || biometricCredentialId.isEmpty) {
      biometricLocked = false;
      notifyListeners();
      return true;
    }
    final ok = await web_platform.verifyBiometricCredential(
      biometricCredentialId,
    );
    if (ok) {
      biometricLocked = false;
      notifyListeners();
    }
    return ok;
  }

  /// Salted pure-Dart FNV/mixing hash so app PIN is never stored in plaintext.
  static String hashPin(String pin, String salt) {
    final input = '$salt::$pin::nicu_endorse_v1'.codeUnits;
    var h1 = 0x811c9dc5;
    var h2 = 0x9e3779b9;
    for (var round = 0; round < 64; round++) {
      for (final c in input) {
        h1 ^= (c + round);
        h1 = (h1 * 0x01000193) & 0xffffffff;
        h2 ^= (h1 ^ (c * 31 + round));
        h2 = ((h2 << 7) | (h2 >> 25)) & 0xffffffff;
        h2 = (h2 * 0x85ebca6b) & 0xffffffff;
      }
    }
    return '${h1.toRadixString(16).padLeft(8, '0')}${h2.toRadixString(16).padLeft(8, '0')}';
  }

  Future<void> setAppPin(String pin) async {
    final cleaned = pin.trim();
    if (cleaned.length < 4) return;
    final salt = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    final hash = hashPin(cleaned, salt);
    _appPinSalt = salt;
    _appPinHash = hash;
    appLocked = false;
    notifyListeners();
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs!.setString(_appPinSaltPrefKey, salt);
      await _prefs!.setString(_appPinHashPrefKey, hash);
    } catch (_) {}
    recordUserActivity();
  }

  Future<void> removeAppPin() async {
    _appPinSalt = '';
    _appPinHash = '';
    appLocked = false;
    _idleLockTimer?.cancel();
    notifyListeners();
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs!.remove(_appPinSaltPrefKey);
      await _prefs!.remove(_appPinHashPrefKey);
    } catch (_) {}
  }

  bool verifyAppPin(String pin) {
    if (!appPinEnabled) return true;
    final ok = hashPin(pin.trim(), _appPinSalt) == _appPinHash;
    if (ok) {
      appLocked = false;
      biometricLocked = false;
      notifyListeners();
      recordUserActivity();
    }
    return ok;
  }

  Future<void> setAutoLockMinutes(int minutes) async {
    autoLockMinutes = minutes;
    notifyListeners();
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs!.setInt(_autoLockMinPrefKey, minutes);
    } catch (_) {}
    recordUserActivity();
  }

  void lockAppNow() {
    if (!appPinEnabled && !biometricEnabled) return;
    _idleLockTimer?.cancel();
    if (appPinEnabled) appLocked = true;
    if (biometricEnabled) biometricLocked = true;
    notifyListeners();
  }

  void recordUserActivity() {
    _idleLockTimer?.cancel();
    if (autoLockMinutes <= 0) return;
    if (!appPinEnabled && !biometricEnabled) return;
    if (appLocked || biometricLocked) return;
    _idleLockTimer = Timer(Duration(minutes: autoLockMinutes), () {
      lockAppNow();
    });
  }

  void unlockBypassForSignOut() {
    _idleLockTimer?.cancel();
    biometricLocked = false;
    appLocked = false;
    notifyListeners();
  }

  String get _webFirebaseConfigJson {
    final opts = DefaultFirebaseOptions.web;
    return jsonEncode({
      'apiKey': opts.apiKey,
      'appId': opts.appId,
      'messagingSenderId': opts.messagingSenderId,
      'projectId': opts.projectId,
      'authDomain': opts.authDomain,
      'storageBucket': opts.storageBucket,
      'measurementId': opts.measurementId,
    });
  }

  Future<void> savePushVapidKey(String rawKey) async {
    final clean = rawKey.trim();
    pushVapidKey = clean;
    notifyListeners();
    try {
      _prefs ??= await SharedPreferences.getInstance();
      if (clean.isEmpty) {
        await _prefs!.remove(_vapidKeyPrefKey);
      } else {
        await _prefs!.setString(_vapidKeyPrefKey, clean);
      }
    } catch (_) {}
    try {
      await FirebaseFirestore.instance.collection('settings').doc('push').set({
        'vapidKey': clean,
        'enabled': clean.isNotEmpty,
        'updatedBy': currentUserName,
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
      }, SetOptions(merge: true));
    } catch (_) {}
    if (clean.isNotEmpty && onDuty && notificationsEnabled) {
      await syncFcmToken(requestPermission: false);
    } else if (clean.isEmpty) {
      pushStatus = 'needs_key';
      notifyListeners();
    }
  }

  Future<void> _syncOnDutyDoc(bool value) async {
    if (_uid == null || _uid!.isEmpty) return;
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(_uid)
          .set({'onDuty': value}, SetOptions(merge: true));
    } catch (_) {}
  }

  Future<void> _unregisterFcmToken({String? uidOverride}) async {
    final prevToken = fcmToken;
    final uid = uidOverride ?? _uid;
    fcmToken = '';
    pushStatus = onDuty ? 'idle' : 'off_duty';
    pushError = '';
    notifyListeners();
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs!.remove(_fcmTokenPrefKey);
    } catch (_) {}
    if (uid != null && uid.isNotEmpty && prevToken.isNotEmpty) {
      try {
        await FirebaseFirestore.instance.collection('users').doc(uid).set({
          'fcmTokens': FieldValue.arrayRemove([prevToken]),
          'fcmUpdatedAt': DateTime.now().millisecondsSinceEpoch,
        }, SetOptions(merge: true));
      } catch (_) {}
    }
  }

  Future<bool> syncFcmToken({bool requestPermission = false}) async {
    if (_pushSyncFuture != null) {
      final prevOk = await _pushSyncFuture!;
      // If caller explicitly tapped "Enable on Phone" and the background run
      // didn't obtain a token, run once more with permission prompt enabled.
      if (prevOk || !requestPermission) return prevOk;
    }
    final future = _runSyncFcmToken(requestPermission: requestPermission);
    _pushSyncFuture = future;
    try {
      return await future;
    } finally {
      if (identical(_pushSyncFuture, future)) {
        _pushSyncFuture = null;
      }
    }
  }

  Future<bool> _runSyncFcmToken({required bool requestPermission}) async {
    if (!onDuty || !notificationsEnabled) {
      pushStatus = 'off_duty';
      pushError = '';
      notifyListeners();
      return false;
    }
    if (!web_platform.isPushSupported()) {
      pushStatus = 'unsupported';
      pushError = 'This browser does not support Web Push notifications.';
      notifyListeners();
      return false;
    }
    if (pushVapidKey.trim().isEmpty) {
      pushStatus = 'needs_key';
      pushError = '';
      notifyListeners();
      return false;
    }

    try {
      final res = await web_platform.registerFcmWebToken(
        firebaseConfigJson: _webFirebaseConfigJson,
        vapidKey: pushVapidKey.trim(),
        requestPermission: requestPermission,
      );
      if (res.token != null && res.token!.isNotEmpty) {
        fcmToken = res.token!;
        pushStatus = 'active';
        pushError = '';
        try {
          _prefs ??= await SharedPreferences.getInstance();
          await _prefs!.setString(_fcmTokenPrefKey, fcmToken);
        } catch (_) {}
        if (_uid != null && _uid!.isNotEmpty) {
          try {
            await FirebaseFirestore.instance
                .collection('users')
                .doc(_uid)
                .set({
              'onDuty': true,
              'fcmTokens': FieldValue.arrayUnion([fcmToken]),
              'fcmUpdatedAt': DateTime.now().millisecondsSinceEpoch,
            }, SetOptions(merge: true));
          } catch (e) {
            pushError = 'Token saved locally but Firestore sync failed: $e';
          }
        }
        notifyListeners();
        return true;
      }

      final err = res.error ?? 'unknown_error';
      if (err == 'permission_denied') {
        pushStatus = 'denied';
        pushError = 'Notifications are blocked. Open browser Site Settings → Notifications → Allow.';
      } else if (err == 'permission_default') {
        pushStatus = 'idle';
        pushError = requestPermission
            ? 'Please tap "Allow" on the notification popup (or allow Notifications in browser Site Settings).'
            : '';
      } else if (err == 'unsupported') {
        pushStatus = 'unsupported';
        pushError = 'This browser does not support Web Push notifications.';
      } else if (err == 'missing_vapid_key') {
        pushStatus = 'needs_key';
        pushError = '';
      } else {
        pushStatus = 'error';
        pushError = err;
      }
      notifyListeners();
      return false;
    } catch (e) {
      pushStatus = 'error';
      pushError = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<String?> sendServerTestPush() async {
    final user = _authUser;
    if (user == null) return 'Sign in first.';
    if (!onDuty) return 'Turn On Duty ON first.';
    if (fcmToken.isEmpty) {
      final ok = await syncFcmToken(requestPermission: true);
      if (!ok) {
        return pushStatus == 'needs_key'
            ? 'Paste the Firebase Web Push VAPID Key first.'
            : (pushError.isNotEmpty
                ? pushError
                : 'Enable phone notification permission first.');
      }
    }
    try {
      final idToken = await user.getIdToken();
      if (idToken == null || idToken.isEmpty) return 'Could not verify session.';
      final resp = await web_platform.postJsonWithAuth(
        _sendTestPushUrl,
        '{}',
        idToken,
      );
      if (resp.status == 200) return null;
      if (resp.status == 0) {
        return 'Server push endpoint is available on web once Functions are deployed.';
      }
      return 'Server push failed (${resp.status}): ${resp.body}';
    } catch (e) {
      return 'Deploy Firebase Functions first to send closed-app pushes ($e)';
    }
  }

  Future<void> setOnDuty(bool value) async {
    onDuty = value;
    notifyListeners();
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs!.setBool(_onDutyPrefKey, value);
    } catch (_) {}
    // Sync onDuty flag to Firestore so FCM Cloud Function targets only On Duty staff.
    await _syncOnDutyDoc(value);
    if (value) {
      if (notificationsEnabled) {
        unawaited(syncFcmToken(requestPermission: true));
      }
      if (notificationsEnabled && kindWordsEnabled) {
        unawaited(sendMotivationalNotification(force: true));
      }
    } else {
      await _unregisterFcmToken();
    }
  }

  String get currentMotivationalMessage {
    final dayIdx = DateTime.now().day % _motivationalMessages.length;
    return _motivationalMessages[dayIdx];
  }

  Future<void> sendMotivationalNotification({bool force = false}) async {
    if (!notificationsEnabled || !kindWordsEnabled) return;
    if (!force && _motivationSentThisSession) return;
    _motivationSentThisSession = true;
    final msg = currentMotivationalMessage;
    await web_platform.showBrowserNotification(
      title: 'Good shift, $currentUserName',
      body: msg,
      tag: 'motivation_${DateTime.now().day}',
    );
  }

  void dismissLiveBanner() {
    _liveBannerTimer?.cancel();
    _liveBannerTimer = null;
    if (liveBannerAlert != null) {
      liveBannerAlert = null;
      notifyListeners();
    }
  }

  void notifyRemoteChange({
    required String patientId,
    required String patientName,
    required String fieldLabel,
    required String editorName,
    required int atMs,
  }) {
    if (!onDuty || !notificationsEnabled) return;
    final alertId = 'chg_${patientId}_${fieldLabel}_$atMs';
    if (_notifiedAlertIds.contains(alertId)) return;
    _notifiedAlertIds.add(alertId);
    _saveLocalNotified();

    final alert = FollowUpAlert(
      id: alertId,
      patientId: patientId,
      patientName: patientName,
      note: '$editorName updated $fieldLabel',
      dueAtMs: atMs,
      remindBeforeMin: 0,
      createdBy: editorName,
    );
    activeAlerts = [alert, ...activeAlerts.take(24)];
    liveBannerAlert = alert;
    _liveBannerTimer?.cancel();
    _liveBannerTimer = Timer(const Duration(seconds: 5), () {
      liveBannerAlert = null;
      notifyListeners();
    });
    notifyListeners();

    if (soundsEnabled) {
      web_platform.playNotificationSound();
    }
    unawaited(web_platform.showBrowserNotification(
      title: '$patientName · $fieldLabel',
      body: 'Updated by $editorName',
      tag: 'change_${patientId}_$atMs',
      withSound: soundsEnabled,
    ));
  }

  Future<void> setGeminiApiKey(String key) async {
    geminiApiKey = key.trim();
    notifyListeners();
    try {
      _prefs ??= await SharedPreferences.getInstance();
      if (geminiApiKey.isEmpty) {
        await _prefs!.remove(_geminiKeyPref);
      } else {
        await _prefs!.setString(_geminiKeyPref, geminiApiKey);
      }
    } catch (_) {}
  }

  Future<void> sendTestNotification() async {
    await web_platform.showBrowserNotification(
      title: 'Nursing Endorsement · Test',
      body: 'Notifications are working! Daily weight reminder fires at 11:00 AM.',
      tag: 'test_notif_${DateTime.now().millisecondsSinceEpoch}',
    );
  }

  String _todayIso([DateTime? dt]) {
    final d = dt ?? DateTime.now();
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  void _scheduleMidnightRefresh() {
    _midnightTimer?.cancel();
    final now = DateTime.now();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1, 0, 0, 5);
    final wait = nextMidnight.difference(now);
    _midnightTimer = Timer(wait, () {
      _lastDayKey = _todayIso();
      notifyListeners();
      _evaluateFollowUpReminders();
      _scheduleMidnightRefresh();
    });
  }

  Future<void> toggleDarkMode() async {
    final next = themePreference == AppThemePreference.dark
        ? AppThemePreference.light
        : AppThemePreference.dark;
    await setThemePreference(next);
  }

  User? get _authUser {
    try {
      return FirebaseAuth.instance.currentUser;
    } catch (_) {
      return null;
    }
  }

  String get currentUid => _authUser?.uid ?? '';
  String get currentEmail => _authUser?.email ?? '';

  UserRole get currentRole =>
      isBootstrapAdmin(_authUser) ? UserRole.admin : _role;

  bool get isAdmin => currentRole.canManageUsers;
  bool get canManageUsers => currentRole.canManageUsers;
  bool get canManageDepartments => currentRole.canManageDepartments;
  bool get canEditPatients => currentRole.canEditPatients;
  bool get canArchivePatients => currentRole.canArchivePatients;
  bool get canDeletePatients => currentRole.canDeletePatients;
  bool get isReadOnly => currentRole.isReadOnly;

  bool get allDeptsAccess => isAdmin || _allDepts;

  List<String> get allowedDeptIds =>
      allDeptsAccess ? departments.map((d) => d.id).toList() : _allowedDeptIds;

  List<Department> get accessibleDepartments {
    if (allDeptsAccess) return departments;
    final allowed = _allowedDeptIds.toSet();
    return departments.where((d) => allowed.contains(d.id)).toList();
  }

  bool canAccessDepartment(String deptId) {
    if (allDeptsAccess) return true;
    final normalized = deptId.trim().isEmpty ? defaultDeptId : deptId.trim();
    return _allowedDeptIds.contains(normalized);
  }

  /// Stable signature used by [PatientStore] to re-subscribe when department
  /// access changes for the signed-in user.
  String get departmentScopeKey {
    if (allDeptsAccess) return '*';
    final sorted = [..._allowedDeptIds]..sort();
    return sorted.join(',');
  }

  /// Pure helper for resolving effective department access from a user document.
  static ({bool allDepts, List<String> allowedDepts}) resolveDepartmentAccess(
    Map<String, dynamic>? userData, {
    required UserRole role,
    required bool isBootstrapAdmin,
  }) {
    if (isBootstrapAdmin || role == UserRole.admin) {
      return (allDepts: true, allowedDepts: const []);
    }
    if (userData == null) {
      return (allDepts: false, allowedDepts: const [defaultDeptId]);
    }
    if (userData['allDepts'] == true) {
      return (allDepts: true, allowedDepts: const []);
    }
    final rawAllowed = userData['allowedDepts'];
    if (rawAllowed is List) {
      final cleaned = rawAllowed
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toSet()
          .toList();
      return (allDepts: false, allowedDepts: cleaned);
    }
    // Legacy approved accounts without explicit `allowedDepts` default to NICU.
    if (userData['approved'] == true) {
      return (allDepts: false, allowedDepts: const [defaultDeptId]);
    }
    return (allDepts: false, allowedDepts: const []);
  }

  String get currentUserName {
    if (_userName.trim().isNotEmpty) return _userName.trim();
    final dn = FirebaseAuth.instance.currentUser?.displayName ?? '';
    if (dn.trim().isNotEmpty) return dn.trim();
    final email = currentEmail;
    if (email.contains('@')) return email.split('@').first;
    return 'Staff';
  }

  String get currentInitial =>
      currentUserName.isNotEmpty ? currentUserName[0].toUpperCase() : 'U';

  String get selectedDeptName => departmentName(selectedDeptId);

  String departmentName(String deptId) {
    for (final d in departments) {
      if (d.id == deptId) return d.name;
    }
    return defaultDeptName;
  }

  String get notificationPermission => web_platform.getNotificationPermission();

  Future<String> requestNotificationPermission() async {
    final result = await web_platform.requestNotificationPermission();
    notifyListeners();
    return result;
  }

  Future<void> startForUser(User user) async {
    if (_started && _uid == user.uid) return;
    await stop();
    _started = true;
    _uid = user.uid;
    _role = isBootstrapAdmin(user) ? UserRole.admin : UserRole.nurse;
    _allDepts = _role == UserRole.admin;
    _allowedDeptIds =
        _allDepts ? const [] : const [defaultDeptId];

    _prefs = await SharedPreferences.getInstance();
    _loadLocalSeen();
    _loadLocalNotified();

    final db = FirebaseFirestore.instance;

    // 1. User profile, RBAC role, department access & seen state
    _userSub = db.collection('users').doc(user.uid).snapshots().listen((doc) {
      final data = doc.data();
      if (data != null) {
        final name = (data['name'] ?? '').toString().trim();
        if (name.isNotEmpty) _userName = name;
        _role = UserRole.fromString(
          data['role']?.toString(),
          isBootstrapAdmin: isBootstrapAdmin(user),
        );
        final access = resolveDepartmentAccess(
          data,
          role: _role,
          isBootstrapAdmin: isBootstrapAdmin(user),
        );
        _allDepts = access.allDepts;
        _allowedDeptIds = access.allowedDepts;

        final rawSeen = data['seen'];
        if (rawSeen is Map) {
          for (final entry in rawSeen.entries) {
            final ms = int.tryParse(entry.value.toString()) ?? 0;
            final key = entry.key.toString();
            final prev = _seenMap[key] ?? 0;
            if (ms > prev) _seenMap[key] = ms;
          }
          _saveLocalSeen();
        }
      } else {
        _role = isBootstrapAdmin(user) ? UserRole.admin : UserRole.nurse;
        _allDepts = _role == UserRole.admin;
        _allowedDeptIds =
            _allDepts ? const [] : const [defaultDeptId];
      }
      _ensureSelectedDeptAccessible();
      notifyListeners();
    }, onError: (_) {});

    // 2. Departments
    _deptSub = db.collection('departments').snapshots().listen((snap) {
      final list = <Department>[
        for (final doc in snap.docs)
          Department(
            id: doc.id,
            name: (doc.data()['name'] ?? doc.id).toString(),
            order: (doc.data()['order'] is num)
                ? (doc.data()['order'] as num).toInt()
                : 10,
          ),
      ];
      if (!list.any((d) => d.id == defaultDeptId)) {
        list.insert(
          0,
          const Department(id: defaultDeptId, name: defaultDeptName, order: 0),
        );
      }
      list.sort((a, b) {
        final o = a.order.compareTo(b.order);
        return o != 0
            ? o
            : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
      departments = list;
      _ensureSelectedDeptAccessible();
      notifyListeners();
    }, onError: (_) {
      departments = const [
        Department(id: defaultDeptId, name: defaultDeptName, order: 0),
      ];
      _ensureSelectedDeptAccessible();
      notifyListeners();
    });

    // 3. Presence
    _presenceSub = db.collection('presence').snapshots().listen((snap) {
      final list = <PresenceUser>[];
      for (final doc in snap.docs) {
        final d = doc.data();
        final roleKey = d['role']?.toString();
        final u = PresenceUser(
          uid: (d['uid'] ?? doc.id).toString(),
          name: (d['name'] ?? d['email'] ?? 'Staff').toString(),
          email: (d['email'] ?? '').toString(),
          deptId: (d['deptId'] ?? defaultDeptId).toString(),
          deptName: (d['deptName'] ?? defaultDeptName).toString(),
          pageLabel: (d['pageLabel'] ?? 'Patients').toString(),
          patientId: (d['patientId'] ?? '').toString(),
          roleLabel: roleKey == null || roleKey.isEmpty
              ? ''
              : UserRole.fromString(roleKey).label,
          lastSeenMs: (d['lastSeenMs'] is num)
              ? (d['lastSeenMs'] as num).toInt()
              : int.tryParse('${d['lastSeenMs']}') ?? 0,
          online: d['online'] == true,
        );
        if (u.isActive) list.add(u);
      }
      list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      onlineUsers = list;
      notifyListeners();
    }, onError: (_) {});

    _updatePresence(online: true);
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      _updatePresence(online: true);
    });

    _unloadDisposer = web_platform.registerBeforeUnload(() {
      onBeforeUnload?.call();
      _updatePresence(online: false);
    });

    // 4. Custom lab test names
    _labsSub = db.collection('settings').doc('labs').snapshots().listen((doc) {
      final data = doc.data();
      if (data != null && data['names'] is List) {
        final loaded = <String>[
          for (final item in (data['names'] as List))
            if (item.toString().trim().isNotEmpty) item.toString().trim(),
        ];
        if (loaded.isNotEmpty) {
          labNames = loaded;
          _prefs?.setStringList('custom_lab_names', labNames);
          notifyListeners();
        }
      }
    }, onError: (_) {
      final cached = _prefs?.getStringList('custom_lab_names');
      if (cached != null && cached.isNotEmpty) {
        labNames = cached;
        notifyListeners();
      }
    });

    // 5. Custom tab icon labels / visibility
    _tabsSub = db.collection('settings').doc('tabs').snapshots().listen((doc) {
      final data = doc.data();
      if (data != null) {
        final nextLabels = <int, String>{};
        if (data['labels'] is Map) {
          for (final e in (data['labels'] as Map).entries) {
            final idx = int.tryParse(e.key.toString());
            final val = e.value?.toString().trim() ?? '';
            if (idx != null && val.isNotEmpty) nextLabels[idx] = val;
          }
        }
        final nextHidden = <int>{};
        if (data['hidden'] is List) {
          for (final item in (data['hidden'] as List)) {
            final idx = int.tryParse(item.toString());
            if (idx != null && idx != 0) nextHidden.add(idx);
          }
        }
        tabLabelOverrides = nextLabels;
        hiddenTabIndices = nextHidden;
        _saveLocalTabPrefs();
        notifyListeners();
      }
    }, onError: (_) {
      _loadLocalTabPrefs();
      notifyListeners();
    });

    // 6. Background Web Push settings (shared VAPID key) & initial On-Duty sync
    unawaited(_syncOnDutyDoc(onDuty));
    _pushSub = db.collection('settings').doc('push').snapshots().listen((doc) {
      final data = doc.data();
      final remoteKey = (data?['vapidKey'] ?? '').toString().trim();
      if (remoteKey.isNotEmpty) {
        pushVapidKey = remoteKey;
        _prefs?.setString(_vapidKeyPrefKey, remoteKey);
      }
      if (onDuty && notificationsEnabled) {
        unawaited(syncFcmToken(requestPermission: false));
      } else {
        pushStatus = 'off_duty';
        notifyListeners();
      }
    }, onError: (_) {
      if (onDuty && notificationsEnabled) {
        unawaited(syncFcmToken(requestPermission: false));
      }
    });

    // 7. Follow Up reminder ticker
    _reminderTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      _evaluateFollowUpReminders();
    });
  }

  String tabLabel(int index, String defaultLabel) =>
      tabLabelOverrides[index] ?? defaultLabel;

  bool isTabHidden(int index) => index != 0 && hiddenTabIndices.contains(index);

  void _loadLocalTabPrefs() {
    try {
      final raw = _prefs?.getString('custom_tab_prefs');
      if (raw == null) return;
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final nextLabels = <int, String>{};
        if (decoded['labels'] is Map) {
          for (final e in (decoded['labels'] as Map).entries) {
            final idx = int.tryParse(e.key.toString());
            final val = e.value?.toString().trim() ?? '';
            if (idx != null && val.isNotEmpty) nextLabels[idx] = val;
          }
        }
        final nextHidden = <int>{};
        if (decoded['hidden'] is List) {
          for (final item in (decoded['hidden'] as List)) {
            final idx = int.tryParse(item.toString());
            if (idx != null && idx != 0) nextHidden.add(idx);
          }
        }
        tabLabelOverrides = nextLabels;
        hiddenTabIndices = nextHidden;
      }
    } catch (_) {}
  }

  Future<void> _saveLocalTabPrefs() async {
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs!.setString(
        'custom_tab_prefs',
        jsonEncode({
          'labels': {
            for (final e in tabLabelOverrides.entries) '${e.key}': e.value,
          },
          'hidden': hiddenTabIndices.toList()..sort(),
        }),
      );
    } catch (_) {}
  }

  Future<void> _persistTabPrefs() async {
    await _saveLocalTabPrefs();
    notifyListeners();
    try {
      await FirebaseFirestore.instance.collection('settings').doc('tabs').set({
        'labels': {
          for (final e in tabLabelOverrides.entries) '${e.key}': e.value,
        },
        'hidden': hiddenTabIndices.toList()..sort(),
        'updatedBy': currentUserName,
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  Future<void> renameTab(int index, String newName) async {
    if (!canEditPatients) return;
    final clean = newName.trim();
    final next = Map<int, String>.from(tabLabelOverrides);
    if (clean.isEmpty) {
      next.remove(index);
    } else {
      next[index] = clean;
    }
    tabLabelOverrides = next;
    await _persistTabPrefs();
  }

  Future<void> setTabHidden(int index, bool hidden) async {
    if (!canEditPatients || index == 0) return;
    final next = Set<int>.from(hiddenTabIndices);
    if (hidden) {
      next.add(index);
    } else {
      next.remove(index);
    }
    hiddenTabIndices = next;
    await _persistTabPrefs();
  }

  Future<void> resetTabCustomization() async {
    if (!canEditPatients) return;
    tabLabelOverrides = {};
    hiddenTabIndices = {};
    await _persistTabPrefs();
  }

  Future<String?> addLabName(String rawName) async {
    if (!canEditPatients) {
      return 'Read-only role (${currentRole.label}) cannot modify lab tests.';
    }
    final clean = rawName.trim().replaceAll('|', '/');
    if (clean.isEmpty) return 'Enter a lab test name';
    if (labNames.any((x) => x.toLowerCase() == clean.toLowerCase())) {
      return 'Lab test "$clean" already exists';
    }
    labNames = [...labNames, clean];
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs!.setStringList('custom_lab_names', labNames);
    } catch (_) {}
    notifyListeners();
    try {
      await FirebaseFirestore.instance.collection('settings').doc('labs').set({
        'names': labNames,
        'updatedBy': currentUserName,
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
      }, SetOptions(merge: true));
    } catch (_) {}
    return null;
  }

  Future<String?> removeLabName(String name) async {
    if (!canEditPatients) {
      return 'Read-only role (${currentRole.label}) cannot modify lab tests.';
    }
    labNames = labNames.where((x) => x != name).toList();
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs!.setStringList('custom_lab_names', labNames);
    } catch (_) {}
    notifyListeners();
    try {
      await FirebaseFirestore.instance.collection('settings').doc('labs').set({
        'names': labNames,
        'updatedBy': currentUserName,
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
      }, SetOptions(merge: true));
    } catch (_) {}
    return null;
  }

  Future<void> stop() async {
    if (_started && _uid != null) {
      await _unregisterFcmToken(uidOverride: _uid);
      await _updatePresence(online: false, uidOverride: _uid);
    }
    _started = false;
    _uid = null;
    _userName = '';
    _role = UserRole.nurse;
    _allDepts = false;
    _allowedDeptIds = const [defaultDeptId];
    _seenMap = {};
    onlineUsers = [];
    activeAlerts = [];
    _latestPatientsSnapshot = [];
    await _userSub?.cancel();
    await _deptSub?.cancel();
    await _labsSub?.cancel();
    await _tabsSub?.cancel();
    await _pushSub?.cancel();
    await _presenceSub?.cancel();
    _heartbeatTimer?.cancel();
    _reminderTimer?.cancel();
    _midnightTimer?.cancel();
    _liveBannerTimer?.cancel();
    _idleLockTimer?.cancel();
    liveBannerAlert = null;
    _unloadDisposer?.call();
    _unloadDisposer = null;
  }

  /// Updates the signed-in user's display name in Firebase Auth, Firestore, and presence.
  /// Returns `null` on success, or a user-facing error message if saving fails.
  Future<String?> updateDisplayName(String name) async {
    final clean = name.trim();
    if (clean.isEmpty) return 'Display name cannot be empty';
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return 'Not signed in';

    final previousName = _userName;
    _userName = clean;
    String? errorMessage;
    try {
      await user.updateDisplayName(clean);
    } catch (e) {
      errorMessage = 'Could not update profile name: $e';
    }
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .set({'name': clean, 'email': user.email}, SetOptions(merge: true));
    } catch (e) {
      errorMessage ??= 'Could not save display name to database: $e';
    }

    if (errorMessage != null) {
      _userName = previousName;
      notifyListeners();
      return errorMessage;
    }

    await _updatePresence(online: true);
    notifyListeners();
    return null;
  }

  Future<String?> updateUserRole(String targetUid, UserRole newRole) async {
    if (!canManageUsers) return 'Only admins can change staff roles';
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(targetUid)
          .set({'role': newRole.storageKey}, SetOptions(merge: true));
      return null;
    } catch (e) {
      return 'Could not update role: $e';
    }
  }

  Future<String?> updateUserDepartmentAccess(
    String targetUid, {
    required bool allDepts,
    required List<String> allowedDepts,
  }) async {
    if (!canManageUsers) return 'Only admins can change department access';
    final cleaned = allowedDepts
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList();
    try {
      await FirebaseFirestore.instance.collection('users').doc(targetUid).set({
        'allDepts': allDepts,
        'allowedDepts': allDepts ? <String>[] : cleaned,
      }, SetOptions(merge: true));
      return null;
    } catch (e) {
      return 'Could not update department access: $e';
    }
  }

  void _ensureSelectedDeptAccessible() {
    final accessible = accessibleDepartments;
    if (accessible.isEmpty) return;
    if (!accessible.any((d) => d.id == selectedDeptId)) {
      selectedDeptId = accessible.first.id;
    }
  }

  void selectDepartment(String deptId) {
    if (!canAccessDepartment(deptId)) return;
    if (selectedDeptId == deptId) return;
    selectedDeptId = deptId;
    _currentPageLabel = 'Patients ($selectedDeptName)';
    _currentPatientId = '';
    _updatePresence(online: true);
    notifyListeners();
  }

  Future<String?> deleteDepartment(String deptId) async {
    if (!canManageDepartments) return 'Only admins can delete departments';
    if (deptId == defaultDeptId) {
      return 'Cannot delete the default NICU department';
    }
    try {
      await FirebaseFirestore.instance
          .collection('departments')
          .doc(deptId)
          .delete();
      if (selectedDeptId == deptId) {
        selectedDeptId = defaultDeptId;
        _currentPageLabel = 'Patients ($selectedDeptName)';
        _updatePresence(online: true);
      }
      notifyListeners();
      return null;
    } catch (e) {
      return 'Could not delete department: $e';
    }
  }

  Future<String?> addDepartment(String rawName) async {
    if (!canManageDepartments) return 'Only admins can add departments';
    final name = rawName.trim();
    if (name.isEmpty) return 'Enter a department name';
    var id = name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    if (id.isEmpty) {
      id = 'dept_${DateTime.now().millisecondsSinceEpoch}';
    }
    if (departments.any(
        (d) => d.id == id || d.name.toLowerCase() == name.toLowerCase())) {
      return 'Department already exists';
    }
    try {
      await FirebaseFirestore.instance.collection('departments').doc(id).set({
        'name': name,
        'order': departments.length,
        'createdBy': currentUserName,
        'createdAt': DateTime.now().millisecondsSinceEpoch,
      });
      selectedDeptId = id;
      _updatePresence(online: true);
      notifyListeners();
      return null;
    } catch (e) {
      return 'Could not add department: $e';
    }
  }

  void setCurrentPage(String pageLabel, {String patientId = ''}) {
    if (_currentPageLabel == pageLabel && _currentPatientId == patientId) {
      return;
    }
    _currentPageLabel = pageLabel;
    _currentPatientId = patientId;
    _updatePresence(online: true);
  }

  List<PresenceUser> usersOnPatient(String patientId,
          {bool excludeSelf = false}) =>
      onlineUsers
          .where((u) =>
              u.patientId == patientId && (!excludeSelf || u.uid != currentUid))
          .toList();

  Future<void> _updatePresence(
      {required bool online, String? uidOverride}) async {
    final uid = uidOverride ?? currentUid;
    if (uid.isEmpty) return;
    try {
      await FirebaseFirestore.instance.collection('presence').doc(uid).set({
        'uid': uid,
        'name': currentUserName,
        'email': currentEmail,
        'role': currentRole.storageKey,
        'deptId': selectedDeptId,
        'deptName': selectedDeptName,
        'pageLabel': _currentPageLabel,
        'patientId': _currentPatientId,
        'lastSeenMs': DateTime.now().millisecondsSinceEpoch,
        'online': online,
      });
    } catch (_) {}
  }

  // ================= Seen / Unread Edit Tracking =================
  String _seenKey(String patientId, String fieldKey) => '$patientId|$fieldKey';

  void _loadLocalSeen() {
    final uid = _uid;
    if (uid == null || _prefs == null) return;
    final raw = _prefs!.getString('seen_$uid');
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        _seenMap = {
          for (final e in decoded.entries)
            e.key.toString(): int.tryParse(e.value.toString()) ?? 0,
        };
      }
    } catch (_) {}
  }

  void _saveLocalSeen() {
    final uid = _uid;
    if (uid == null || _prefs == null) return;
    _prefs!.setString('seen_$uid', jsonEncode(_seenMap));
  }

  void _loadLocalNotified() {
    final uid = _uid;
    if (uid == null || _prefs == null) return;
    _notifiedAlertIds
      ..clear()
      ..addAll(_prefs!.getStringList('notified_$uid') ?? const []);
  }

  void _saveLocalNotified() {
    final uid = _uid;
    if (uid == null || _prefs == null) return;
    _prefs!.setStringList('notified_$uid', _notifiedAlertIds.toList());
  }

  bool isUnread(String patientId, String fieldKey, FieldMeta? meta) {
    if (meta == null) return false;
    if (meta.byUid == currentUid && currentUid.isNotEmpty) return false;
    final seenAt = _seenMap[_seenKey(patientId, fieldKey)] ?? 0;
    return meta.at > seenAt;
  }

  bool hasUnreadInKeys(
      String patientId, Map<String, FieldMeta> metaMap, List<String> keys) {
    for (final k in keys) {
      if (isUnread(patientId, k, metaMap[k])) return true;
    }
    return false;
  }

  int unreadCountForPatient(Patient patient) {
    var count = 0;
    for (final entry in patient.meta.entries) {
      if (isUnread(patient.id, entry.key, entry.value)) count++;
    }
    return count;
  }

  List<String> unreadEditorsForPatient(Patient patient) {
    final editors = <String>{};
    for (final entry in patient.meta.entries) {
      if (isUnread(patient.id, entry.key, entry.value)) {
        final by = entry.value.by.trim();
        if (by.isNotEmpty) editors.add(by);
      }
    }
    return editors.toList();
  }

  Future<void> markAllPatientKeysSeen(Patient patient) async {
    await markKeysSeen(patient.id, patient.meta, patient.meta.keys.toList());
  }

  Future<void> markKeysSeen(String patientId, Map<String, FieldMeta> metaMap,
      List<String> keys) async {
    final uid = currentUid;
    if (uid.isEmpty) return;
    final updates = <String, int>{};
    for (final k in keys) {
      final meta = metaMap[k];
      if (meta == null) continue;
      if (meta.byUid == uid) continue;
      final sk = _seenKey(patientId, k);
      final prev = _seenMap[sk] ?? 0;
      if (meta.at > prev) {
        _seenMap[sk] = meta.at;
        updates[sk] = meta.at;
      }
    }
    if (updates.isEmpty) return;
    _saveLocalSeen();
    notifyListeners();
    try {
      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'seen': updates,
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  // ================= Follow Up Reminders & Notifications =================
  void syncPatientsForReminders(
      List<Map<String, dynamic>> patientFollowUpSnapshots) {
    _latestPatientsSnapshot = patientFollowUpSnapshots;
    _evaluateFollowUpReminders();
  }

  void dismissAlert(String alertId) {
    _dismissedAlertIds.add(alertId);
    activeAlerts.removeWhere((a) => a.id == alertId);
    notifyListeners();
  }

  /// Parses flexible To-Do due date/time strings (`YYYY-MM-DD HH:mm`,
  /// `DD/MM/YYYY HH:mm`, `DD/MM HH:mm`, or date-only) into epoch millis.
  static int? parseDueMs(String raw, {DateTime? now}) {
    final clean = raw.trim();
    if (clean.isEmpty) return null;
    final ref = now ?? DateTime.now();

    final iso = DateTime.tryParse(clean) ??
        DateTime.tryParse(clean.replaceFirst(' ', 'T'));
    if (iso != null) return iso.millisecondsSinceEpoch;

    // DD/MM/YYYY [HH:mm] or DD/MM [HH:mm]
    final m = RegExp(
      r'^(\d{1,2})[/-](\d{1,2})(?:[/-](\d{2,4}))?(?:\s+(\d{1,2}):(\d{2}))?$',
    ).firstMatch(clean);
    if (m != null) {
      final day = int.tryParse(m.group(1)!);
      final month = int.tryParse(m.group(2)!);
      var year = m.group(3) != null ? int.tryParse(m.group(3)!) : ref.year;
      if (year != null && year < 100) year += 2000;
      final hour = m.group(4) != null ? int.tryParse(m.group(4)!) ?? 0 : 23;
      final min = m.group(5) != null ? int.tryParse(m.group(5)!) ?? 0 : 59;
      if (day != null && month != null && year != null) {
        try {
          return DateTime(year, month, day, hour, min).millisecondsSinceEpoch;
        } catch (_) {}
      }
    }
    return null;
  }

  /// Pure evaluation helper extracted so reminder logic can also be unit-tested.
  static List<FollowUpAlert> computeActiveAlerts(
    List<Map<String, dynamic>> snapshots, {
    required int nowMs,
    Set<String> dismissedIds = const {},
  }) {
    final alerts = <FollowUpAlert>[];
    final refNow = DateTime.fromMillisecondsSinceEpoch(nowMs);
    for (final p in snapshots) {
      final pid = (p['id'] ?? '').toString();
      final pname = (p['name'] ?? 'Patient').toString();
      final items = p['followUps'] as List<Map<String, dynamic>>? ?? const [];
      for (final item in items) {
        if (item['done'] == true) continue;
        final dueAt = item['dueAtMs'];
        if (dueAt is! num) continue;
        final dueAtMs = dueAt.toInt();
        final remindMin = (item['remindBeforeMin'] is num)
            ? (item['remindBeforeMin'] as num).toInt()
            : 30;
        if (remindMin < 0) continue; // -1 means No reminder
        final alertId =
            (item['id'] ?? '${pid}_${item['createdAt']}_$dueAtMs').toString();
        final triggerAt = dueAtMs - (remindMin * 60000);
        // Active if within reminder window and not older than 6 hours past due.
        if (nowMs >= triggerAt && nowMs <= dueAtMs + 6 * 3600000) {
          if (!dismissedIds.contains(alertId)) {
            alerts.add(FollowUpAlert(
              id: alertId,
              patientId: pid,
              patientName: pname,
              note: (item['note'] ?? '').toString(),
              dueAtMs: dueAtMs,
              remindBeforeMin: remindMin,
              createdBy: (item['by'] ?? '').toString(),
            ));
          }
        }
      }

      // Overdue To-Do tasks (> 1 hour past due time)
      final todos = p['todos'] as List<Map<String, dynamic>>? ?? const [];
      for (final todo in todos) {
        if (todo['done'] == true) continue;
        final rawDue = (todo['due'] ?? '').toString().trim();
        final dueAtMs = parseDueMs(rawDue, now: refNow);
        if (dueAtMs == null) continue;
        const oneHourMs = 3600000;
        if (nowMs >= dueAtMs + oneHourMs &&
            nowMs <= dueAtMs + 7 * 24 * oneHourMs) {
          final todoId =
              (todo['id'] ?? '${todo['createdAt']}_$dueAtMs').toString();
          final alertId = 'todo_overdue_${pid}_$todoId';
          if (!dismissedIds.contains(alertId)) {
            final taskText = (todo['task'] ?? 'Pending task').toString();
            final by = (todo['by'] ?? '').toString().trim();
            final lateHrs = ((nowMs - dueAtMs) / oneHourMs).floor();
            alerts.add(FollowUpAlert(
              id: alertId,
              patientId: pid,
              patientName: 'Overdue To-Do · $pname',
              note:
                  '$taskText (late ${lateHrs}h+${by.isNotEmpty ? ' · by $by' : ''})',
              dueAtMs: dueAtMs,
              remindBeforeMin: 0,
              createdBy: by,
            ));
          }
        }
      }
    }
    alerts.sort((a, b) => a.dueAtMs.compareTo(b.dueAtMs));
    return alerts;
  }

  void _evaluateFollowUpReminders() {
    final nowDt = DateTime.now();
    final todayKey = _todayIso(nowDt);
    if (_lastDayKey != todayKey) {
      _lastDayKey = todayKey;
      // Day crossed midnight — refresh UI so every baby's age increments automatically.
      notifyListeners();
    }

    final now = nowDt.millisecondsSinceEpoch;
    final currentAlerts = computeActiveAlerts(
      _latestPatientsSnapshot,
      nowMs: now,
      dismissedIds: _dismissedAlertIds,
    );

    // Daily 11:00 AM weight check reminder for active patients missing today's weight.
    if (nowDt.hour >= 11) {
      final missingWeightNames = <String>[];
      String firstMissingId = '';
      for (final p in _latestPatientsSnapshot) {
        if (p['archived'] == true) continue;
        final loggedDates = (p['weightDates'] as List?) ?? const [];
        if (!loggedDates.contains(todayKey)) {
          missingWeightNames.add((p['name'] ?? 'Baby').toString());
          if (firstMissingId.isEmpty) {
            firstMissingId = (p['id'] ?? '').toString();
          }
        }
      }
      if (missingWeightNames.isNotEmpty) {
        final alertId = 'daily_weight_$todayKey';
        if (!_dismissedAlertIds.contains(alertId)) {
          currentAlerts.insert(
            0,
            FollowUpAlert(
              id: alertId,
              patientId: firstMissingId,
              patientName: 'Daily Weight (11:00 AM)',
              note:
                  '${missingWeightNames.length} baby(s) need today\'s weight: ${missingWeightNames.take(4).join(', ')}${missingWeightNames.length > 4 ? '...' : ''}',
              dueAtMs: DateTime(nowDt.year, nowDt.month, nowDt.day, 11, 0)
                  .millisecondsSinceEpoch,
              remindBeforeMin: 0,
              createdBy: 'Auto reminder',
            ),
          );
        }
        if (notificationsEnabled && !_notifiedAlertIds.contains(alertId)) {
          _notifiedAlertIds.add(alertId);
          _saveLocalNotified();
          web_platform.showBrowserNotification(
            title: 'Daily Weight Reminder · 11:00 AM',
            body:
                '${missingWeightNames.length} case(s) need today\'s weight recorded.',
            tag: alertId,
          );
        }
      }
    }

    if (notificationsEnabled && onDuty) {
      for (final alert in currentAlerts) {
        if (!_notifiedAlertIds.contains(alert.id)) {
          _notifiedAlertIds.add(alert.id);
          _saveLocalNotified();
          _fireBrowserNotification(alert);
        }
      }
    }

    activeAlerts = currentAlerts;
    notifyListeners();
  }

  Future<void> _fireBrowserNotification(FollowUpAlert alert) async {
    final isTodo = alert.id.startsWith('todo_overdue_');
    await web_platform.showBrowserNotification(
      title: isTodo ? alert.patientName : 'Follow Up · ${alert.patientName}',
      body: isTodo ? alert.note : '${alert.remainingText}: ${alert.note}',
      tag: isTodo ? alert.id : 'followup_${alert.id}',
    );
  }
}

final appState = AppState();
