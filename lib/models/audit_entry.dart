import 'dart:convert';

enum AuditAction {
  create('create', 'Created'),
  update('update', 'Updated'),
  archive('archive', 'Archived'),
  restore('restore', 'Restored'),
  delete('delete', 'Deleted');

  final String key;
  final String label;
  const AuditAction(this.key, this.label);

  static AuditAction fromString(String? raw) {
    final clean = (raw ?? '').trim().toLowerCase();
    for (final a in AuditAction.values) {
      if (a.key == clean) return a;
    }
    return AuditAction.update;
  }
}

class AuditEntry {
  final String id;
  final String patientId;
  final String patientName;
  final String deptId;
  final AuditAction action;
  final String fieldKey;
  final String fieldLabel;
  final String section;
  final String summary;
  final String by;
  final String byUid;
  final String byRole;
  final int at;

  const AuditEntry({
    required this.id,
    required this.patientId,
    required this.patientName,
    required this.deptId,
    required this.action,
    required this.fieldKey,
    required this.fieldLabel,
    required this.section,
    required this.summary,
    required this.by,
    required this.byUid,
    required this.byRole,
    required this.at,
  });

  Map<String, dynamic> toFirestore() => {
        'patientId': patientId,
        'patientName': patientName,
        'deptId': deptId,
        'action': action.key,
        'fieldKey': fieldKey,
        'fieldLabel': fieldLabel,
        'section': section,
        'summary': summary,
        'by': by,
        'byUid': byUid,
        'byRole': byRole,
        'at': at,
      };

  factory AuditEntry.fromFirestore(String id, Map<String, dynamic> raw) {
    final atRaw = raw['at'];
    final at = atRaw is num ? atRaw.toInt() : int.tryParse('$atRaw') ?? 0;
    final fieldKey = (raw['fieldKey'] ?? '').toString();
    return AuditEntry(
      id: id,
      patientId: (raw['patientId'] ?? '').toString(),
      patientName: (raw['patientName'] ?? '').toString(),
      deptId: (raw['deptId'] ?? 'nicu').toString(),
      action: AuditAction.fromString(raw['action']?.toString()),
      fieldKey: fieldKey,
      fieldLabel: (raw['fieldLabel'] ?? auditFieldLabel(fieldKey)).toString(),
      section: (raw['section'] ?? auditSectionForKey(fieldKey)).toString(),
      summary: (raw['summary'] ?? '').toString(),
      by: (raw['by'] ?? 'Staff').toString(),
      byUid: (raw['byUid'] ?? '').toString(),
      byRole: (raw['byRole'] ?? '').toString(),
      at: at,
    );
  }
}

const Map<String, (String label, String section)> _fieldMetaLookup = {
  'name': ('Name', 'Demographics'),
  'mrn': ('MRN', 'Demographics'),
  'bed': ('Bed Number', 'Demographics'),
  'abo': ('ABO / Blood Group', 'Demographics'),
  'consultant': ('Consultant', 'Demographics'),
  'status': ('Acuity Status', 'Demographics'),
  'deptId': ('Department', 'Demographics'),
  'sex': ('Sex', 'Demographics'),
  'ga': ('Gestational Age', 'Demographics'),
  'birth_date': ('Birth Date', 'Demographics'),
  'admission_date': ('Admission Date', 'Demographics'),
  'age': ('Age', 'Demographics'),
  'weight': ('Weight', 'Demographics'),
  'dx': ('Diagnosis', 'Demographics'),
  'archived': ('Archive Status', 'Demographics'),
  'history': ('History', 'History'),
  'hx_mat_chronic': ('Maternal Chronic Diseases', 'History'),
  'hx_mat_risks': ('Pregnancy & Infection Risks', 'History'),
  'hx_mat_serology': ('Maternal Blood & Serology', 'History'),
  'hx_antenatal_meds': ('Antenatal Medications', 'History'),
  'hx_antenatal_notes': ('Antenatal Notes', 'History'),
  'hx_delivery_mode': ('Delivery Mode', 'History'),
  'hx_amniotic': ('Amniotic Fluid', 'History'),
  'hx_apgar_1': ('Apgar 1 min', 'History'),
  'hx_apgar_5': ('Apgar 5 min', 'History'),
  'hx_apgar_10': ('Apgar 10 min', 'History'),
  'hx_resus': ('Delivery Resuscitation', 'History'),
  'hx_neo_conditions': ('Neonatal Conditions', 'History'),
  'hx_family': ('Family History', 'History'),
  'rounds': ('Daily Rounds', 'Rounds'),
  'labs': ('Lab Results', 'Labs'),
  'gas': ('Blood Gas', 'Labs'),
  'imaging_records': ('Imaging Studies', 'Imaging'),
  'imaging': ('Imaging Notes', 'Imaging'),
  'cultures': ('Cultures', 'Culture'),
  'abx': ('Antibiotic Notes', 'Culture'),
  'blood_products': ('Blood Products', 'Blood Products'),
  'med_records': ('Medications', 'Rx'),
  'meds': ('Medication Notes', 'Rx'),
  'vent_type': ('Support Type', 'Ventilation'),
  'vent_mode': ('Vent Mode', 'Ventilation'),
  'vent_pip': ('PIP', 'Ventilation'),
  'vent_peep': ('PEEP', 'Ventilation'),
  'vent_fio2': ('FiO2 (%)', 'Ventilation'),
  'vent_flow': ('Flow (L/min)', 'Ventilation'),
  'vent_rate': ('Rate / min', 'Ventilation'),
  'vent_ti': ('Ti (s)', 'Ventilation'),
  'vent_ett_size': ('ETT Size', 'Ventilation'),
  'vent_ett_depth': ('ETT Depth', 'Ventilation'),
  'vent_air_entry': ('Air Entry', 'Ventilation'),
  'vent_secretions': ('Secretions', 'Ventilation'),
  'vent_suction': ('Last Suction', 'Ventilation'),
  'vent_vt': ('VT Exhaled', 'Ventilation'),
  'vent_total_rr': ('Total RR', 'Ventilation'),
  'vent_spo2': ('SpO2 (%)', 'Ventilation'),
  'vent_etco2': ('ETCO2', 'Ventilation'),
  'vent_interface': ('CPAP Interface', 'Ventilation'),
  'vent_interface_size': ('Interface Size', 'Ventilation'),
  'vent_septum': ('Nasal Septum', 'Ventilation'),
  'vent_humidifier': ('Humidifier', 'Ventilation'),
  'vent_effort': ('Respiratory Effort', 'Ventilation'),
  'vent_o2_source': ('O2 Source', 'Ventilation'),
  'vent_placement': ('Cannula Placement', 'Ventilation'),
  'vent_weaning_note': ('Weaning Note', 'Ventilation'),
  'vent_notes': ('Ventilation Notes', 'Ventilation'),
  'connections': ('Connections / Lines', 'Connection'),
  'photo_devices': ('Phototherapy Devices', 'Connection'),
  'photo_tsb': ('Jaundice / TSB Level', 'Connection'),
  'photo_curve': ('Phototherapy Curve', 'Connection'),
  'photo_notes': ('Phototherapy Notes', 'Connection'),
  'feed_route': ('Feeding Route', 'Feeding'),
  'feed_milk': ('Milk Type', 'Feeding'),
  'feed_amount': ('Feeding Quantity', 'Feeding'),
  'feed_freq': ('Feeding Interval', 'Feeding'),
  'feed_plan_step': ('Feeding Increment', 'Feeding'),
  'feed_plan_every': ('Advancement Frequency', 'Feeding'),
  'feed_plan_target': ('Target Volume', 'Feeding'),
  'feed_plan_notes': ('Feeding Plan Notes', 'Feeding'),
  'feed_notes': ('Feeding Notes', 'Feeding'),
  'events': ('Clinical Events', 'Event'),
  'follow_ups': ('Follow Up', 'Follow Up'),
  'todos': ('To Do Tasks', 'To Do'),
  'consultant_rounds': ('Consultant Rounds', 'To Do'),
  'weight_log': ('Daily Weight', 'Summary'),
  'problems': ('Problem List', 'Summary'),
  'io_records': ('Fluid Balance (I/O)', 'Calculators & I/O'),
  'last_handover': ('Shift Handover (ISBAR)', 'ISBAR Handover'),
};

String auditFieldLabel(String key) {
  final found = _fieldMetaLookup[key];
  if (found != null) return found.$1;
  if (key.isEmpty) return 'Patient Record';
  return key
      .replaceAll('_', ' ')
      .split(' ')
      .where((w) => w.isNotEmpty)
      .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
      .join(' ');
}

String auditSectionForKey(String key) {
  final found = _fieldMetaLookup[key];
  if (found != null) return found.$2;
  return 'General';
}

const Set<String> _jsonListFields = {
  'med_records',
  'imaging_records',
  'cultures',
  'blood_products',
  'connections',
  'events',
  'follow_ups',
  'io_records',
};

String _clip(String raw, {int maxLen = 70}) {
  final clean = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (clean.isEmpty) return 'empty';
  if (clean.length <= maxLen) return clean;
  return '${clean.substring(0, maxLen - 1)}…';
}

int? _tryJsonListLength(String raw) {
  if (raw.trim().isEmpty) return 0;
  try {
    final decoded = jsonDecode(raw);
    if (decoded is List) return decoded.length;
  } catch (_) {}
  return null;
}

/// Builds a concise, human-readable audit summary for a single field change.
String buildFieldChangeSummary({
  required String fieldKey,
  required String previousValue,
  required String newValue,
}) {
  final label = auditFieldLabel(fieldKey);

  if (fieldKey == 'archived') {
    return newValue == '1' ? 'Archived patient case' : 'Restored patient case';
  }

  if (_jsonListFields.contains(fieldKey)) {
    final prevCount = _tryJsonListLength(previousValue) ?? 0;
    final nextCount = _tryJsonListLength(newValue) ?? 0;
    if (nextCount > prevCount) {
      final delta = nextCount - prevCount;
      return 'Added $delta item(s) in $label (total: $nextCount)';
    }
    if (nextCount < prevCount) {
      final delta = prevCount - nextCount;
      return 'Removed $delta item(s) from $label (total: $nextCount)';
    }
    return 'Updated items in $label (total: $nextCount)';
  }

  if (fieldKey == 'labs' || fieldKey == 'meds') {
    final prevLines = previousValue
        .split('\n')
        .where((e) => e.trim().isNotEmpty)
        .length;
    final nextLines =
        newValue.split('\n').where((e) => e.trim().isNotEmpty).length;
    if (nextLines > prevLines) {
      return 'Added ${nextLines - prevLines} entry(s) in $label (total: $nextLines)';
    }
    if (nextLines < prevLines) {
      return 'Removed ${prevLines - nextLines} entry(s) from $label (total: $nextLines)';
    }
    return 'Updated $label';
  }

  final prevClean = previousValue.trim();
  final nextClean = newValue.trim();
  if (prevClean.isEmpty && nextClean.isNotEmpty) {
    return 'Set $label: "${_clip(nextClean)}"';
  }
  if (prevClean.isNotEmpty && nextClean.isEmpty) {
    return 'Cleared $label (was "${_clip(prevClean)}")';
  }
  return 'Changed $label: "${_clip(prevClean, maxLen: 40)}" → "${_clip(nextClean, maxLen: 40)}"';
}
