import '../../../core/clinical/clinical_calculators.dart';
import '../../../core/platform/web_platform.dart' as web_platform;
import '../../../models/patient.dart';

/// Builds a concise, readable WhatsApp / copyable endorsement summary for one patient.
String buildPatientShareSummary(Patient p) {
  final lines = <String>[];
  final name = p.g('name').trim();
  final bed = p.g('bed').trim();
  final header = [
    if (name.isNotEmpty) '*$name*',
    if (bed.isNotEmpty) 'Bed $bed',
    '[${p.status}]',
  ].join(' · ');
  lines.add(header);

  final meta = <String>[
    if (p.g('mrn').trim().isNotEmpty) 'MRN: ${p.g('mrn').trim()}',
    if (p.g('abo').trim().isNotEmpty) 'ABO: ${p.g('abo').trim()}',
    if (p.g('age').trim().isNotEmpty) 'Age: ${p.g('age').trim()}',
    if (p.g('ga').trim().isNotEmpty) 'GA: ${p.g('ga').trim()}',
    if (computeNeonatalAge(p) != null)
      'PMA: ${computeNeonatalAge(p)!.pmaFormatted}',
    if (p.g('weight').trim().isNotEmpty) 'Wt: ${p.g('weight').trim()}',
  ];
  if (meta.isNotEmpty) lines.add(meta.join(' · '));

  if (p.g('consultant').trim().isNotEmpty) {
    lines.add('Consultant: ${p.g('consultant').trim()}');
  }
  if (p.g('dx').trim().isNotEmpty) {
    lines.add('DX: ${p.g('dx').trim()}');
  }

  final vent = [
    p.g('vent_type'),
    p.g('vent_mode'),
    if (p.g('vent_pip').trim().isNotEmpty) 'PIP ${p.g('vent_pip').trim()}',
    if (p.g('vent_peep').trim().isNotEmpty) 'PEEP ${p.g('vent_peep').trim()}',
    if (p.g('vent_fio2').trim().isNotEmpty) 'FiO2 ${p.g('vent_fio2').trim()}%',
    if (p.g('vent_flow').trim().isNotEmpty) 'Flow ${p.g('vent_flow').trim()}',
  ].where((e) => e.trim().isNotEmpty).join(' · ');
  if (vent.isNotEmpty) lines.add('Resp: $vent');

  final feed = [
    p.g('feed_route'),
    p.g('feed_milk'),
    p.g('feed_amount'),
    p.g('feed_freq'),
  ].where((e) => e.trim().isNotEmpty).join(' · ');
  if (feed.isNotEmpty) lines.add('Feeding: $feed');

  final meds = p
      .records('med_records')
      .map((m) => (m['name'] ?? '').toString().trim())
      .where((e) => e.isNotEmpty)
      .toList();
  if (meds.isNotEmpty) lines.add('Meds: ${meds.join(', ')}');

  final conns = p
      .records('connections')
      .map((c) => (c['type'] ?? '').toString().trim())
      .where((e) => e.isNotEmpty)
      .toList();
  if (conns.isNotEmpty) lines.add('Lines: ${conns.join(', ')}');

  if (p.g('gas').trim().isNotEmpty) {
    lines.add('Gas: ${p.g('gas').trim()}');
  }

  final pendingTodos = p
      .records('todos')
      .where((t) => t['done'] != true && (t['task'] ?? '').toString().trim().isNotEmpty)
      .map((t) => '- ${(t['task'] ?? '').toString().trim()}')
      .toList();
  if (pendingTodos.isNotEmpty) {
    lines.add('*To Do:*\n${pendingTodos.join('\n')}');
  }

  return lines.join('\n');
}

/// Opens WhatsApp share with the formatted patient endorsement summary.
bool sharePatientOnWhatsApp(Patient p) {
  final text = Uri.encodeComponent(buildPatientShareSummary(p));
  return web_platform.openExternalUrl('https://wa.me/?text=$text');
}
