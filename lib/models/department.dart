class Department {
  final String id;
  final String name;
  final int order;

  const Department({
    required this.id,
    required this.name,
    this.order = 0,
  });
}

class PresenceUser {
  final String uid;
  final String name;
  final String email;
  final String deptId;
  final String deptName;
  final String pageLabel;
  final String patientId;
  final String roleLabel;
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
    this.roleLabel = '',
    required this.lastSeenMs,
    required this.online,
  });

  bool isActiveAt(int nowMs) {
    if (!online) return false;
    return (nowMs - lastSeenMs) <= 75000;
  }

  bool get isActive => isActiveAt(DateTime.now().millisecondsSinceEpoch);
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

  bool isOverdueAt(int nowMs) => nowMs >= dueAtMs;
  bool get isOverdue => isOverdueAt(DateTime.now().millisecondsSinceEpoch);

  String remainingTextAt(int nowMs) {
    final diffMin = ((dueAtMs - nowMs) / 60000).round();
    if (diffMin < 0) return 'Overdue by ${-diffMin} min';
    if (diffMin == 0) return 'Due now';
    if (diffMin < 60) return 'Due in $diffMin min';
    final h = diffMin ~/ 60;
    final m = diffMin % 60;
    return m == 0 ? 'Due in ${h}h' : 'Due in ${h}h ${m}m';
  }

  String get remainingText =>
      remainingTextAt(DateTime.now().millisecondsSinceEpoch);
}

class FieldMeta {
  final String by;
  final String byUid;
  final int at;

  const FieldMeta({
    required this.by,
    required this.byUid,
    required this.at,
  });

  static FieldMeta? fromDynamic(dynamic raw) {
    if (raw is! Map) return null;
    final atRaw = raw['at'];
    final at = atRaw is num ? atRaw.toInt() : int.tryParse('$atRaw') ?? 0;
    if (at <= 0) return null;
    return FieldMeta(
      by: (raw['by'] ?? '').toString(),
      byUid: (raw['byUid'] ?? '').toString(),
      at: at,
    );
  }

  Map<String, dynamic> toMap() => {
        'by': by,
        'byUid': byUid,
        'at': at,
      };
}
