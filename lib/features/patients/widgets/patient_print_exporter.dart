import 'package:material_ui/material_ui.dart';
import '../../../core/clinical/clinical_alerts.dart';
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

/// Formats any date string without the year (keeps `DD/MM`, optionally keeping time).
String formatDateWithoutYear(String raw, {bool keepTime = false}) {
  final text = raw.trim();
  if (text.isEmpty) return '';

  String result = text;
  // ISO: YYYY-MM-DD or YYYY/MM/DD
  final isoMatch = RegExp(r'\b(\d{4})[-/](\d{1,2})[-/](\d{1,2})\b');
  result = result.replaceAllMapped(isoMatch, (m) {
    final month = m.group(2)!.padLeft(2, '0');
    final day = m.group(3)!.padLeft(2, '0');
    return '$day/$month';
  });

  // DMY: DD/MM/YYYY or DD-MM-YYYY or DD.MM.YYYY (4-digit or 2-digit year)
  final dmyMatch = RegExp(r'\b(\d{1,2})[/.-](\d{1,2})[/.-](\d{2}|\d{4})\b');
  result = result.replaceAllMapped(dmyMatch, (m) {
    final day = m.group(1)!.padLeft(2, '0');
    final month = m.group(2)!.padLeft(2, '0');
    return '$day/$month';
  });

  if (!keepTime) {
    result = result.replaceAll(RegExp(r'\s*T?\d{1,2}:\d{2}(:\d{2})?'), '').trim();
  } else {
    result = result.replaceAll('T', ' ').trim();
  }
  return result;
}

bool _isHbTest(String name) {
  final key = name.trim().toLowerCase();
  return key == 'hb' || key == 'hgb';
}

String _safeFileSegment(String raw) => raw
    .trim()
    .replaceAll(RegExp(r'[^a-zA-Z0-9\u0600-\u06FF_-]+'), '_')
    .replaceAll(RegExp(r'_+'), '_')
    .replaceAll(RegExp(r'^_|_$'), '');

String _endorsementFileBase({
  required List<Patient> patients,
  required String departmentName,
}) {
  final now = DateTime.now();
  final datePart =
      '${now.day.toString().padLeft(2, '0')}-${now.month.toString().padLeft(2, '0')}';
  final dept = _safeFileSegment(departmentName);
  if (patients.length == 1) {
    final name = _safeFileSegment(patients.first.g('name'));
    if (name.isNotEmpty) return '${dept}_Endorsement_${name}_$datePart';
  }
  return '${dept}_Endorsement_$datePart';
}

String buildEndorsementPrintHtml({
  required List<Patient> patients,
  required String departmentName,
  required bool showNicuSticker,
  String chargeNurse = '',
  String shift = '',
  bool autoPrint = true,
}) {
  String esc(String value) =>
      _htmlEscape(value.trim()).replaceAll('\n', '<br>');

  void addField(List<String> lines, String label, String value) {
    final clean = value.trim();
    if (clean.isEmpty) return;
    lines.add('$label: ${esc(clean)}');
  }

  final deptUpper = _htmlEscape(departmentName.toUpperCase());
  final subtitle = showNicuSticker
      ? 'NEONATAL INTENSIVE CARE UNIT'
      : '$deptUpper NURSING ENDORSEMENT';
  final chargeDisplay = chargeNurse.trim().isEmpty
      ? '__________________'
      : _htmlEscape(chargeNurse.trim());
  final shiftDisplay =
      shift.trim().isEmpty ? '______________' : _htmlEscape(shift.trim());

  final docTitle = _endorsementFileBase(
    patients: patients,
    departmentName: departmentName,
  );
  final out = StringBuffer('''<!DOCTYPE html>
<html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>$docTitle</title><style>
@page { size: A4 landscape; margin: 7mm; }
* { box-sizing: border-box; }
body { font-family: Arial, Helvetica, sans-serif; color: #111; margin: 0; font-size: 8pt; }
h1 { text-align: center; color: #173B5E; font-size: 19pt; letter-spacing: 1.2px; margin: 0 0 1.5mm; font-weight: 800; }
.subtitle { text-align:center; color:#168C91; font-size:7.5pt; letter-spacing:2px; font-weight:bold; margin-bottom:3mm; }
.top-header { position:relative; min-height:23mm; padding-right:29mm; }
.top-header h1 { padding-top:2mm; }
.nicu-sticker { position:absolute; right:0; top:0; width:26mm; height:23mm; object-fit:contain; }
.brand-line { width:42mm; height:2px; background:#168C91; margin:0 auto 4mm; }
.header-fields { width:100%; border-collapse:separate; border-spacing:3px; margin-bottom:3.5mm; }
.header-fields td { border:1px solid #B8CDD8; border-left:3px solid #168C91; border-radius:3px; padding:6px 8px; height:9mm; font-weight:bold; color:#173B5E; background:#F3F8FA; }
table.main { width: 100%; border-collapse: collapse; table-layout: fixed; }
table.main thead { display: table-header-group; }
table.main tr { page-break-inside: avoid; break-inside: avoid; }
table.main > thead > tr > th, table.main > tbody > tr > td { border: 1px solid #AABBC7; padding: 4px 5px; vertical-align: top; text-align: left; overflow-wrap: anywhere; }
table.main > thead > tr > th { background: #173B5E; color:#fff; text-align: center; font-weight: bold; font-size: 7.5pt; border-color:#173B5E; }
table.main > tbody > tr > td { line-height: 1.3; }
.patient { width: 14%; }
th.patient { background:#173B5E; color:#fff; }
td.patient { background:#EDF5F7; }
.med { width: 13%; } .conn { width: 12%; } .feed { width: 11%; }
.labs { width: 18%; } .vent { width: 13%; } .events { width: 19%; }
.name { color:#173B5E; font-weight: bold; font-size: 9pt; margin-bottom: 2px; }
.crit { color:#B91C1C; font-weight:bold; }
.abn { color:#B45309; font-weight:bold; }
table.labs-grid { width: 100%; border-collapse: collapse; table-layout: fixed; }
table.labs-grid td { border: 0; padding: 1px 6px 1px 0; vertical-align: top; text-align: left; font-size: 7.5pt; line-height: 1.25; }
table.labs-grid td:last-child { padding-right: 0; }
.gas-line { margin-top: 3px; padding-top: 2px; border-top: 1px solid #D5E2E8; font-size: 7.5pt; }
hr { border: 0; border-top: 1px solid #C7D9E1; margin: 3px 0; }
@media screen { body { padding: 12px; background:#F5F8FA; } }
.action-bar { position: sticky; top: 0; z-index: 99; display: flex; flex-wrap: wrap; align-items: center; gap: 8px; padding: 10px 14px; margin: -12px -12px 12px; background: #173B5E; color: #fff; box-shadow: 0 3px 10px rgba(0,0,0,0.16); border-radius: 0 0 10px 10px; }
.action-bar .hint { font-size: 9pt; opacity: 0.9; margin-right: auto; }
.action-btn { appearance: none; border: 0; border-radius: 20px; padding: 7px 14px; font-size: 9pt; font-weight: 700; cursor: pointer; display: inline-flex; align-items: center; gap: 6px; }
.btn-pdf { background: #16A34A; color: #fff; }
.btn-print { background: #fff; color: #173B5E; }
.btn-save { background: rgba(255,255,255,0.18); color: #fff; border: 1px solid rgba(255,255,255,0.45); }
.action-btn:hover { filter: brightness(1.06); }
@media print { .no-print { display: none !important; } body { padding: 0; background: #fff; } }
</style></head><body>
<div class="action-bar no-print">
  <span class="hint">Endorsement Ready · Choose <b>Save as PDF</b> inside the dialog to download PDF</span>
  <button type="button" class="action-btn btn-pdf" onclick="saveAsPdf()">⬇ Download PDF</button>
  <button type="button" class="action-btn btn-print" onclick="window.print()">🖨 Print</button>
  <button type="button" class="action-btn btn-save" onclick="saveOfflineCopy()">💾 Save Offline Copy</button>
</div>
<div class="top-header">
<h1>✚ $deptUpper ENDORSEMENT</h1>
<div class="subtitle">$subtitle</div>
${showNicuSticker ? '<img class="nicu-sticker" alt="NICU Awareness sticker" src="$nicuStickerDataUri">' : ''}
</div>
<div class="brand-line"></div>
<table class="header-fields"><tr><td>Charge Nurse: $chargeDisplay</td><td>Date: <span id="printDate"></span></td><td>Time: <span id="printTime"></span></td><td>Shift: $shiftDisplay</td></tr></table>
<table class="main"><thead><tr>
<th class="patient">Patient information</th><th class="med">Medication</th>
<th class="conn">Connection</th><th class="feed">Feeding</th>
<th class="labs">Labs</th><th class="vent">Ventilator / Support</th>
<th class="events">Events &amp; Others</th>
</tr></thead><tbody>''');

  for (final baby in patients) {
    // ---- 1. Patient Information (hide empty, omit Bed & PMA, strip year from dates) ----
    final patientName = baby.g('name').trim();
    final patientLines = <String>[];
    addField(patientLines, 'MRN', baby.g('mrn'));
    addField(patientLines, 'ABO', baby.g('abo'));
    addField(patientLines, 'Age', baby.g('age'));
    addField(patientLines, 'Sex', baby.g('sex'));
    addField(patientLines, 'GA', baby.g('ga'));
    addField(patientLines, 'Weight', baby.g('weight'));
    addField(patientLines, 'Consultant', baby.g('consultant'));
    addField(patientLines, 'Birth', formatDateWithoutYear(baby.g('birth_date')));
    addField(patientLines, 'Admission',
        formatDateWithoutYear(baby.g('admission_date')));
    addField(patientLines, 'Diagnosis', baby.g('dx'));
    final patientHtml =
        '${patientName.isNotEmpty ? '<div class="name">${esc(patientName)}</div>' : ''}${patientLines.join('<br>')}';

    // ---- 2. Medication (name + start date without year ONLY, no category) ----
    final meds = <String>[];
    for (final m in baby.records('med_records')) {
      final name = (m['name'] ?? '').toString().trim();
      final start = formatDateWithoutYear((m['start'] ?? '').toString());
      if (name.isEmpty && start.isEmpty) continue;
      if (start.isNotEmpty) {
        meds.add('${esc(name)} ($start)');
      } else {
        meds.add(esc(name));
      }
    }
    for (final line in baby.lines('meds')) {
      final clean = formatDateWithoutYear(line.trim());
      if (clean.isNotEmpty) meds.add(esc(clean));
    }
    final abx = baby.g('abx').trim();
    if (abx.isNotEmpty) {
      meds.add('Antibiotics / cultures: ${esc(formatDateWithoutYear(abx))}');
    }
    final bpItems = <String>[];
    for (final r in baby.records('blood_products')) {
      final type = (r['type'] ?? '').toString().trim();
      final vol = (r['volume'] ?? '').toString().trim();
      final date =
          formatDateWithoutYear((r['date'] ?? '').toString(), keepTime: true);
      final segs = <String>[
        if (type.isNotEmpty) esc(type),
        if (vol.isNotEmpty) '${esc(vol)} ml',
        if (date.isNotEmpty) esc(date),
      ];
      if (segs.isNotEmpty) bpItems.add(segs.join(' — '));
    }
    final medicationHtml = [
      if (meds.isNotEmpty) meds.join('<br>'),
      if (bpItems.isNotEmpty)
        '<b>Blood Products</b><br>${bpItems.join('<br>')}',
    ].join('<hr>');

    // ---- 3. Connections (hide empty, strip year) ----
    final connectionParts = <String>[];
    for (final c in baby.records('connections')) {
      final cLines = <String>[];
      final type = (c['type'] ?? '').toString().trim();
      if (type.isNotEmpty) cLines.add('<b>${esc(type)}</b>');
      addField(cLines, 'Site', (c['location'] ?? '').toString());
      addField(cLines, 'Size', (c['size'] ?? '').toString());
      addField(cLines, 'Secured at', (c['secured'] ?? '').toString());
      addField(
        cLines,
        'Insertion',
        formatDateWithoutYear((c['date'] ?? '').toString()),
      );
      addField(cLines, 'By', (c['performedBy'] ?? '').toString());
      if (cLines.isNotEmpty) connectionParts.add(cLines.join('<br>'));
    }
    final photoLines = <String>[];
    final photoDev = baby.g('photo_devices').trim();
    if (photoDev.isNotEmpty && photoDev != 'Off') {
      addField(photoLines, 'Photo', photoDev);
    }
    addField(photoLines, 'TSB', baby.g('photo_tsb'));
    addField(photoLines, 'Curve', baby.g('photo_curve'));
    addField(photoLines, 'Photo notes', baby.g('photo_notes'));
    if (photoLines.isNotEmpty) {
      connectionParts.add('<b>Phototherapy</b><br>${photoLines.join('<br>')}');
    }
    final connectionHtml = connectionParts.join('<hr>');

    // ---- 4. Feeding (hide empty) ----
    final feedLines = <String>[];
    addField(feedLines, 'Status / route', baby.g('feed_route'));
    addField(feedLines, 'Milk', baby.g('feed_milk'));
    addField(feedLines, 'Quantity', baby.g('feed_amount'));
    addField(feedLines, 'Interval', baby.g('feed_freq'));
    final planParts = <String>[
      if (baby.g('feed_plan_step').trim().isNotEmpty)
        baby.g('feed_plan_step').trim(),
      if (baby.g('feed_plan_every').trim().isNotEmpty)
        baby.g('feed_plan_every').trim(),
      if (baby.g('feed_plan_target').trim().isNotEmpty)
        'target ${baby.g('feed_plan_target').trim()}',
    ];
    if (planParts.isNotEmpty) {
      feedLines.add('Plan: ${esc(planParts.join(' · '))}');
    }
    addField(feedLines, 'Plan notes', baby.g('feed_plan_notes'));
    addField(feedLines, 'Notes', baby.g('feed_notes'));
    final feedingHtml = feedLines.join('<br>');

    // ---- 5. Labs (2 side-by-side per row; date DD/MM ONLY next to Hb) ----
    final labCells = <String>[];
    for (final line in baby.lines('labs')) {
      final parts = line.split('|');
      final name = parts.isNotEmpty ? parts[0].trim() : '';
      final val = parts.length > 1 ? parts[1].trim() : '';
      final dt = parts.length > 2 ? formatDateWithoutYear(parts[2]) : '';
      if (name.isEmpty || val.isEmpty) continue;

      final flag = evaluateLabValue(name, val);
      final base = _isHbTest(name) && dt.isNotEmpty
          ? '${esc(name)}: ${esc(val)} (${esc(dt)})'
          : '${esc(name)}: ${esc(val)}';

      if (flag != null && flag.severity.isCritical) {
        labCells.add('<span class="crit">$base [${flag.severity.shortLabel}]</span>');
      } else if (flag != null && flag.severity.isAbnormal) {
        labCells.add('<span class="abn">$base [${flag.severity.shortLabel}]</span>');
      } else {
        labCells.add(base);
      }
    }

    final labsBuf = StringBuffer();
    if (labCells.isNotEmpty) {
      labsBuf.write('<table class="labs-grid"><tbody>');
      for (var i = 0; i < labCells.length; i += 2) {
        final left = labCells[i];
        final right = (i + 1 < labCells.length) ? labCells[i + 1] : '';
        labsBuf.write('<tr><td>$left</td><td>$right</td></tr>');
      }
      labsBuf.write('</tbody></table>');
    }
    final gasRaw = baby.g('gas').trim();
    if (gasRaw.isNotEmpty) {
      final gasFlags = evaluateBloodGas(gasRaw);
      final gasText = 'Gas: ${esc(formatDateWithoutYear(gasRaw, keepTime: true))}';
      final styledGas = gasFlags.any((f) => f.severity.isCritical)
          ? '<span class="crit">$gasText</span>'
          : gasFlags.isNotEmpty
              ? '<span class="abn">$gasText</span>'
              : gasText;
      labsBuf.write(
        labCells.isEmpty ? styledGas : '<div class="gas-line">$styledGas</div>',
      );
    }
    final labsHtml = labsBuf.toString();

    // ---- 6. Ventilation (show full machine settings when on Ventilator) ----
    final ventLines = <String>[];
    final ventType = baby.g('vent_type').trim();
    final isVent = ventType.toLowerCase() == 'ventilator';
    if (isVent) {
      final mode = baby.g('vent_mode').trim();
      ventLines.add(
        mode.isNotEmpty ? '<b>Ventilator (${esc(mode)})</b>' : '<b>Ventilator</b>',
      );
      final setParts = <String>[
        if (baby.g('vent_pip').trim().isNotEmpty ||
            baby.g('vent_bip').trim().isNotEmpty)
          'PIP: ${esc(baby.g('vent_pip').trim().isEmpty ? baby.g('vent_bip').trim() : baby.g('vent_pip').trim())}',
        if (baby.g('vent_peep').trim().isNotEmpty)
          'PEEP: ${esc(baby.g('vent_peep').trim())}',
        if (baby.g('vent_rate').trim().isNotEmpty)
          'Rate: ${esc(baby.g('vent_rate').trim())}',
        if (baby.g('vent_fio2').trim().isNotEmpty)
          'FiO2: ${esc(baby.g('vent_fio2').trim())}',
        if (baby.g('vent_ti').trim().isNotEmpty)
          'Ti: ${esc(baby.g('vent_ti').trim())}',
        if (baby.g('vent_flow').trim().isNotEmpty)
          'Flow: ${esc(baby.g('vent_flow').trim())}',
      ];
      if (setParts.isNotEmpty) {
        ventLines.add('<b>Settings:</b> ${setParts.join(' · ')}');
      }
      addField(ventLines, 'ETT', baby.g('vent_ett_size'));
      addField(ventLines, 'Depth', baby.g('vent_ett_depth'));
      addField(ventLines, 'Air entry', baby.g('vent_air_entry'));
      addField(ventLines, 'Secretions', baby.g('vent_secretions'));
      addField(
        ventLines,
        'Suction',
        formatDateWithoutYear(baby.g('vent_suction'), keepTime: true),
      );
      addField(ventLines, 'VT', baby.g('vent_vt'));
      addField(ventLines, 'Total RR', baby.g('vent_total_rr'));
      addField(ventLines, 'SpO2', baby.g('vent_spo2'));
      addField(ventLines, 'ETCO2', baby.g('vent_etco2'));
      addField(ventLines, 'Notes', baby.g('vent_notes'));
    } else {
      addField(ventLines, 'Support', ventType);
      addField(ventLines, 'Mode', baby.g('vent_mode'));
      addField(ventLines, 'PEEP', baby.g('vent_peep'));
      addField(
        ventLines,
        'PIP',
        baby.g('vent_pip').isEmpty ? baby.g('vent_bip') : baby.g('vent_pip'),
      );
      addField(ventLines, 'Flow', baby.g('vent_flow'));
      addField(ventLines, 'FiO2', baby.g('vent_fio2'));
      addField(ventLines, 'Rate', baby.g('vent_rate'));
      addField(ventLines, 'Ti', baby.g('vent_ti'));
      addField(ventLines, 'SpO2', baby.g('vent_spo2'));
      addField(ventLines, 'RR', baby.g('vent_total_rr'));
      addField(ventLines, 'Notes', baby.g('vent_notes'));
    }
    final ventilationHtml = ventLines.join('<br>');

    // ---- 7. Events & Others (hide empty, strip year from all dates) ----
    final otherParts = <String>[];
    final ioRecords = baby.records('io_records');
    if (ioRecords.isNotEmpty) {
      final summary = (ioRecords.last['summary'] ?? '').toString().trim();
      if (summary.isNotEmpty) {
        otherParts.add(
          '<b>Latest I/O Balance</b><br>${esc(formatDateWithoutYear(summary, keepTime: true))}',
        );
      }
    }
    final lastHandover = baby.g('last_handover').trim();
    if (lastHandover.isNotEmpty) {
      otherParts.add(
        '<b>Last Shift Handover</b><br>${esc(formatDateWithoutYear(lastHandover, keepTime: true))}',
      );
    }

    final eventItems = <String>[];
    for (final e in baby.records('events')) {
      final date = formatDateWithoutYear((e['date'] ?? '').toString(), keepTime: true);
      final eventText = (e['event'] ?? '').toString().trim();
      final action = (e['action'] ?? '').toString().trim();
      if (date.isEmpty && eventText.isEmpty && action.isEmpty) continue;
      final head = [
        if (date.isNotEmpty) esc(date),
        if (eventText.isNotEmpty) esc(eventText),
      ].join(' - ');
      final lines = <String>[
        if (head.isNotEmpty) head,
        if (action.isNotEmpty) 'Action: ${esc(action)}',
      ];
      eventItems.add(lines.join('<br>'));
    }
    if (eventItems.isNotEmpty) {
      otherParts.add('<b>Events</b><br>${eventItems.join('<hr>')}');
    }

    final todoItems = <String>[];
    for (final t in baby.records('todos')) {
      final task = (t['task'] ?? '').toString().trim();
      if (task.isEmpty) continue;
      final prefix = t['done'] == true ? '[Done] ' : '';
      final due = formatDateWithoutYear((t['due'] ?? '').toString(), keepTime: true);
      todoItems.add(due.isNotEmpty ? '$prefix${esc(task)} ($due)' : '$prefix${esc(task)}');
    }
    if (todoItems.isNotEmpty) {
      otherParts.add('<b>To Do</b><br>${todoItems.join('<br>')}');
    }

    final fuItems = <String>[];
    for (final f in baby.records('follow_ups')) {
      final note = (f['note'] ?? '').toString().trim();
      if (note.isEmpty) continue;
      final donePrefix = f['done'] == true ? '[Done] ' : '';
      final ts = formatDateWithoutYear((f['timestamp'] ?? '').toString(), keepTime: true);
      fuItems.add(ts.isNotEmpty ? '$donePrefix$ts: ${esc(note)}' : '$donePrefix${esc(note)}');
    }
    if (fuItems.isNotEmpty) {
      otherParts.add('<b>Follow Up</b><br>${fuItems.join('<hr>')}');
    }

    if (baby.g('history').trim().isNotEmpty) {
      otherParts.add(
        '<b>History</b><br>${esc(formatDateWithoutYear(baby.g('history'), keepTime: true))}',
      );
    }
    if (baby.g('rounds').trim().isNotEmpty) {
      otherParts.add(
        '<b>Rounds</b><br>${esc(formatDateWithoutYear(baby.g('rounds'), keepTime: true))}',
      );
    }
    if (baby.g('imaging').trim().isNotEmpty) {
      otherParts.add(
        '<b>Imaging</b><br>${esc(formatDateWithoutYear(baby.g('imaging'), keepTime: true))}',
      );
    }

    final imgItems = <String>[];
    for (final r in baby.records('imaging_records')) {
      final type = (r['type'] ?? '').toString().trim();
      final date = formatDateWithoutYear((r['date'] ?? '').toString(), keepTime: true);
      final consultant = (r['consultant'] ?? '').toString().trim();
      final result = (r['result'] ?? '').toString().trim();
      if (type.isEmpty && result.isEmpty && consultant.isEmpty) continue;
      final head = [if (type.isNotEmpty) esc(type), if (date.isNotEmpty) esc(date)].join(' — ');
      final lines = <String>[
        if (head.isNotEmpty) head,
        if (consultant.isNotEmpty) 'Consultant: ${esc(consultant)}',
        if (result.isNotEmpty) esc(result),
      ];
      imgItems.add(lines.join('<br>'));
    }
    if (imgItems.isNotEmpty) {
      otherParts.add('<b>Imaging studies</b><br>${imgItems.join('<hr>')}');
    }

    final cultItems = <String>[];
    for (final r in baby.records('cultures')) {
      final type = (r['type'] ?? '').toString().trim();
      final date = formatDateWithoutYear((r['date'] ?? '').toString(), keepTime: true);
      final result = (r['result'] ?? '').toString().trim();
      if (type.isEmpty && result.isEmpty) continue;
      final head = [if (type.isNotEmpty) esc(type), if (date.isNotEmpty) esc(date)].join(' — ');
      final lines = <String>[if (head.isNotEmpty) head, if (result.isNotEmpty) esc(result)];
      cultItems.add(lines.join('<br>'));
    }
    if (cultItems.isNotEmpty) {
      otherParts.add('<b>Cultures</b><br>${cultItems.join('<hr>')}');
    }

    final noteParts = <String>[];
    for (final entry in baby.data.entries) {
      final keyLower = entry.key.toLowerCase();
      if (keyLower.contains('note') &&
          entry.value.trim().isNotEmpty &&
          keyLower != 'follow_ups' &&
          keyLower != 'feed_notes' &&
          keyLower != 'vent_notes') {
        noteParts.add(
          '<b>${esc(entry.key.replaceAll('_', ' '))}:</b> ${esc(formatDateWithoutYear(entry.value.trim(), keepTime: true))}',
        );
      }
    }
    for (final key in [
      'imaging_records',
      'cultures',
      'blood_products',
    ]) {
      for (final record in baby.records(key)) {
        final note = (record['notes'] ?? '').toString().trim();
        if (note.isNotEmpty) {
          final section = key == 'imaging_records'
              ? 'Imaging'
              : key == 'cultures'
                  ? 'Culture'
                  : 'Blood Product';
          final label = (record['name'] ?? record['type'] ?? '').toString().trim();
          final prefix = label.isNotEmpty ? '$section — ${esc(label)}' : section;
          noteParts.add(
            '<b>$prefix:</b> ${esc(formatDateWithoutYear(note, keepTime: true))}',
          );
        }
      }
    }
    if (noteParts.isNotEmpty) {
      otherParts.add('<b>Section Notes</b><br>${noteParts.join('<br>')}');
    }
    final othersHtml = otherParts.join('<hr>');

    out.write(
      '<tr><td class="patient">$patientHtml</td><td>$medicationHtml</td><td>$connectionHtml</td><td>$feedingHtml</td><td>$labsHtml</td><td>$ventilationHtml</td><td>$othersHtml</td></tr>',
    );
  }

  out.write('''</tbody></table>
<script>
(function(){var n=new Date();var d=document.getElementById('printDate');var t=document.getElementById('printTime');if(d){var dd=('0'+n.getDate()).slice(-2);var mm=('0'+(n.getMonth()+1)).slice(-2);d.textContent=dd+'/'+mm;}if(t)t.textContent=n.toLocaleTimeString([], {hour:'2-digit',minute:'2-digit'});})();
function saveAsPdf(){window.print();}
function saveOfflineCopy(){try{var html='<!DOCTYPE html>\\n'+document.documentElement.outerHTML;var b=new Blob([html],{type:'text/html;charset=utf-8'});var u=URL.createObjectURL(b);var a=document.createElement('a');a.href=u;a.download=(document.title||'Endorsement')+'.html';document.body.appendChild(a);a.click();a.remove();setTimeout(function(){URL.revokeObjectURL(u);},3000);}catch(e){window.print();}}
${autoPrint ? "window.addEventListener('load', function(){ setTimeout(function(){ window.print(); }, 400); });" : ''}</script>
</body></html>''');

  return out.toString();
}

void exportPatientsForPrint(
  BuildContext context, {
  required List<Patient> patients,
  String? departmentId,
  String chargeNurse = '',
  String shift = '',
  bool autoPrint = true,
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
    autoPrint: autoPrint,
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

void downloadEndorsementOfflineCopy(
  BuildContext context, {
  required List<Patient> patients,
  String? departmentId,
  String chargeNurse = '',
  String shift = '',
}) {
  if (patients.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('No patient cases to save.')),
    );
    return;
  }
  final deptId = departmentId ?? appState.selectedDeptId;
  final deptName = appState.departmentName(deptId);
  final fileName =
      '${_endorsementFileBase(patients: patients, departmentName: deptName)}.html';
  final htmlContent = buildEndorsementPrintHtml(
    patients: patients,
    departmentName: deptName,
    showNicuSticker: deptId == AppState.defaultDeptId,
    chargeNurse: chargeNurse,
    shift: shift,
    autoPrint: false,
  );
  final ok = web_platform.downloadTextFile(
    content: htmlContent,
    fileName: fileName,
  );
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Saved offline copy ($fileName) to your Downloads folder.'
              : 'Could not download file on this platform.',
        ),
      ),
    );
  }
}
