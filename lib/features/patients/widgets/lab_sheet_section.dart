import 'package:material_ui/material_ui.dart';
import '../../../core/ai/gemini_scanner.dart';
import '../../../core/clinical/clinical_alerts.dart';
import '../../../core/platform/web_platform.dart' as web_platform;
import '../../../core/theme/medicus_theme.dart';
import '../../../models/patient.dart';
import '../../../state/app_state.dart';
import '../../../state/patient_store.dart';
import 'patient_common.dart';

class _LabEntry {
  final int index;
  final String test;
  final String value;
  final String dateRaw;
  final String dayKey;
  final String timePart;
  final String author;

  const _LabEntry({
    required this.index,
    required this.test,
    required this.value,
    required this.dateRaw,
    required this.dayKey,
    required this.timePart,
    required this.author,
  });
}

String extractLabDayKey(String rawDate) {
  final raw = rawDate.trim();
  if (raw.isEmpty) return 'Undated';
  final isoMatch = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(raw);
  if (isoMatch != null) {
    final y = isoMatch.group(1)!;
    final m = isoMatch.group(2)!.padLeft(2, '0');
    final d = isoMatch.group(3)!.padLeft(2, '0');
    return '$y-$m-$d';
  }
  final slashMatch =
      RegExp(r'^(\d{1,2})[/.-](\d{1,2})[/.-](\d{2,4})').firstMatch(raw);
  if (slashMatch != null) {
    final d = slashMatch.group(1)!.padLeft(2, '0');
    final m = slashMatch.group(2)!.padLeft(2, '0');
    var y = slashMatch.group(3)!;
    if (y.length == 2) y = '20$y';
    return '$y-$m-$d';
  }
  return 'Undated';
}

String _extractTimePart(String rawDate) {
  final m = RegExp(r'(\d{1,2}:\d{2})').firstMatch(rawDate);
  return m?.group(1) ?? '';
}

String _formatDayLabel(String dayKey) {
  if (dayKey == 'Undated') return 'Undated';
  final parts = dayKey.split('-');
  if (parts.length != 3) return dayKey;
  final dt = DateTime.tryParse(dayKey);
  if (dt == null) return dayKey;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final target = DateTime(dt.year, dt.month, dt.day);
  final diff = today.difference(target).inDays;
  final short = '${parts[2]}/${parts[1]}/${parts[0]}';
  if (diff == 0) return 'Today\n$short';
  if (diff == 1) return 'Yesterday\n$short';
  return short;
}

String _formatDayInline(String dayKey) =>
    _formatDayLabel(dayKey).replaceAll('\n', ' · ');

enum _LabPanel { none, daySheet, singleLab, manageNames, editCell }

class LabSheetSection extends StatefulWidget {
  final Patient patient;
  final bool readOnly;

  const LabSheetSection({
    super.key,
    required this.patient,
    this.readOnly = false,
  });

  @override
  State<LabSheetSection> createState() => _LabSheetSectionState();
}

class _LabSheetSectionState extends State<LabSheetSection> {
  bool _sheetView = true;
  bool _showAllRows = false;
  bool _scanning = false;
  String? _scanBanner;
  _LabPanel _activePanel = _LabPanel.none;

  // Day sheet state
  DateTime _selectedDate = DateTime.now();
  final _dayTimeCtrl = TextEditingController();
  final _dayNewTestCtrl = TextEditingController();
  final Map<String, TextEditingController> _dayCtrls = {};
  String? _dayAddErr;

  // Single lab state
  final _singleNameCtrl = TextEditingController();
  final _singleValCtrl = TextEditingController();
  final _singleDateCtrl = TextEditingController();

  // Manage lab names state
  final _manageNewCtrl = TextEditingController();
  String? _manageErr;

  // Edit cell state
  String _cellTestName = '';
  String _cellDayKey = '';
  _LabEntry? _cellExisting;
  final _cellValCtrl = TextEditingController();
  final _cellDateCtrl = TextEditingController();

  Patient get p => widget.patient;

  @override
  void dispose() {
    _dayTimeCtrl.dispose();
    _dayNewTestCtrl.dispose();
    for (final c in _dayCtrls.values) {
      c.dispose();
    }
    _singleNameCtrl.dispose();
    _singleValCtrl.dispose();
    _singleDateCtrl.dispose();
    _manageNewCtrl.dispose();
    _cellValCtrl.dispose();
    _cellDateCtrl.dispose();
    super.dispose();
  }

  String _dayKeyFor(DateTime dt) =>
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  List<_LabEntry> _parseEntries() {
    final lines = p.lines('labs');
    final entries = <_LabEntry>[];
    for (var i = 0; i < lines.length; i++) {
      final parts = lines[i].split('|');
      final test = parts.isNotEmpty ? parts[0].trim() : '';
      if (test.isEmpty) continue;
      final value = parts.length > 1 ? parts[1].trim() : '';
      final dateRaw = parts.length > 2 ? parts[2].trim() : '';
      final author = parts.length > 3 ? parts[3].trim() : '';
      entries.add(_LabEntry(
        index: i,
        test: test,
        value: value,
        dateRaw: dateRaw,
        dayKey: extractLabDayKey(dateRaw),
        timePart: _extractTimePart(dateRaw),
        author: author,
      ));
    }
    return entries;
  }

  List<String> _sortedDays(List<_LabEntry> entries) {
    final days = entries.map((e) => e.dayKey).toSet().toList();
    days.sort((a, b) {
      if (a == 'Undated') return 1;
      if (b == 'Undated') return -1;
      return b.compareTo(a);
    });
    return days;
  }

  void _saveLines(List<String> lines) {
    patientStore.updateField(p, 'labs', lines.join('\n'), immediate: true);
  }

  void _syncDayControllers(String dayKey) {
    final entries = _parseEntries().where((e) => e.dayKey == dayKey).toList();
    final byTest = <String, String>{};
    for (final e in entries) {
      byTest[e.test.toLowerCase()] = e.value;
    }
    final allTests = <String>{
      ...appState.labNames,
      for (final e in entries) e.test,
    };
    for (final t in allTests) {
      final ctrl = _dayCtrls.putIfAbsent(t, () => TextEditingController());
      ctrl.text = byTest[t.toLowerCase()] ?? '';
    }
  }

  Future<void> _scanPhoto({bool preferCamera = false}) async {
    if (widget.readOnly || _scanning) return;
    if (!appState.hasGeminiApiKey) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Open Account settings and add your Gemini API key first to scan lab photos.',
          ),
        ),
      );
      return;
    }
    final img = await web_platform.pickImageBase64(preferCamera: preferCamera);
    if (img == null || !mounted) return;
    setState(() {
      _scanning = true;
      _scanBanner = null;
    });
    try {
      final result = await scanLabPhoto(
        apiKey: appState.geminiApiKey,
        image: img,
        knownLabNames: appState.labNames,
      );
      if (!mounted) return;
      final now = DateTime.now();
      _selectedDate = result.dateIso != null
          ? (DateTime.tryParse(result.dateIso!) ?? now)
          : now;
      _dayTimeCtrl.text =
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
      _syncDayControllers(_dayKeyFor(_selectedDate));

      var matchedCount = 0;
      for (final entry in result.values.entries) {
        String targetName = entry.key.trim();
        final existingCanonical = appState.labNames.firstWhere(
          (n) => n.toLowerCase() == targetName.toLowerCase(),
          orElse: () => '',
        );
        if (existingCanonical.isNotEmpty) {
          targetName = existingCanonical;
        } else {
          await appState.addLabName(targetName);
        }
        final ctrl =
            _dayCtrls.putIfAbsent(targetName, () => TextEditingController());
        ctrl.text = entry.value;
        matchedCount++;
      }

      setState(() {
        _activePanel = _LabPanel.daySheet;
        _scanBanner =
            'Extracted $matchedCount lab value(s) from photo. Please review carefully before tapping Save Day Labs.';
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Scan failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  void _openDaySheet({String? initialDayKey}) {
    if (widget.readOnly) return;
    _scanBanner = null;
    final now = DateTime.now();
    _selectedDate = initialDayKey != null && initialDayKey != 'Undated'
        ? (DateTime.tryParse(initialDayKey) ?? now)
        : now;
    _dayTimeCtrl.text =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    _dayNewTestCtrl.clear();
    _dayAddErr = null;
    _syncDayControllers(_dayKeyFor(_selectedDate));
    setState(() => _activePanel = _LabPanel.daySheet);
  }

  void _saveDaySheet() {
    final dayKey = _dayKeyFor(_selectedDate);
    final t = _dayTimeCtrl.text.trim();
    final stamp = t.isEmpty ? dayKey : '$dayKey $t';
    final author = appState.currentUserName;

    final existingLines = p.lines('labs');
    final kept = <String>[];
    final editedLower = _dayCtrls.keys.map((k) => k.toLowerCase()).toSet();
    for (final line in existingLines) {
      final parts = line.split('|');
      final test = parts.isNotEmpty ? parts[0].trim() : '';
      final dRaw = parts.length > 2 ? parts[2].trim() : '';
      if (extractLabDayKey(dRaw) == dayKey &&
          editedLower.contains(test.toLowerCase())) {
        continue;
      }
      kept.add(line);
    }
    for (final entry in _dayCtrls.entries) {
      final val = entry.value.text.trim().replaceAll('|', '/');
      if (val.isNotEmpty) {
        kept.add('${entry.key}|$val|$stamp|$author');
      }
    }
    _saveLines(kept);
    setState(() => _activePanel = _LabPanel.none);
  }

  void _openSingleLab() {
    if (widget.readOnly) return;
    _singleNameCtrl.clear();
    _singleValCtrl.clear();
    _singleDateCtrl.text = DateTime.now().toString().substring(0, 16);
    setState(() => _activePanel = _LabPanel.singleLab);
  }

  Future<void> _saveSingleLab() async {
    final nVal = _singleNameCtrl.text.trim().replaceAll('|', '/');
    final vVal = _singleValCtrl.text.trim().replaceAll('|', '/');
    final dVal = _singleDateCtrl.text.trim().replaceAll('|', '/');
    if (nVal.isEmpty) return;
    if (!appState.labNames.any((x) => x.toLowerCase() == nVal.toLowerCase())) {
      await appState.addLabName(nVal);
    }
    _saveLines([
      ...p.lines('labs'),
      '$nVal|$vVal|$dVal|${appState.currentUserName}',
    ]);
    if (mounted) setState(() => _activePanel = _LabPanel.none);
  }

  void _openManageNames() {
    _manageNewCtrl.clear();
    _manageErr = null;
    setState(() => _activePanel =
        _activePanel == _LabPanel.manageNames ? _LabPanel.none : _LabPanel.manageNames);
  }

  void _openEditCell(String testName, String dayKey, _LabEntry? existing) {
    if (widget.readOnly) return;
    final now = DateTime.now();
    final timeStr = existing?.timePart.isNotEmpty == true
        ? existing!.timePart
        : '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    _cellTestName = testName;
    _cellDayKey = dayKey;
    _cellExisting = existing;
    _cellValCtrl.text = existing?.value ?? '';
    _cellDateCtrl.text = existing?.dateRaw.isNotEmpty == true
        ? existing!.dateRaw
        : (dayKey == 'Undated' ? '' : '$dayKey $timeStr');
    setState(() => _activePanel = _LabPanel.editCell);
  }

  void _saveCellEdit() {
    final newVal = _cellValCtrl.text.trim().replaceAll('|', '/');
    final newDate = _cellDateCtrl.text.trim().replaceAll('|', '/');
    final next = p.lines('labs');
    final line = '$_cellTestName|$newVal|$newDate|${appState.currentUserName}';
    if (_cellExisting != null) {
      if (newVal.isEmpty) {
        next.removeAt(_cellExisting!.index);
      } else {
        next[_cellExisting!.index] = line;
      }
    } else if (newVal.isNotEmpty) {
      next.add(line);
    }
    _saveLines(next);
    setState(() => _activePanel = _LabPanel.none);
  }

  void _deleteCellEdit() {
    if (_cellExisting == null) return;
    final next = p.lines('labs')..removeAt(_cellExisting!.index);
    _saveLines(next);
    setState(() => _activePanel = _LabPanel.none);
  }

  Widget _panelShell(String title, Widget child) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 10, bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF162238) : const Color(0xFFF4F8FC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: MC.accentOf(context).withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13.5,
                  color: MC.headingOf(context),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Close',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close, size: 18),
              onPressed: () => setState(() => _activePanel = _LabPanel.none),
            ),
          ]),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }

  Widget _buildInlinePanel() {
    switch (_activePanel) {
      case _LabPanel.none:
        return const SizedBox.shrink();
      case _LabPanel.daySheet:
        final currentDay = _dayKeyFor(_selectedDate);
        final testNames = <String>[
          ...appState.labNames,
          for (final k in _dayCtrls.keys)
            if (!appState.labNames
                .any((x) => x.toLowerCase() == k.toLowerCase()))
              k,
        ];
        return _panelShell(
          'Daily Lab Sheet · ${_formatDayInline(currentDay)}',
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _selectedDate,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2035),
                    );
                    if (picked != null) {
                      setState(() {
                        _selectedDate = picked;
                        _syncDayControllers(_dayKeyFor(picked));
                      });
                    }
                  },
                  icon: const Icon(Icons.calendar_today, size: 16),
                  label: Text('Date: $currentDay'),
                ),
                SizedBox(
                  width: 145,
                  child: TextField(
                    controller: _dayTimeCtrl,
                    decoration: InputDecoration(
                      labelText: 'Time',
                      hintText: 'HH:MM',
                      suffixIcon: IconButton(
                        tooltip: 'Pick time',
                        icon: const Icon(Icons.access_time, size: 18),
                        onPressed: () async {
                          final picked = await showTimePicker(
                            context: context,
                            initialTime: TimeOfDay.now(),
                          );
                          if (picked != null && mounted) {
                            setState(() {
                              _dayTimeCtrl.text =
                                  '${picked.hour.toString().padLeft(2, "0")}:${picked.minute.toString().padLeft(2, "0")}';
                            });
                          }
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _dayNewTestCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Add custom lab test name',
                    hintText: 'e.g. Retic, Ferritin, Lactate',
                  ),
                  onSubmitted: (_) async {
                    final name = _dayNewTestCtrl.text.trim();
                    final err = await appState.addLabName(name);
                    if (err == null) {
                      _dayCtrls.putIfAbsent(
                          name, () => TextEditingController());
                      _dayNewTestCtrl.clear();
                      setState(() => _dayAddErr = null);
                    } else {
                      setState(() => _dayAddErr = err);
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  final name = _dayNewTestCtrl.text.trim();
                  final err = await appState.addLabName(name);
                  if (err == null) {
                    _dayCtrls.putIfAbsent(name, () => TextEditingController());
                    _dayNewTestCtrl.clear();
                    setState(() => _dayAddErr = null);
                  } else {
                    setState(() => _dayAddErr = err);
                  }
                },
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Add test'),
              ),
            ]),
            if (_dayAddErr != null) ...[
              const SizedBox(height: 4),
              Text(_dayAddErr!,
                  style: const TextStyle(color: Colors.red, fontSize: 12)),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final test in testNames)
                  SizedBox(
                    width: 145,
                    child: TextField(
                      controller: _dayCtrls.putIfAbsent(
                          test, () => TextEditingController()),
                      decoration: InputDecoration(
                        labelText: test,
                        isDense: true,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              TextButton(
                onPressed: () => setState(() => _activePanel = _LabPanel.none),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _saveDaySheet,
                child: const Text('Save Day Labs'),
              ),
            ]),
          ]),
        );

      case _LabPanel.singleLab:
        return _panelShell(
          'Add single lab',
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final x in appState.labNames)
                ActionChip(
                  label: Text(x),
                  onPressed: () => setState(() => _singleNameCtrl.text = x),
                ),
            ]),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              SizedBox(
                width: 180,
                child: TextField(
                  controller: _singleNameCtrl,
                  decoration: const InputDecoration(labelText: 'Test name'),
                ),
              ),
              SizedBox(
                width: 130,
                child: TextField(
                  controller: _singleValCtrl,
                  decoration: const InputDecoration(labelText: 'Value'),
                ),
              ),
              SizedBox(
                width: 210,
                child: DatePickerTextField(
                  controller: _singleDateCtrl,
                  label: 'Date / time',
                  includeTime: true,
                ),
              ),
            ]),
            const SizedBox(height: 10),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              TextButton(
                onPressed: () => setState(() => _activePanel = _LabPanel.none),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _saveSingleLab,
                child: const Text('Add'),
              ),
            ]),
          ]),
        );

      case _LabPanel.manageNames:
        return _panelShell(
          'Manage Lab Test Names',
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (!widget.readOnly) ...[
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _manageNewCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Add new lab test',
                      hintText: 'e.g. Retic, Ferritin, Lactate, GGT',
                    ),
                    onSubmitted: (_) async {
                      final res = await appState.addLabName(_manageNewCtrl.text);
                      if (res == null) {
                        _manageNewCtrl.clear();
                        setState(() => _manageErr = null);
                      } else {
                        setState(() => _manageErr = res);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: () async {
                    final res = await appState.addLabName(_manageNewCtrl.text);
                    if (res == null) {
                      _manageNewCtrl.clear();
                      setState(() => _manageErr = null);
                    } else {
                      setState(() => _manageErr = res);
                    }
                  },
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add'),
                ),
              ]),
              if (_manageErr != null) ...[
                const SizedBox(height: 6),
                Text(_manageErr!,
                    style: const TextStyle(color: Colors.red, fontSize: 12)),
              ],
              const SizedBox(height: 12),
            ],
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final name in appState.labNames)
                  InputChip(
                    label: Text(name),
                    onDeleted: widget.readOnly
                        ? null
                        : () => appState.removeLabName(name),
                  ),
              ],
            ),
          ]),
        );

      case _LabPanel.editCell:
        return _panelShell(
          '$_cellTestName · ${_formatDayInline(_cellDayKey)}',
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              SizedBox(
                width: 160,
                child: TextField(
                  controller: _cellValCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Value'),
                ),
              ),
              SizedBox(
                width: 220,
                child: DatePickerTextField(
                  controller: _cellDateCtrl,
                  label: 'Date / time',
                  includeTime: true,
                ),
              ),
            ]),
            const SizedBox(height: 10),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              if (_cellExisting != null)
                TextButton(
                  onPressed: _deleteCellEdit,
                  child: const Text('Delete',
                      style: TextStyle(color: Colors.red)),
                ),
              TextButton(
                onPressed: () => setState(() => _activePanel = _LabPanel.none),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _saveCellEdit,
                child: const Text('Save'),
              ),
            ]),
          ]),
        );
    }
  }

  Widget _buildSheetMatrix(List<_LabEntry> entries) {
    final days = _sortedDays(entries);
    if (days.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Text(
          'No lab results recorded yet. Tap "Add Day Labs" to fill today\'s lab sheet.',
          style: TextStyle(color: MC.muted),
        ),
      );
    }

    final cellMap = <String, Map<String, _LabEntry>>{};
    final recordedTests = <String>[];
    final seenLower = <String>{};
    for (final e in entries) {
      final lower = e.test.toLowerCase();
      cellMap.putIfAbsent(lower, () => {})[e.dayKey] = e;
      if (seenLower.add(lower)) recordedTests.add(e.test);
    }

    final displayTests = <String>[];
    final addedLower = <String>{};
    if (_showAllRows) {
      for (final t in appState.labNames) {
        if (addedLower.add(t.toLowerCase())) displayTests.add(t);
      }
    } else {
      for (final t in appState.labNames) {
        if (cellMap.containsKey(t.toLowerCase()) &&
            addedLower.add(t.toLowerCase())) {
          displayTests.add(t);
        }
      }
    }
    for (final t in recordedTests) {
      if (addedLower.add(t.toLowerCase())) displayTests.add(t);
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final headerBg = isDark ? const Color(0xFF1A2942) : const Color(0xFFF0F4F9);
    final borderColor =
        isDark ? const Color(0xFF2B3B55) : const Color(0xFFDDE3EC);
    final muted = MC.mutedOf(context);
    final accent = MC.accentOf(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Table(
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            border: TableBorder.all(color: borderColor, width: 1),
            columnWidths: {
              0: const FixedColumnWidth(115),
              for (var i = 0; i < days.length; i++)
                i + 1: const FixedColumnWidth(105),
            },
            children: [
              TableRow(
                decoration: BoxDecoration(color: headerBg),
                children: [
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    child: Text(
                      'Lab Test',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                    ),
                  ),
                  for (final day in days)
                    InkWell(
                      onTap: widget.readOnly
                          ? null
                          : () => _openDaySheet(initialDayKey: day),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 6),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _formatDayLabel(day),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 11.5,
                              ),
                            ),
                            if (!widget.readOnly && day != 'Undated')
                              Text(
                                'Tap to edit',
                                style: TextStyle(fontSize: 9.5, color: accent),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              for (final test in displayTests)
                TableRow(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      child: Text(
                        test,
                        style: const TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 12.5),
                      ),
                    ),
                    for (final day in days)
                      Builder(builder: (_) {
                        final item = cellMap[test.toLowerCase()]?[day];
                        final val = item?.value ?? '';
                        final flag =
                            val.isEmpty ? null : evaluateLabValue(test, val);
                        final isCrit = flag != null && flag.severity.isCritical;
                        final isAbn = flag != null && flag.severity.isAbnormal;
                        final valColor = isCrit
                            ? const Color(0xFFD64545)
                            : isAbn
                                ? const Color(0xFFE8A317)
                                : null;
                        final tipParts = <String>[
                          if (flag != null) 'Ref: ${flag.referenceHint}',
                          if (item != null && item.timePart.isNotEmpty)
                            'Time: ${item.timePart}',
                          if (item != null && item.author.isNotEmpty)
                            'by ${item.author}',
                        ];
                        return InkWell(
                          onTap: widget.readOnly
                              ? null
                              : () => _openEditCell(test, day, item),
                          child: Tooltip(
                            message: tipParts.isEmpty
                                ? (widget.readOnly ? '' : 'Tap to enter $test')
                                : tipParts.join(' · '),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 8),
                              color: isCrit
                                  ? const Color(0xFFD64545)
                                      .withValues(alpha: 0.08)
                                  : isAbn
                                      ? const Color(0xFFE8A317)
                                          .withValues(alpha: 0.08)
                                      : null,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    val.isEmpty ? '—' : val,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: val.isEmpty
                                          ? FontWeight.w400
                                          : FontWeight.w700,
                                      color: val.isEmpty ? muted : valColor,
                                    ),
                                  ),
                                  if (item != null &&
                                      item.author.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      item.author,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontSize: 9.5, color: muted),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        TextButton.icon(
          onPressed: () => setState(() => _showAllRows = !_showAllRows),
          icon: Icon(
              _showAllRows ? Icons.compress : Icons.table_rows_outlined,
              size: 16),
          label: Text(_showAllRows
              ? 'Show recorded tests only'
              : 'Show all ${appState.labNames.length} lab tests'),
        ),
      ],
    );
  }

  Widget _buildDailyList(List<_LabEntry> entries) {
    final days = _sortedDays(entries);
    if (days.isEmpty) {
      return const Text('No labs recorded yet.',
          style: TextStyle(color: MC.muted));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final day in days) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 6),
            child: Row(children: [
              Icon(Icons.calendar_today, size: 14, color: MC.accentOf(context)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _formatDayInline(day),
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: MC.headingOf(context),
                      fontSize: 13),
                ),
              ),
              if (!widget.readOnly && day != 'Undated')
                TextButton(
                  onPressed: () => _openDaySheet(initialDayKey: day),
                  child: const Text('Edit day'),
                ),
            ]),
          ),
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: Column(children: [
              for (final e in entries.where((x) => x.dayKey == day))
                Builder(builder: (_) {
                  final flag = evaluateLabValue(e.test, e.value);
                  final isCrit = flag != null && flag.severity.isCritical;
                  final isAbn = flag != null && flag.severity.isAbnormal;
                  final valColor = isCrit
                      ? const Color(0xFFD64545)
                      : isAbn
                          ? const Color(0xFFE8A317)
                          : null;
                  return ListTile(
                    dense: true,
                    onTap: widget.readOnly
                        ? null
                        : () => _openEditCell(e.test, day, e),
                    title: Row(children: [
                      Expanded(
                        child: Text(e.test,
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
                      ),
                      Text(
                        e.value,
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: valColor),
                      ),
                      if (isAbn) ...[
                        const SizedBox(width: 6),
                        StatusChip(
                          flag.severity.shortLabel,
                          isCrit
                              ? const Color(0xFFD64545)
                              : const Color(0xFFE8A317),
                        ),
                      ],
                    ]),
                    subtitle: Text([
                      if (e.dateRaw.isNotEmpty) e.dateRaw,
                      if (e.author.isNotEmpty) 'by ${e.author}',
                    ].join(' · ')),
                    trailing: widget.readOnly
                        ? null
                        : Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Edit lab',
                                icon: const Icon(Icons.edit_outlined, size: 17),
                                onPressed: () =>
                                    _openEditCell(e.test, day, e),
                              ),
                              IconButton(
                                tooltip: 'Delete lab',
                                icon: const Icon(Icons.delete_outline,
                                    size: 17, color: Colors.red),
                                onPressed: () {
                                  final next = p.lines('labs')
                                    ..removeAt(e.index);
                                  _saveLines(next);
                                },
                              ),
                            ],
                          ),
                  );
                }),
            ]),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final entries = _parseEntries();
        final labsMeta = p.meta['labs'];
        final hasUnread =
            appState.hasUnreadInKeys(p.id, p.meta, const ['labs']);
        return SectionCard(
          title: 'Lab Sheet (by Day)',
          trailing: SegmentedButton<bool>(
            segments: const [
              ButtonSegment(
                  value: true,
                  icon: Icon(Icons.grid_on, size: 15),
                  label: Text('Sheet')),
              ButtonSegment(
                  value: false,
                  icon: Icon(Icons.view_agenda_outlined, size: 15),
                  label: Text('By Day')),
            ],
            selected: {_sheetView},
            onSelectionChanged: (s) => setState(() => _sheetView = s.first),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (labsMeta != null || hasUnread)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(children: [
                    if (hasUnread) ...[
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: Color(0xFF7B5CF0),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    if (labsMeta != null)
                      Text(
                        'Last updated by ${labsMeta.by}',
                        style: TextStyle(
                            fontSize: 11.5, color: MC.mutedOf(context)),
                      ),
                  ]),
                ),
              Wrap(spacing: 8, runSpacing: 8, children: [
                if (!widget.readOnly)
                  FilledButton.icon(
                    onPressed: _scanning
                        ? null
                        : () => _scanPhoto(preferCamera: true),
                    icon: _scanning
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.camera_alt_outlined, size: 17),
                    label: Text(_scanning ? 'Reading...' : 'Scan Lab'),
                  ),
                if (!widget.readOnly)
                  OutlinedButton.icon(
                    onPressed: _scanning
                        ? null
                        : () => _scanPhoto(preferCamera: false),
                    icon: const Icon(Icons.photo_library_outlined, size: 17),
                    label: const Text('From Photo'),
                  ),
                if (!widget.readOnly)
                  OutlinedButton.icon(
                    onPressed: () => _activePanel == _LabPanel.daySheet
                        ? setState(() => _activePanel = _LabPanel.none)
                        : _openDaySheet(),
                    icon: const Icon(Icons.edit_calendar_outlined, size: 17),
                    label: const Text('Add Day Labs'),
                  ),
                if (!widget.readOnly)
                  OutlinedButton.icon(
                    onPressed: () => _activePanel == _LabPanel.singleLab
                        ? setState(() => _activePanel = _LabPanel.none)
                        : _openSingleLab(),
                    icon: const Icon(Icons.add, size: 17),
                    label: const Text('Single Lab'),
                  ),
                OutlinedButton.icon(
                  onPressed: _openManageNames,
                  icon: const Icon(Icons.science_outlined, size: 17),
                  label: Text('Lab Names (${appState.labNames.length})'),
                ),
              ]),
              if (_scanBanner != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD97706).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: const Color(0xFFD97706).withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(children: [
                    const Icon(Icons.fact_check_outlined,
                        size: 18, color: Color(0xFFD97706)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _scanBanner!,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ]),
                ),
              ],
              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                child: _buildInlinePanel(),
              ),
              const SizedBox(height: 12),
              _sheetView
                  ? _buildSheetMatrix(entries)
                  : _buildDailyList(entries),
            ],
          ),
        );
      },
    );
  }
}
