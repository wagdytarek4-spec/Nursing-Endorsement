import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'auth_gate.dart';

class Department {
  final String id;
  final String name;
  final int order;
  const Department({required this.id, required this.name, this.order = 0});
}

class PresenceUser {
  final String uid;
  final String name;
  final String email;
  final String deptId;
  final String deptName;
  final String pageLabel;
  final String patientId;
  final int lastSeenMs;
  final bool online;

  const PresenceUser({
    required this.uid,
    required this.name,
    required this.email,
    required this.deptId,
    required this.deptName,
    required this.pageLabel,
    required this.patientId,
    required this.lastSeenMs,
    required this.online,
  });

  bool get isActive {
    if (!online) return false;
    final now = DateTime.now().millisecondsSinceEpoch;
    return (now - lastSeenMs) <= 75000;
  }
}

class FollowUpAlert {
  final String id;
  final String patientId;
  final String patientName;
  final String note;
  final int dueAtMs;
  final int remindBeforeMin;
  final String createdBy;

  const FollowUpAlert({
    required this.id,
    required this.patientId,
    required this.patientName,
    required this.note,
    required this.dueAtMs,
    required this.remindBeforeMin,
    required this.createdBy,
  });

  int get triggerAtMs => dueAtMs - (remindBeforeMin * 60000);
  bool get isOverdue => DateTime.now().millisecondsSinceEpoch >= dueAtMs;

  String get remainingText {
    final diffMin = ((dueAtMs - DateTime.now().millisecondsSinceEpoch) / 60000).round();
    if (diffMin < 0) return 'Overdue by ${-diffMin} min';
    if (diffMin == 0) return 'Due now';
    if (diffMin < 60) return 'Due in $diffMin min';
    final h = diffMin ~/ 60;
    final m = diffMin % 60;
    return m == 0 ? 'Due in ${h}h' : 'Due in ${h}h ${m}m';
  }
}

class FieldMeta {
  final String by;
  final String byUid;
  final int at;
  const FieldMeta({required this.by, required this.byUid, required this.at});
}

class AppState extends ChangeNotifier {
  static const defaultDeptId = 'nicu';
  static const defaultDeptName = 'NICU';

  bool _started = false;
  String? _uid;
  String _userName = '';
  String selectedDeptId = defaultDeptId;
  String _currentPageLabel = 'Patients';
  String _currentPatientId = '';

  List<Department> departments = const [
    Department(id: defaultDeptId, name: defaultDeptName, order: 0),
  ];
  List<PresenceUser> onlineUsers = [];
  List<FollowUpAlert> activeAlerts = [];

  /// Map of `"patientId|key" -> lastSeenEpochMs`
  Map<String, int> _seenMap = {};
  final Set<String> _notifiedAlertIds = {};
  final Set<String> _dismissedAlertIds = {};

  SharedPreferences? _prefs;
  StreamSubscription? _userSub;
  StreamSubscription? _deptSub;
  StreamSubscription? _presenceSub;
  Timer? _heartbeatTimer;
  Timer? _reminderTimer;
  html.EventListener? _unloadListener;
  List<Map<String, dynamic>> _latestPatientsSnapshot = [];

  String get currentUid => FirebaseAuth.instance.currentUser?.uid ?? '';
  String get currentEmail => FirebaseAuth.instance.currentUser?.email ?? '';
  bool get isAdmin => isAdminUser(FirebaseAuth.instance.currentUser);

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

  String get selectedDeptName {
    for (final d in departments) {
      if (d.id == selectedDeptId) return d.name;
    }
    return defaultDeptName;
  }

  String get notificationPermission {
    try {
      if (!html.Notification.supported) return 'unsupported';
      return html.Notification.permission ?? 'default';
    } catch (_) {
      return 'unsupported';
    }
  }

  Future<String> requestNotificationPermission() async {
    try {
      if (!html.Notification.supported) return 'unsupported';
      final result = await html.Notification.requestPermission();
      notifyListeners();
      return result;
    } catch (_) {
      return 'denied';
    }
  }

  Future<void> startForUser(User user) async {
    if (_started && _uid == user.uid) return;
    await stop();
    _started = true;
    _uid = user.uid;

    _prefs = await SharedPreferences.getInstance();
    _loadLocalSeen();
    _loadLocalNotified();

    final db = FirebaseFirestore.instance;

    // 1. User profile & seen state
    _userSub = db.collection('users').doc(user.uid).snapshots().listen((doc) {
      final data = doc.data();
      if (data != null) {
        final name = (data['name'] ?? '').toString().trim();
        if (name.isNotEmpty) _userName = name;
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
      }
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
            0, const Department(id: defaultDeptId, name: defaultDeptName, order: 0));
      }
      list.sort((a, b) {
        final o = a.order.compareTo(b.order);
        return o != 0 ? o : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
      departments = list;
      if (!departments.any((d) => d.id == selectedDeptId)) {
        selectedDeptId = defaultDeptId;
      }
      notifyListeners();
    }, onError: (_) {
      departments = const [
        Department(id: defaultDeptId, name: defaultDeptName, order: 0),
      ];
      notifyListeners();
    });

    // 3. Presence
    _presenceSub = db.collection('presence').snapshots().listen((snap) {
      final list = <PresenceUser>[];
      for (final doc in snap.docs) {
        final d = doc.data();
        final u = PresenceUser(
          uid: (d['uid'] ?? doc.id).toString(),
          name: (d['name'] ?? d['email'] ?? 'Staff').toString(),
          email: (d['email'] ?? '').toString(),
          deptId: (d['deptId'] ?? defaultDeptId).toString(),
          deptName: (d['deptName'] ?? defaultDeptName).toString(),
          pageLabel: (d['pageLabel'] ?? 'Patients').toString(),
          patientId: (d['patientId'] ?? '').toString(),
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

    _unloadListener = (_) {
      _updatePresence(online: false);
    };
    html.window.addEventListener('beforeunload', _unloadListener);

    // 4. Follow Up reminder ticker
    _reminderTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      _evaluateFollowUpReminders();
    });
  }

  Future<void> stop() async {
    if (_started && _uid != null) {
      await _updatePresence(online: false, uidOverride: _uid);
    }
    _started = false;
    _uid = null;
    _userName = '';
    _seenMap = {};
    onlineUsers = [];
    activeAlerts = [];
    await _userSub?.cancel();
    await _deptSub?.cancel();
    await _presenceSub?.cancel();
    _heartbeatTimer?.cancel();
    _reminderTimer?.cancel();
    if (_unloadListener != null) {
      html.window.removeEventListener('beforeunload', _unloadListener);
      _unloadListener = null;
    }
  }

  Future<void> updateDisplayName(String name) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    _userName = clean;
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        await user.updateDisplayName(clean);
      } catch (_) {}
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .set({'name': clean, 'email': user.email}, SetOptions(merge: true));
      } catch (_) {}
      await _updatePresence(online: true);
    }
    notifyListeners();
  }

  void selectDepartment(String deptId) {
    if (selectedDeptId == deptId) return;
    selectedDeptId = deptId;
    _currentPageLabel = 'Patients ($selectedDeptName)';
    _currentPatientId = '';
    _updatePresence(online: true);
    notifyListeners();
  }

  Future<String?> addDepartment(String rawName) async {
    if (!isAdmin) return 'Only admin can add departments';
    final name = rawName.trim();
    if (name.isEmpty) return 'Enter a department name';
    var id = name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    if (id.isEmpty) {
      id = 'dept_${DateTime.now().millisecondsSinceEpoch}';
    }
    if (departments.any((d) => d.id == id || d.name.toLowerCase() == name.toLowerCase())) {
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
    if (_currentPageLabel == pageLabel && _currentPatientId == patientId) return;
    _currentPageLabel = pageLabel;
    _currentPatientId = patientId;
    _updatePresence(online: true);
  }

  List<PresenceUser> usersOnPatient(String patientId) => onlineUsers
      .where((u) => u.patientId == patientId)
      .toList();

  Future<void> _updatePresence({required bool online, String? uidOverride}) async {
    final uid = uidOverride ?? currentUid;
    if (uid.isEmpty) return;
    try {
      await FirebaseFirestore.instance.collection('presence').doc(uid).set({
        'uid': uid,
        'name': currentUserName,
        'email': currentEmail,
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

  Future<void> markKeysSeen(
      String patientId, Map<String, FieldMeta> metaMap, List<String> keys) async {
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
  void syncPatientsForReminders(List<Map<String, dynamic>> patientFollowUpSnapshots) {
    _latestPatientsSnapshot = patientFollowUpSnapshots;
    _evaluateFollowUpReminders();
  }

  void dismissAlert(String alertId) {
    _dismissedAlertIds.add(alertId);
    activeAlerts.removeWhere((a) => a.id == alertId);
    notifyListeners();
  }

  void _evaluateFollowUpReminders() {
    final now = DateTime.now().millisecondsSinceEpoch;
    final currentAlerts = <FollowUpAlert>[];

    for (final p in _latestPatientsSnapshot) {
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
        final alertId = (item['id'] ?? '${pid}_${item['createdAt']}_$dueAtMs').toString();
        final triggerAt = dueAtMs - (remindMin * 60000);
        // Active if within reminder window and not older than 6 hours past due
        if (now >= triggerAt && now <= dueAtMs + 6 * 3600000) {
          final alert = FollowUpAlert(
            id: alertId,
            patientId: pid,
            patientName: pname,
            note: (item['note'] ?? '').toString(),
            dueAtMs: dueAtMs,
            remindBeforeMin: remindMin,
            createdBy: (item['by'] ?? '').toString(),
          );
          if (!_dismissedAlertIds.contains(alertId)) {
            currentAlerts.add(alert);
          }
          if (!_notifiedAlertIds.contains(alertId)) {
            _notifiedAlertIds.add(alertId);
            _saveLocalNotified();
            _fireBrowserNotification(alert);
          }
        }
      }
    }

    currentAlerts.sort((a, b) => a.dueAtMs.compareTo(b.dueAtMs));
    activeAlerts = currentAlerts;
    notifyListeners();
  }

  Future<void> _fireBrowserNotification(FollowUpAlert alert) async {
    final title = 'Follow Up · ${alert.patientName}';
    final body = '${alert.remainingText}: ${alert.note}';

    // Try ServiceWorker notification first (works best on mobile Android browsers / PWAs)
    var shown = false;
    try {
      if (html.Notification.supported &&
          html.Notification.permission == 'granted') {
        final swContainer = html.window.navigator.serviceWorker;
        if (swContainer != null) {
          final reg = await swContainer.ready.timeout(const Duration(seconds: 2));
          await reg.showNotification(title, {
            'body': body,
            'tag': 'followup_${alert.id}',
            'renotify': true,
          });
          shown = true;
        }
      }
    } catch (_) {}

    if (!shown) {
      try {
        if (html.Notification.supported &&
            html.Notification.permission == 'granted') {
          html.Notification(title, body: body, tag: 'followup_${alert.id}');
        }
      } catch (_) {}
    }
  }
}

final appState = AppState();
