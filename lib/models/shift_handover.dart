import '../core/clinical/clinical_alerts.dart';
import '../core/clinical/clinical_calculators.dart';
import 'patient.dart';

const List<String> shiftOptions = [
  'Morning Shift',
  'Evening Shift',
  'Night Shift',
  'Day Shift (12h)',
  'Night Shift (12h)',
];

class ShiftHandover {
  final String id;
  final String patientId;
  final String patientName;
  final String deptId;
  final String shift;
  final String acuity;
  final String identification;
  final String situation;
  final String background;
  final String assessment;
  final String recommendation;
  final String fromName;
  final String fromUid;
  final String fromRole;
  final int handedOverAt;
  final String? toName;
  final String? toUid;
  final int? acknowledgedAt;

  const ShiftHandover({
    required this.id,
    required this.patientId,
    required this.patientName,
    required this.deptId,
    required this.shift,
    required this.acuity,
    required this.identification,
    required this.situation,
    required this.background,
    required this.assessment,
    required this.recommendation,
    required this.fromName,
    required this.fromUid,
    required this.fromRole,
    required this.handedOverAt,
    this.toName,
    this.toUid,
    this.acknowledgedAt,
  });

  bool get isAcknowledged => acknowledgedAt != null && (toName ?? '').isNotEmpty;

  Map<String, dynamic> toFirestore() => {
        'patientId': patientId,
        'patientName': patientName,
        'deptId': deptId,
        'shift': shift,
        'acuity': acuity,
        'identification': identification,
        'situation': situation,
        'background': background,
        'assessment': assessment,
        'recommendation': recommendation,
        'fromName': fromName,
        'fromUid': fromUid,
        'fromRole': fromRole,
        'handedOverAt': handedOverAt,
        if (toName != null) 'toName': toName,
        if (toUid != null) 'toUid': toUid,
        if (acknowledgedAt != null) 'acknowledgedAt': acknowledgedAt,
      };

  factory ShiftHandover.fromFirestore(String id, Map<String, dynamic> raw) {
    int parseInt(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
    final ackAt = raw['acknowledgedAt'];
    return ShiftHandover(
      id: id,
      patientId: (raw['patientId'] ?? '').toString(),
      patientName: (raw['patientName'] ?? '').toString(),
      deptId: (raw['deptId'] ?? defaultDepartmentId).toString(),
      shift: (raw['shift'] ?? 'Shift').toString(),
      acuity: (raw['acuity'] ?? 'Stable').toString(),
      identification: (raw['identification'] ?? '').toString(),
      situation: (raw['situation'] ?? '').toString(),
      background: (raw['background'] ?? '').toString(),
      assessment: (raw['assessment'] ?? '').toString(),
      recommendation: (raw['recommendation'] ?? '').toString(),
      fromName: (raw['fromName'] ?? 'Staff').toString(),
      fromUid: (raw['fromUid'] ?? '').toString(),
      fromRole: (raw['fromRole'] ?? '').toString(),
      handedOverAt: parseInt(raw['handedOverAt']),
      toName: raw['toName']?.toString(),
      toUid: raw['toUid']?.toString(),
      acknowledgedAt: ackAt is num ? ackAt.toInt() : int.tryParse('$ackAt'),
    );
  }
}

/// Auto-generates pre-filled ISBAR sections from a patient's live clinical record.
class IsbarDraft {
  final String identification;
  final String situation;
  final String background;
  final String assessment;
  final String recommendation;

  const IsbarDraft({
    required this.identification,
    required this.situation,
    required this.background,
    required this.assessment,
    required this.recommendation,
  });

  factory IsbarDraft.fromPatient(Patient p, {String? departmentName}) {
    final pma = computeNeonatalAge(p);
    final idParts = <String>[
      if (p.g('name').isNotEmpty) p.g('name'),
      if (p.g('mrn').isNotEmpty) 'MRN ${p.g('mrn')}',
      if (departmentName != null && departmentName.isNotEmpty) departmentName,
      if (p.g('age').isNotEmpty) 'Age ${p.g('age')}',
      if (p.g('ga').isNotEmpty) 'GA ${p.g('ga')}',
      if (pma != null) 'PMA ${pma.pmaFormatted}',
      if (p.g('weight').isNotEmpty) 'Wt ${p.g('weight')}',
      if (p.g('consultant').isNotEmpty) 'Dr. ${p.g('consultant')}',
    ];

    final sitParts = <String>[
      'Acuity: ${p.status}',
      if (p.g('dx').isNotEmpty) 'Dx: ${p.g('dx')}',
      if (p.g('rounds').trim().isNotEmpty)
        'Rounds: ${p.g('rounds').trim().split('\n').first}',
    ];

    final ongoingMeds = p
        .records('med_records')
        .where((m) => (m['stop'] ?? '').toString().trim().isEmpty)
        .map((m) => '${m['name'] ?? ''} (${m['category'] ?? ''})')
        .toList();
    final recentEvents = p.records('events');
    final bgParts = <String>[
      if (p.g('history').trim().isNotEmpty)
        'History: ${p.g('history').trim().split('\n').take(2).join(' ')}',
      if (ongoingMeds.isNotEmpty) 'Active Rx: ${ongoingMeds.join(', ')}',
      if (recentEvents.isNotEmpty)
        'Latest event: ${recentEvents.last['event'] ?? ''}',
    ];

    final ventParts = <String>[
      p.g('vent_type'),
      p.g('vent_mode'),
      if (p.g('vent_pip').isNotEmpty) 'PIP ${p.g('vent_pip')}',
      if (p.g('vent_peep').isNotEmpty) 'PEEP ${p.g('vent_peep')}',
      if (p.g('vent_fio2').isNotEmpty) 'FiO2 ${p.g('vent_fio2')}%',
      if (p.g('vent_flow').isNotEmpty) 'Flow ${p.g('vent_flow')}',
    ].where((e) => e.isNotEmpty).toList();

    final feedParts = <String>[
      p.g('feed_route'),
      p.g('feed_milk'),
      p.g('feed_amount'),
      p.g('feed_freq'),
    ].where((e) => e.isNotEmpty).toList();

    final lines = p
        .records('connections')
        .map((c) => '${c['type'] ?? ''} (${c['size'] ?? '-'})')
        .toList();

    final alerts = patientClinicalAlerts(p);
    final ioRecs = p.records('io_records');

    final assessParts = <String>[
      if (ventParts.isNotEmpty) 'Resp: ${ventParts.join(' · ')}',
      if (feedParts.isNotEmpty) 'Feeding: ${feedParts.join(' · ')}',
      if (lines.isNotEmpty) 'Lines: ${lines.join(', ')}',
      if (alerts.isNotEmpty)
        'Alerts: ${alerts.map((a) => a.displayText).join('; ')}',
      if (p.g('gas').trim().isNotEmpty && alerts.isEmpty)
        'Gas: ${p.g('gas').trim()}',
      if (ioRecs.isNotEmpty)
        'Last I/O: ${ioRecs.last['summary'] ?? ''}',
    ];

    final openFollowUps = p
        .records('follow_ups')
        .where((f) => f['done'] != true)
        .map((f) => (f['note'] ?? '').toString().trim())
        .where((n) => n.isNotEmpty)
        .toList();

    final recParts = <String>[
      if (openFollowUps.isNotEmpty)
        ...openFollowUps.map((n) => '• $n')
      else
        'Continue current care plan and routine monitoring.',
    ];

    return IsbarDraft(
      identification: idParts.join(' | '),
      situation: sitParts.join('\n'),
      background: bgParts.isEmpty ? 'No prior history recorded.' : bgParts.join('\n'),
      assessment: assessParts.isEmpty
          ? 'No active support/lab abnormalities recorded.'
          : assessParts.join('\n'),
      recommendation: recParts.join('\n'),
    );
  }

  String toPlainText({String? shift, String? handedBy}) {
    final b = StringBuffer();
    if (shift != null && shift.isNotEmpty) {
      b.writeln('=== ISBAR HANDOVER ($shift) ===');
    } else {
      b.writeln('=== ISBAR HANDOVER ===');
    }
    b.writeln('[I] $identification');
    b.writeln('[S] $situation');
    b.writeln('[B] $background');
    b.writeln('[A] $assessment');
    b.writeln('[R] $recommendation');
    if (handedBy != null && handedBy.isNotEmpty) {
      b.writeln('Handed over by: $handedBy');
    }
    return b.toString().trim();
  }
}

/// Builds a department-wide ISBAR shift brief sorted by acuity (Critical -> Watch -> Stable).
String buildDepartmentShiftBrief({
  required List<Patient> patients,
  required String departmentName,
  String? chargeNurse,
}) {
  const rank = {'Critical': 0, 'Watch': 1, 'Stable': 2};
  final sorted = [...patients]
    ..sort((a, b) => (rank[a.status] ?? 2).compareTo(rank[b.status] ?? 2));

  final now = DateTime.now();
  final stamp =
      '${now.day.toString().padLeft(2, "0")}/${now.month.toString().padLeft(2, "0")}/${now.year} ${now.hour.toString().padLeft(2, "0")}:${now.minute.toString().padLeft(2, "0")}';

  final out = StringBuffer();
  out.writeln('🏥 $departmentName SHIFT ENDORSEMENT ($stamp)');
  out.writeln('Active cases: ${sorted.length}'
      '${chargeNurse != null && chargeNurse.isNotEmpty ? ' | By: $chargeNurse' : ''}');
  out.writeln();

  for (var i = 0; i < sorted.length; i++) {
    final p = sorted[i];
    final draft = IsbarDraft.fromPatient(p, departmentName: departmentName);
    out.writeln('${i + 1}. ${draft.identification}');
    out.writeln('   S: ${draft.situation.replaceAll('\n', ' | ')}');
    out.writeln('   A: ${draft.assessment.replaceAll('\n', ' | ')}');
    out.writeln('   R: ${draft.recommendation.replaceAll('\n', ' ')}');
    out.writeln();
  }

  return out.toString().trim();
}
