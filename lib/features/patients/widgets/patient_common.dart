import 'package:material_ui/material_ui.dart';
import '../../../core/theme/medicus_theme.dart';

Color statusColor(String s) => switch (s) {
      'Critical' => const Color(0xFFD64545),
      'Watch' => const Color(0xFFE8A317),
      _ => const Color(0xFF1FA37A),
    };

String timeAgo(String ms) {
  final t = int.tryParse(ms);
  if (t == null) return '';
  final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(t));
  if (d.inMinutes < 1) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}

Widget responsiveWrap(List<Widget> children, {int maxCols = 3}) {
  return LayoutBuilder(builder: (context, b) {
    final w = b.maxWidth;
    var n = w >= 900 ? 3 : (w >= 560 ? 2 : 1);
    if (n > maxCols) n = maxCols;
    final cw = (w - 12 * (n - 1)) / n;
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [for (final x in children) SizedBox(width: cw, child: x)],
    );
  });
}

class StatusChip extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;

  const StatusChip(
    this.text,
    this.color, {
    super.key,
    this.icon,
  });

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 11, color: color),
              const SizedBox(width: 4),
            ],
            Text(
              text,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
}

/// TextField that stays synchronized with incoming Firestore updates when not
/// focused, preserves cursor position while typing, and flushes pending edits
/// when focus leaves the field.
class SyncedTextField extends StatefulWidget {
  final String value;
  final String label;
  final int lines;
  final String? hint;
  final ValueChanged<String> onChanged;
  final VoidCallback? onFocusLost;
  final String? lastEditedBy;
  final bool readOnly;

  const SyncedTextField({
    super.key,
    required this.value,
    required this.label,
    required this.onChanged,
    this.lines = 1,
    this.hint,
    this.onFocusLost,
    this.lastEditedBy,
    this.readOnly = false,
  });

  @override
  State<SyncedTextField> createState() => _SyncedTextFieldState();
}

class _SyncedTextFieldState extends State<SyncedTextField> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value);
    _focusNode = FocusNode()..addListener(_handleFocusChange);
  }

  void _handleFocusChange() {
    if (!_focusNode.hasFocus) {
      widget.onFocusLost?.call();
      if (_controller.text != widget.value) {
        _controller.text = widget.value;
      }
    }
  }

  @override
  void didUpdateWidget(covariant SyncedTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focusNode.hasFocus && widget.value != _controller.text) {
      _controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_handleFocusChange)
      ..dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: _controller,
        focusNode: _focusNode,
        readOnly: widget.readOnly,
        minLines: widget.lines,
        maxLines: widget.lines == 1 ? 1 : widget.lines + 2,
        decoration: InputDecoration(
          labelText: widget.label,
          hintText: widget.hint,
          fillColor: widget.readOnly
              ? (MC.isDark(context)
                  ? const Color(0xFF0F172A)
                  : const Color(0xFFF8FAFC))
              : null,
          helperText: widget.lastEditedBy != null &&
                  widget.lastEditedBy!.trim().isNotEmpty
              ? 'Last edited by ${widget.lastEditedBy}'
              : null,
          helperStyle: TextStyle(color: MC.mutedOf(context), fontSize: 10.5),
        ),
        onChanged: widget.readOnly ? null : widget.onChanged,
      ),
    );
  }
}

/// Formats a [DateTime] as `DD/MM/YYYY`.
String formatShortDate(DateTime d) =>
    '${d.day.toString().padLeft(2, "0")}/${d.month.toString().padLeft(2, "0")}/${d.year}';

/// Formats a [DateTime] as `YYYY-MM-DD`.
String formatIsoDate(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, "0")}-${d.day.toString().padLeft(2, "0")}';

/// Formats a [DateTime] as `YYYY-MM-DD HH:mm`.
String formatIsoDateTime(DateTime d) =>
    '${formatIsoDate(d)} ${d.hour.toString().padLeft(2, "0")}:${d.minute.toString().padLeft(2, "0")}';

/// TextField with an inline calendar/time picker button for fast date entry.
class DatePickerTextField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? hint;
  final bool includeTime;
  final bool isoDateOnly;
  final VoidCallback? onPicked;

  const DatePickerTextField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.includeTime = false,
    this.isoDateOnly = false,
    this.onPicked,
  });

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(2015),
      lastDate: DateTime(2035),
    );
    if (pickedDate == null || !context.mounted) return;
    if (includeTime) {
      final pickedTime = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(now),
      );
      if (pickedTime == null) return;
      final dt = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        pickedTime.hour,
        pickedTime.minute,
      );
      controller.text = formatIsoDateTime(dt);
    } else {
      controller.text =
          isoDateOnly ? formatIsoDate(pickedDate) : formatShortDate(pickedDate);
    }
    onPicked?.call();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        suffixIcon: IconButton(
          tooltip: includeTime ? 'Pick date & time' : 'Pick date',
          icon: Icon(
            includeTime ? Icons.event_available_outlined : Icons.calendar_today,
            size: 18,
          ),
          onPressed: () => _pick(context),
        ),
      ),
    );
  }
}
