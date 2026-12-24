import 'dart:convert';
import 'department.dart';

/// Default department ID assigned to legacy patients without an explicit `deptId`.
const String defaultDepartmentId = 'nicu';

/// Parses ISO (`YYYY-MM-DD`) or slash/dot/dash dates (`DD/MM/YYYY` or `YYYY/MM/DD`).
DateTime? parsePatientDate(String value) {
  final raw = value.trim();
  if (raw.isEmpty) return null;
  final iso = DateTime.tryParse(raw);
  if (iso != null) return DateTime(iso.year, iso.month, iso.day);
  final parts = raw.split(RegExp(r'[/.-]'));
  if (parts.length != 3) return null;
  final a = int.tryParse(parts[0]);
  final b = int.tryParse(parts[1]);
  final c = int.tryParse(parts[2]);
  if (a == null || b == null || c == null) return null;
  final year = parts[0].length == 4 ? a : (c < 100 ? 2000 + c : c);
  final month = b;
  final day = parts[0].length == 4 ? c : a;
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  final result = DateTime(year, month, day);
  if (result.year != year || result.month != month || result.day != day) {
    return null;
  }
  return result;
}

/// Maps each `PatientDetailPage` tab index to the Firestore field keys it owns,
/// used for unread change indicators and marking sections as seen.
const Map<int, List<String>> patientTabFieldKeys = {
  1: ['history'],
  2: ['rounds'],
  3: ['labs', 'gas'],
  4: ['imaging_records', 'imaging'],
  5: ['cultures', 'abx'],
  6: ['blood_products'],
  7: [
    'events',
    'follow_ups',
    'connections',
    'imaging_records',
    'cultures',
    'blood_products',
    'labs',
  ],
  8: ['med_records', 'meds', 'abx'],
  9: [
    'vent_type',
    'vent_mode',
    'vent_pip',
    'vent_peep',
    'vent_fio2',
    'vent_flow',
    'vent_rate',
    'vent_notes',
  ],
  10: ['connections'],
  11: ['feed_route', 'feed_milk', 'feed_amount', 'feed_freq', 'feed_notes'],
  12: ['events'],
  13: ['follow_ups'],
  14: ['last_handover'],
  15: ['io_records'],
  17: ['todos'],
};

class Patient {
  final String id;
  final Map<String, String> data;
  final Map<String, FieldMeta> meta;

  Patient(
    this.id,
    this.data, {
    Map<String, FieldMeta>? meta,
  }) : meta = meta ?? {};

  factory Patient.fromFirestore(String id, Map<String, dynamic> raw) {
    final stringData = <String, String>{};
    final parsedMeta = <String, FieldMeta>{};

    for (final entry in raw.entries) {
      if (entry.key == 'meta' && entry.value is Map) {
        final rawMeta = entry.value as Map;
        for (final m in rawMeta.entries) {
          final fm = FieldMeta.fromDynamic(m.value);
          if (fm != null) {
            parsedMeta[m.key.toString()] = fm;
          }
        }
      } else if (entry.value != null && entry.value is! Map) {
        stringData[entry.key] = entry.value.toString();
      }
    }

    return Patient(id, stringData, meta: parsedMeta);
  }

  String get deptId {
    final raw = (data['deptId'] ?? '').trim();
    return raw.isEmpty ? defaultDepartmentId : raw;
  }

  bool get isArchived => g('archived') == '1';

  String get status => g('status').isEmpty ? 'Stable' : g('status');

  /// Age is derived from `birth_date` when valid, or auto-incremented daily after
  /// midnight from manual `age` + `age_set_date`.
  String g(String k, {DateTime? now}) {
    final today = now ?? DateTime.now();
    final todayDay = DateTime(today.year, today.month, today.day);
    if (k == 'age') {
      final birth = parsePatientDate(data['birth_date'] ?? '');
      if (birth != null) {
        final days = todayDay.difference(birth).inDays;
        if (days >= 0) return '${days}d';
      }
      // Fallback: auto-increment manual age by days passed since midnight of age_set_date.
      final rawAge = (data['age'] ?? '').trim();
      final setDate = parsePatientDate(data['age_set_date'] ?? '');
      if (rawAge.isNotEmpty && setDate != null) {
        final m = RegExp(r'^(\d+)\s*d?\b', caseSensitive: false).firstMatch(rawAge);
        if (m != null) {
          final baseDays = int.tryParse(m.group(1)!);
          final elapsed = todayDay.difference(setDate).inDays;
          if (baseDays != null && elapsed >= 0) {
            return '${baseDays + elapsed}d';
          }
        }
      }
    }
    return data[k] ?? '';
  }

  /// Days in unit calculated from `admission_date`.
  String inUnitLabel({DateTime? now}) {
    final adm = parsePatientDate(data['admission_date'] ?? '');
    if (adm == null) return '';
    final today = now ?? DateTime.now();
    final days = DateTime(today.year, today.month, today.day)
        .difference(adm)
        .inDays;
    if (days < 0) return '';
    return '${days}d';
  }

  List<String> lines(String k) =>
      g(k).split('\n').where((e) => e.trim().isNotEmpty).toList();

  void setLines(String k, List<String> v) => data[k] = v.join('\n');

  List<Map<String, dynamic>> records(String key) {
    final raw = g(key);
    if (raw.trim().isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  List<Map<String, dynamic>> get followUps => records('follow_ups');
  List<Map<String, dynamic>> get todos => records('todos');

  /// Daily weight log sorted newest first: `{ date: 'YYYY-MM-DD', weightG: num, by: String, at: num }`.
  List<Map<String, dynamic>> get weightLog {
    final list = records('weight_log');
    list.sort((a, b) {
      final da = (a['date'] ?? '').toString();
      final db = (b['date'] ?? '').toString();
      final cmp = db.compareTo(da);
      if (cmp != 0) return cmp;
      return ((b['at'] ?? 0) as num).compareTo((a['at'] ?? 0) as num);
    });
    return list;
  }

  static double? parseWeightGrams(String raw) {
    final clean = raw.trim().toLowerCase();
    if (clean.isEmpty) return null;
    final m = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(clean);
    if (m == null) return null;
    final v = double.tryParse(m.group(1)!);
    if (v == null || v <= 0) return null;
    if (clean.contains('kg')) return v * 1000;
    if (clean.contains('g')) return v;
    return v < 25 ? v * 1000 : v;
  }

  double? get latestWeightG {
    final log = weightLog;
    if (log.isNotEmpty) {
      final w = log.first['weightG'];
      if (w is num) return w.toDouble();
    }
    return parseWeightGrams(g('weight'));
  }

  double? get previousWeightG {
    final log = weightLog;
    if (log.length >= 2) {
      final w = log[1]['weightG'];
      if (w is num) return w.toDouble();
    }
    return null;
  }

  /// Weight change between the two latest daily entries (in grams).
  double? get weightDiffFromPrevious {
    final cur = latestWeightG;
    final prev = previousWeightG;
    if (cur == null || prev == null) return null;
    return cur - prev;
  }

  /// Weight change relative to `birth_weight` (in grams).
  double? get weightDiffFromBirth {
    final cur = latestWeightG;
    final bw = parseWeightGrams(g('birth_weight'));
    if (cur == null || bw == null) return null;
    return cur - bw;
  }

  bool hasWeightForDate(String isoDay) =>
      weightLog.any((e) => (e['date'] ?? '').toString() == isoDay);
}
