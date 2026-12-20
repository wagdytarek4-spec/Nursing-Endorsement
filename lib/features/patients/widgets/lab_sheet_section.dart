import 'package:material_ui/material_ui.dart';
import '../../../core/clinical/clinical_alerts.dart';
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

  Patient get p => widget.patient;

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
      return b.compareTo(a); // newest day first
    });
    return days;
  }

  void _saveLines(List<String> lines) {
    patientStore.updateField(p, 'labs', lines.join('\n'), immediate: true);
  }

  Future<void> _manageLabNamesDialog() async {
    final newCtrl = TextEditingController();
    String? err;
    await showDialog<void>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, setD) => ListenableBuilder(
          listenable: appState,
          builder: (d, _) => AlertDialog(
            title: const Text('Lab Test Names'),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!widget.readOnly) ...[
                      Row(children: [
                        Expanded(
                          child: TextField(
                            controller: newCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Add new lab test',
                              hintText: 'e.g. Retic, Ferritin, Lactate, GGT',
                            ),
                            onSubmitted: (_) async {
                              final res =
                                  await appState.addLabName(newCtrl.text);
                              if (res == null) {
                                newCtrl.clear();
                                setD(() => err = null);
                              } else {
                                setD(() => err = res);
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.icon(
                          onPressed: () async {
                            final res = await appState.addLabName(newCtrl.text);
                            if (res == null) {
                              newCtrl.clear();
                              setD(() => err = null);
                            } else {
                              setD(() => err = res);
                            }
                          },
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Add'),
                        ),
                      ]),
                      if (err != null) ...[
                        const SizedBox(height: 6),
                        Text(err!,
                            style: const TextStyle(
                                color: Colors.red, fontSize: 12)),
                      ],
                      const SizedBox(height: 14),
                    ],
                    const Text(
                      'Available tests in Lab Sheet:',
                      style: TextStyle(fontSize: 12, color: MC.muted),
                    ),
                    const SizedBox(height: 8),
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
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(d),
                  child: const Text('Done')),
            ],
          ),
        ),
      ),
    );
    newCtrl.dispose();
  }

  Future<void> _openDaySheetDialog({String? initialDayKey}) async {
    if (widget.readOnly) return;
    final now = DateTime.now();
    var selectedDate = initialDayKey != null && initialDayKey != 'Undated'
        ? (DateTime.tryParse(initialDayKey) ?? now)
        : now;
    final timeCtrl = TextEditingController(
      text:
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
    );
    final newTestCtrl = TextEditingController();
    final controllers = <String, TextEditingController>{};

    void syncControllersForDay(String dayKey) {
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
        final ctrl = controllers.putIfAbsent(t, () => TextEditingController());
        ctrl.text = byTest[t.toLowerCase()] ?? '';
      }
    }

    String dayKeyFor(DateTime dt) =>
        '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

    syncControllersForDay(dayKeyFor(selectedDate));
    String? addErr;

    final saved = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, setD) {
          final currentDay = dayKeyFor(selectedDate);
          final testNames = <String>[
            ...appState.labNames,
            for (final k in controllers.keys)
              if (!appState.labNames
                  .any((x) => x.toLowerCase() == k.toLowerCase()))
                k,
          ];
          return AlertDialog(
            title: Text('Daily Lab Sheet · ${_formatDayInline(currentDay)}'),
            content: SizedBox(
              width: 560,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: d,
                              initialDate: selectedDate,
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2035),
                            );
                            if (picked != null) {
                              setD(() {
                                selectedDate = picked;
                                syncControllersForDay(dayKeyFor(picked));
                              });
                            }
                          },
                          icon: const Icon(Icons.calendar_today, size: 16),
                          label: Text('Date: $currentDay'),
                        ),
                        SizedBox(
                          width: 130,
                          child: TextField(
                            controller: timeCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Time',
                              hintText: 'HH:MM',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(
                        child: TextField(
                          controller: newTestCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Add custom lab test name',
                            hintText: 'e.g. Retic, Ferritin, Lactate',
                          ),
                          onSubmitted: (_) async {
                            final name = newTestCtrl.text.trim();
                            final err = await appState.addLabName(name);
                            if (err == null) {
                              controllers.putIfAbsent(
                                  name, () => TextEditingController());
                              newTestCtrl.clear();
                              setD(() => addErr = null);
                            } else {
                              setD(() => addErr = err);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final name = newTestCtrl.text.trim();
                          final err = await appState.addLabName(name);
                          if (err == null) {
                            controllers.putIfAbsent(
                                name, () => TextEditingController());
                            newTestCtrl.clear();
                            setD(() => addErr = null);
                          } else {
                            setD(() => addErr = err);
                          }
                        },
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('Add test'),
                      ),
                    ]),
                    if (addErr != null) ...[
                      const SizedBox(height: 4),
                      Text(addErr!,
                          style:
                              const TextStyle(color: Colors.red, fontSize: 12)),
                    ],
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final test in testNames)
                          SizedBox(
                            width: 165,
                            child: TextField(
                              controller: controllers.putIfAbsent(
                                  test, () => TextEditingController()),
                              decoration: InputDecoration(
                                labelText: test,
                                isDense: true,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(d, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(d, true),
                child: const Text('Save Day Labs'),
              ),
            ],
          );
        },
      ),
    );

    if (saved == true) {
      final dayKey = dayKeyFor(selectedDate);
      final t = timeCtrl.text.trim();
      final stamp = t.isEmpty ? dayKey : '$dayKey $t';
      final author = appState.currentUserName;

      // Remove existing entries for this day that are being replaced/cleared
      final existingLines = p.lines('labs');
      final kept = <String>[];
      final editedLower = controllers.keys.map((k) => k.toLowerCase()).toSet();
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
      for (final entry in controllers.entries) {
        final val = entry.value.text.trim().replaceAll('|', '/');
        if (val.isNotEmpty) {
          kept.add('${entry.key}|$val|$stamp|$author');
        }
      }
      _saveLines(kept);
    }

    timeCtrl.dispose();
    newTestCtrl.dispose();
    for (final c in controllers.values) {
      c.dispose();
    }
  }

  Future<void> _addSingleLab() async {
    if (widget.readOnly) return;
    final n = TextEditingController();
    final v = TextEditingController();
    final date = TextEditingController(
      text: DateTime.now().toString().substring(0, 16),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => ListenableBuilder(
        listenable: appState,
        builder: (d, _) => AlertDialog(
          title: const Text('Add single lab'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final x in appState.labNames)
                      ActionChip(label: Text(x), onPressed: () => n.text = x),
                  ]),
                  const SizedBox(height: 10),
                  TextField(
                      controller: n,
                      decoration: const InputDecoration(labelText: 'Test name')),
                  const SizedBox(height: 10),
                  TextField(
                      controller: v,
                      decoration: const InputDecoration(labelText: 'Value')),
                  const SizedBox(height: 10),
                  TextField(
                      controller: date,
                      decoration: const InputDecoration(
                          labelText: 'Date / time performed')),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
    final nVal = n.text.trim().replaceAll('|', '/');
    final vVal = v.text.trim().replaceAll('|', '/');
    final dVal = date.text.trim().replaceAll('|', '/');
    n.dispose();
    v.dispose();
    date.dispose();
    if (ok == true && nVal.isNotEmpty) {
      if (!appState.labNames
          .any((x) => x.toLowerCase() == nVal.toLowerCase())) {
        await appState.addLabName(nVal);
      }
      _saveLines([
        ...p.lines('labs'),
        '$nVal|$vVal|$dVal|${appState.currentUserName}',
      ]);
    }
  }

  Future<void> _editCellDialog(String testName, String dayKey,
      _LabEntry? existing) async {
    if (widget.readOnly) return;
    final valCtrl = TextEditingController(text: existing?.value ?? '');
    final now = DateTime.now();
    final timeStr = existing?.timePart.isNotEmpty == true
        ? existing!.timePart
        : '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final dateCtrl = TextEditingController(
      text: existing?.dateRaw.isNotEmpty == true
          ? existing!.dateRaw
          : (dayKey == 'Undated' ? '' : '$dayKey $timeStr'),
    );
    final action = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('$testName · ${_formatDayInline(dayKey)}'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: valCtrl,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Value'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: dateCtrl,
            decoration: const InputDecoration(labelText: 'Date / time'),
          ),
        ]),
        actions: [
          if (existing != null)
            TextButton(
              onPressed: () => Navigator.pop(d, 'delete'),
              child:
                  const Text('Delete', style: TextStyle(color: Colors.red)),
            ),
          TextButton(
            onPressed: () => Navigator.pop(d, 'cancel'),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, 'save'),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    final newVal = valCtrl.text.trim().replaceAll('|', '/');
    final newDate = dateCtrl.text.trim().replaceAll('|', '/');
    valCtrl.dispose();
    dateCtrl.dispose();

    if (action == 'delete' && existing != null) {
      final next = p.lines('labs')..removeAt(existing.index);
      _saveLines(next);
    } else if (action == 'save') {
      final next = p.lines('labs');
      final line = '$testName|$newVal|$newDate|${appState.currentUserName}';
      if (existing != null) {
        if (newVal.isEmpty) {
          next.removeAt(existing.index);
        } else {
          next[existing.index] = line;
        }
      } else if (newVal.isNotEmpty) {
        next.add(line);
      }
      _saveLines(next);
    }
  }

  Widget _buildSheetMatrix(List<_LabEntry> entries) {
    final days = _sortedDays(entries);
    if (days.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'No lab results recorded yet. Tap "Add Day Labs" to fill today\'s lab sheet.',
              style: TextStyle(color: MC.muted),
            ),
          ],
        ),
      );
    }

    // Lookup: testLower -> dayKey -> latest entry for that day
    final cellMap = <String, Map<String, _LabEntry>>{};
    final recordedTests = <String>[];
    final seenLower = <String>{};
    for (final e in entries) {
      final lower = e.test.toLowerCase();
      cellMap.putIfAbsent(lower, () => {})[e.dayKey] = e;
      if (seenLower.add(lower)) {
        recordedTests.add(e.test);
      }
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
                          : () => _openDaySheetDialog(initialDayKey: day),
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
                              : () => _editCellDialog(test, day, item),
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
                  onPressed: () => _openDaySheetDialog(initialDayKey: day),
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
                        : () => _editCellDialog(e.test, day, e),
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
                        : IconButton(
                            icon: const Icon(Icons.close, size: 16),
                            onPressed: () {
                              final next = p.lines('labs')..removeAt(e.index);
                              _saveLines(next);
                            },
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
        final hasUnread = appState.hasUnreadInKeys(p.id, p.meta, const ['labs']);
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
                    onPressed: () => _openDaySheetDialog(),
                    icon: const Icon(Icons.edit_calendar_outlined, size: 17),
                    label: const Text('Add Day Labs'),
                  ),
                if (!widget.readOnly)
                  OutlinedButton.icon(
                    onPressed: _addSingleLab,
                    icon: const Icon(Icons.add, size: 17),
                    label: const Text('Single Lab'),
                  ),
                OutlinedButton.icon(
                  onPressed: _manageLabNamesDialog,
                  icon: const Icon(Icons.science_outlined, size: 17),
                  label: Text('Lab Names (${appState.labNames.length})'),
                ),
              ]),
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
