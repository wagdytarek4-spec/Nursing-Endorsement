import 'package:material_ui/material_ui.dart';
import '../../../core/clinical/clinical_alerts.dart';
import '../../../core/clinical/clinical_calculators.dart';
import '../../../core/platform/web_platform.dart' as web_platform;
import '../../../models/patient.dart';
import '../../../state/app_state.dart';
import 'nicu_sticker_asset.dart';

String _htmlEscape(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');

String buildEndorsementPrintHtml({
  required List<Patient> patients,
  required String departmentName,
  required bool showNicuSticker,
  String chargeNurse = '',
  String shift = '',
}) {
  String show(String value) => value.trim().isEmpty
      ? '-'
      : _htmlEscape(value.trim()).replaceAll('\n', '<br>');

  final deptUpper = _htmlEscape(departmentName.toUpperCase());
  final subtitle = showNicuSticker
      ? 'NEONATAL INTENSIVE CARE UNIT'
      : '$deptUpper NURSING ENDORSEMENT';
  final chargeDisplay = chargeNurse.trim().isEmpty
      ? '__________________'
      : _htmlEscape(chargeNurse.trim());
  final shiftDisplay =
      shift.trim().isEmpty ? '______________' : _htmlEscape(shift.trim());

  final out = StringBuffer('''<!DOCTYPE html>
<html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>$deptUpper Endorsement</title><style>
@page { size: A4 landscape; margin: 8mm; }
* { box-sizing: border-box; }
body { font-family: Arial, Helvetica, sans-serif; color: #111; margin: 0; font-size: 8pt; }
h1 { text-align: center; color: #173B5E; font-size: 19pt; letter-spacing: 1.2px; margin: 0 0 1.5mm; font-weight: 800; }
.subtitle { text-align:center; color:#168C91; font-size:7.5pt; letter-spacing:2px; font-weight:bold; margin-bottom:3mm; }
.top-header { position:relative; min-height:23mm; padding-right:29mm; }
.top-header h1 { padding-top:2mm; }
.nicu-sticker { position:absolute; right:0; top:0; width:26mm; height:23mm; object-fit:contain; }
.brand-line { width:42mm; height:2px; background:#168C91; margin:0 auto 4mm; }
.header-fields { width:100%; border-collapse:separate; border-spacing:3px; margin-bottom:4mm; }
.header-fields td { border:1px solid #B8CDD8; border-left:3px solid #168C91; border-radius:3px; padding:7px 8px; height:10mm; font-weight:bold; color:#173B5E; background:#F3F8FA; }
table { width: 100%; border-collapse: collapse; table-layout: fixed; }
thead { display: table-header-group; }
tr { page-break-inside: avoid; break-inside: avoid; }
th, td { border: 1px solid #AABBC7; padding: 5px; vertical-align: top; text-align: left; overflow-wrap: anywhere; }
th { background: #173B5E; color:#fff; text-align: center; font-weight: bold; font-size: 7.5pt; border-color:#173B5E; }
td { line-height: 1.3; }
.patient { width: 15%; }
th.patient { background:#173B5E; color:#fff; }
td.patient { background:#EDF5F7; }
.med { width: 14%; } .conn { width: 13%; } .feed { width: 12%; }
.labs { width: 13%; } .vent { width: 13%; } .events { width: 20%; }
.name { color:#173B5E; font-weight: bold; font-size: 9pt; margin-bottom: 3px; }
.crit { color:#B91C1C; font-weight:bold; }
.abn { color:#B45309; font-weight:bold; }
hr { border: 0; border-top: 1px solid #C7D9E1; margin: 4px 0; }
@media screen { body { padding: 12px; background:#F5F8FA; } }
</style></head><body>
<div class="top-header">
<h1>✚ $deptUpper ENDORSEMENT</h1>
<div class="subtitle">$subtitle</div>
${showNicuSticker ? '<img class="nicu-sticker" alt="NICU Awareness sticker" src="$nicuStickerDataUri">' : ''}
</div>
<div class="brand-line"></div>
<table class="header-fields"><tr><td>Charge Nurse: $chargeDisplay</td><td>Date: <span id="printDate"></span></td><td>Time: <span id="printTime"></span></td><td>Shift: $shiftDisplay</td></tr></table>
<table><thead><tr>
<th class="patient">Patient information</th><th class="med">Medication</th>
<th class="conn">Connection</th><th class="feed">Feeding</th>
<th class="labs">Labs</th><th class="vent">Ventilator / Support</th>
<th class="events">Events &amp; Others</th>
</tr></thead><tbody>''');

  for (final baby in patients) {
    final pma = computeNeonatalAge(baby);
    final patient = '''<div class="name">${show(baby.g('name'))}</div>
MRN: ${show(baby.g('mrn'))}<br>Age: ${show(baby.g('age'))}${pma != null ? ' · PMA: ${show(pma.pmaFormatted)}' : ''}<br>
Sex: ${show(baby.g('sex'))}<br>GA: ${show(baby.g('ga'))}<br>
Weight: ${show(baby.g('weight'))}<br>Consultant: ${show(baby.g('consultant'))}<br>
Birth: ${show(baby.g('birth_date'))}<br>Admission: ${show(baby.g('admission_date'))}<br>
Diagnosis: ${show(baby.g('dx'))}''';

    final meds = <String>[
      ...baby.records('med_records').map((m) =>
          '${m['category'] ?? ''}: ${m['name'] ?? ''} (Start: ${m['start'] ?? '-'}; Stop: ${(m['stop'] ?? '').toString().isEmpty ? 'Ongoing' : m['stop']}) ${m['notes'] ?? ''}'),
      ...baby.lines('meds'),
      if (baby.g('abx').trim().isNotEmpty)
        'Antibiotics / cultures: ${baby.g('abx').trim()}',
    ];
    final medication = meds.isEmpty ? '-' : meds.map(show).join('<br>');

    final connections = baby.records('connections');
    final connectionHtml = connections.isEmpty
        ? '-'
        : connections
            .map((c) =>
                '<b>${show((c['type'] ?? '').toString())}</b><br>Size: ${show((c['size'] ?? '').toString())}<br>Secured at: ${show((c['secured'] ?? '').toString())}<br>Insertion: ${show((c['date'] ?? '').toString())}')
            .join('<hr>');

    final feeding = '''Status / route: ${show(baby.g('feed_route'))}<br>
Milk: ${show(baby.g('feed_milk'))}<br>Quantity: ${show(baby.g('feed_amount'))}<br>
Interval: ${show(baby.g('feed_freq'))}<br>Notes: ${show(baby.g('feed_notes'))}''';

    final labItems = <String>[
      ...baby.lines('labs').map((line) {
        final parts = line.split('|');
        final name = parts[0];
        final val = parts.length > 1 ? parts[1] : '';
        final dt = parts.length > 2 ? parts[2] : '-';
        final flag = evaluateLabValue(name, val);
        final formatted = '${show(name)}: ${show(val)}  (Date: ${show(dt)})';
        if (flag != null && flag.severity.isCritical) {
          return '<span class="crit">$formatted [${flag.severity.shortLabel}]</span>';
        }
        if (flag != null && flag.severity.isAbnormal) {
          return '<span class="abn">$formatted [${flag.severity.shortLabel}]</span>';
        }
        return formatted;
      }),
      if (baby.g('gas').trim().isNotEmpty)
        () {
          final gasFlags = evaluateBloodGas(baby.g('gas'));
          final gasText = 'Gas: ${show(baby.g('gas').trim())}';
          if (gasFlags.any((f) => f.severity.isCritical)) {
            return '<span class="crit">$gasText</span>';
          }
          if (gasFlags.isNotEmpty) {
            return '<span class="abn">$gasText</span>';
          }
          return gasText;
        }(),
    ];
    final labsHtml = labItems.isEmpty ? '-' : labItems.join('<br>');

    final ventilation = '''Support: ${show(baby.g('vent_type'))}<br>
Mode: ${show(baby.g('vent_mode'))}<br>PEEP: ${show(baby.g('vent_peep'))}<br>
PIP: ${show(baby.g('vent_pip').isEmpty ? baby.g('vent_bip') : baby.g('vent_pip'))}<br>Flow: ${show(baby.g('vent_flow'))}<br>FiO2: ${show(baby.g('vent_fio2'))}<br>
Rate: ${show(baby.g('vent_rate'))}<br>Notes: ${show(baby.g('vent_notes'))}''';

    final otherParts = <String>[];
    final ioRecords = baby.records('io_records');
    if (ioRecords.isNotEmpty) {
      otherParts.add(
        '<b>Latest I/O Balance</b><br>${show((ioRecords.last['summary'] ?? '').toString())}',
      );
    }
    if (baby.g('last_handover').trim().isNotEmpty) {
      otherParts.add(
        '<b>Last Shift Handover</b><br>${show(baby.g('last_handover'))}',
      );
    }
    final events = baby.records('events');
    if (events.isNotEmpty) {
      otherParts.add(
        '<b>Events</b><br>${events.map((e) => '${show((e['date'] ?? '').toString())} - ${show((e['event'] ?? '').toString())}<br>Action: ${show((e['action'] ?? '').toString())}').join('<hr>')}',
      );
    }
    final followUps = baby.records('follow_ups');
    if (followUps.isNotEmpty) {
      otherParts.add(
        '<b>Follow Up</b><br>${followUps.map((f) {
          final donePrefix = f['done'] == true ? '[Done] ' : '';
          return '$donePrefix${show((f['timestamp'] ?? '').toString())}: ${show((f['note'] ?? '').toString())}';
        }).join('<hr>')}',
      );
    }
    if (baby.g('history').trim().isNotEmpty) {
      otherParts.add('<b>History</b><br>${show(baby.g('history'))}');
    }
    if (baby.g('rounds').trim().isNotEmpty) {
      otherParts.add('<b>Rounds</b><br>${show(baby.g('rounds'))}');
    }
    if (baby.g('imaging').trim().isNotEmpty) {
      otherParts.add('<b>Imaging</b><br>${show(baby.g('imaging'))}');
    }
    final imagingRecords = baby.records('imaging_records');
    if (imagingRecords.isNotEmpty) {
      otherParts.add(
        '<b>Imaging studies</b><br>${imagingRecords.map((r) => '${show((r['type'] ?? '').toString())} — ${show((r['date'] ?? '').toString())}<br>${show((r['result'] ?? '').toString())}').join('<hr>')}',
      );
    }
    final cultures = baby.records('cultures');
    if (cultures.isNotEmpty) {
      otherParts.add(
        '<b>Cultures</b><br>${cultures.map((r) => '${show((r['type'] ?? '').toString())} — ${show((r['date'] ?? '').toString())}<br>${show((r['result'] ?? 'Pending').toString())}').join('<hr>')}',
      );
    }
    final bloodProducts = baby.records('blood_products');
    if (bloodProducts.isNotEmpty) {
      otherParts.add(
        '<b>Blood Products</b><br>${bloodProducts.map((r) => '${show((r['type'] ?? '').toString())} — ${show((r['volume'] ?? '').toString())} ml — ${show((r['date'] ?? '').toString())}').join('<hr>')}',
      );
    }
    final noteParts = <String>[];
    for (final entry in baby.data.entries) {
      if (entry.key.toLowerCase().contains('note') &&
          entry.value.trim().isNotEmpty &&
          entry.key.toLowerCase() != 'follow_ups') {
        noteParts.add(
          '<b>${show(entry.key.replaceAll('_', ' '))}:</b> ${show(entry.value.trim())}',
        );
      }
    }
    for (final key in [
      'med_records',
      'imaging_records',
      'cultures',
      'blood_products',
    ]) {
      for (final record in baby.records(key)) {
        final note = (record['notes'] ?? '').toString().trim();
        if (note.isNotEmpty) {
          final section = key == 'med_records'
              ? 'Medication'
              : key == 'imaging_records'
                  ? 'Imaging'
                  : key == 'cultures'
                      ? 'Culture'
                      : 'Blood Product';
          noteParts.add(
            '<b>$section — ${show((record['name'] ?? record['type'] ?? '').toString())}:</b> ${show(note)}',
          );
        }
      }
    }
    if (noteParts.isNotEmpty) {
      otherParts.add('<b>Section Notes</b><br>${noteParts.join('<br>')}');
    }
    final others = otherParts.isEmpty ? '-' : otherParts.join('<hr>');

    out.write(
      '<tr><td class="patient">$patient</td><td>$medication</td><td>$connectionHtml</td><td>$feeding</td><td>$labsHtml</td><td>$ventilation</td><td>$others</td></tr>',
    );
  }

  out.write('''</tbody></table>
<script>
(function(){var n=new Date();var d=document.getElementById('printDate');var t=document.getElementById('printTime');if(d)d.textContent=n.toLocaleDateString();if(t)t.textContent=n.toLocaleTimeString([], {hour:'2-digit',minute:'2-digit'});})();
window.addEventListener('load', function(){ setTimeout(function(){ window.print(); }, 400); });</script>
</body></html>''');

  return out.toString();
}

void exportPatientsForPrint(
  BuildContext context, {
  required List<Patient> patients,
  String? departmentId,
  String chargeNurse = '',
  String shift = '',
}) {
  if (patients.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('No patient cases to print.')),
    );
    return;
  }

  final deptId = departmentId ?? appState.selectedDeptId;
  final deptName = appState.departmentName(deptId);
  final htmlContent = buildEndorsementPrintHtml(
    patients: patients,
    departmentName: deptName,
    showNicuSticker: deptId == AppState.defaultDeptId,
    chargeNurse: chargeNurse,
    shift: shift,
  );

  final opened = web_platform.openHtmlForPrint(htmlContent);
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Could not open print preview (allow popups in browser, or print from Web).',
        ),
      ),
    );
  }
}
