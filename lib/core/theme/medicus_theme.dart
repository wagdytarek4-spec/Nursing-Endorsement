import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import '../app_env.dart';
import '../../models/department.dart';
import '../../state/app_state.dart';

class ThemePaletteSpec {
  final Color primary;
  final Color heading;
  final Color bg;
  final Color soft;
  final Color border;
  final Color sideTop;
  final Color sideBottom;
  final Color darkBg;
  final Color darkSurface;
  final Color darkInput;
  final Color darkBorder;
  final Color darkAccent;
  final Color darkSoft;

  const ThemePaletteSpec({
    required this.primary,
    required this.heading,
    required this.bg,
    required this.soft,
    required this.border,
    required this.sideTop,
    required this.sideBottom,
    required this.darkBg,
    required this.darkSurface,
    required this.darkInput,
    required this.darkBorder,
    required this.darkAccent,
    required this.darkSoft,
  });
}

ThemePaletteSpec paletteSpecFor(AppColorTheme theme) => switch (theme) {
      AppColorTheme.emerald => const ThemePaletteSpec(
          primary: Color(0xFF059669),
          heading: Color(0xFF065F46),
          bg: Color(0xFFECFDF5),
          soft: Color(0xFFD1FAE5),
          border: Color(0xFFA7F3D0),
          sideTop: Color(0xFF065F46),
          sideBottom: Color(0xFF10B981),
          darkBg: Color(0xFF091612),
          darkSurface: Color(0xFF10241E),
          darkInput: Color(0xFF163129),
          darkBorder: Color(0xFF214A3E),
          darkAccent: Color(0xFF34D399),
          darkSoft: Color(0xFF17382D),
        ),
      AppColorTheme.ocean => const ThemePaletteSpec(
          primary: Color(0xFF0284C7),
          heading: Color(0xFF0C4A6E),
          bg: Color(0xFFF0F9FF),
          soft: Color(0xFFE0F2FE),
          border: Color(0xFFBAE6FD),
          sideTop: Color(0xFF0C4A6E),
          sideBottom: Color(0xFF0EA5E9),
          darkBg: Color(0xFF0A1420),
          darkSurface: Color(0xFF112033),
          darkInput: Color(0xFF172B44),
          darkBorder: Color(0xFF233E60),
          darkAccent: Color(0xFF38BDF8),
          darkSoft: Color(0xFF16304C),
        ),
      AppColorTheme.violet => const ThemePaletteSpec(
          primary: Color(0xFF6D28D9),
          heading: Color(0xFF4C1D95),
          bg: Color(0xFFF1ECFC),
          soft: Color(0xFFEDE9FE),
          border: Color(0xFFE2D9F9),
          sideTop: Color(0xFF4C1D95),
          sideBottom: Color(0xFF7C3AED),
          darkBg: Color(0xFF110F1D),
          darkSurface: Color(0xFF1B172C),
          darkInput: Color(0xFF231E38),
          darkBorder: Color(0xFF342C52),
          darkAccent: Color(0xFFA78BFA),
          darkSoft: Color(0xFF2C234A),
        ),
      AppColorTheme.rose => const ThemePaletteSpec(
          primary: Color(0xFFE11D48),
          heading: Color(0xFF881337),
          bg: Color(0xFFFFF1F2),
          soft: Color(0xFFFFE4E6),
          border: Color(0xFFFECDD3),
          sideTop: Color(0xFF881337),
          sideBottom: Color(0xFFE11D48),
          darkBg: Color(0xFF1A0D12),
          darkSurface: Color(0xFF29141C),
          darkInput: Color(0xFF361A25),
          darkBorder: Color(0xFF4D2434),
          darkAccent: Color(0xFFFB7185),
          darkSoft: Color(0xFF3E1927),
        ),
      AppColorTheme.teal => const ThemePaletteSpec(
          primary: Color(0xFF0D9488),
          heading: Color(0xFF115E59),
          bg: Color(0xFFF0FDFA),
          soft: Color(0xFFCCFBF1),
          border: Color(0xFF99F6E4),
          sideTop: Color(0xFF115E59),
          sideBottom: Color(0xFF14B8A6),
          darkBg: Color(0xFF081616),
          darkSurface: Color(0xFF0F2625),
          darkInput: Color(0xFF153433),
          darkBorder: Color(0xFF1F4C4A),
          darkAccent: Color(0xFF2DD4BF),
          darkSoft: Color(0xFF133A38),
        ),
      AppColorTheme.amber => const ThemePaletteSpec(
          primary: Color(0xFFD97706),
          heading: Color(0xFF78350F),
          bg: Color(0xFFFFFBEB),
          soft: Color(0xFFFEF3C7),
          border: Color(0xFFFDE68A),
          sideTop: Color(0xFF78350F),
          sideBottom: Color(0xFFF59E0B),
          darkBg: Color(0xFF171209),
          darkSurface: Color(0xFF251D0F),
          darkInput: Color(0xFF322714),
          darkBorder: Color(0xFF4A3A1E),
          darkAccent: Color(0xFFFBBF24),
          darkSoft: Color(0xFF3B2D14),
        ),
    };

class MC {
  static const navy = Color(0xFF4C1D95);
  static const blue = Color(0xFF6D28D9);
  static const violet = Color(0xFF7C3AED);
  static const lavenderSoft = Color(0xFFEDE9FE);
  static const sideTop = Color(0xFF4C1D95);
  static const sideBottom = Color(0xFF7C3AED);
  static const bg = Color(0xFFF1ECFC);
  static const border = Color(0xFFE2D9F9);
  static const text = Color(0xFF1E1B2E);
  static const muted = Color(0xFF7E7896);

  // Night-shift Dark Mode palette (deep plum-slate)
  static const darkBg = Color(0xFF110F1D);
  static const darkSurface = Color(0xFF1B172C);
  static const darkInput = Color(0xFF231E38);
  static const darkBorder = Color(0xFF342C52);
  static const darkText = Color(0xFFECE9FA);
  static const darkMuted = Color(0xFFA29BBF);
  static const darkAccent = Color(0xFFA78BFA);

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static ThemePaletteSpec activePalette() =>
      paletteSpecFor(appState.colorTheme);

  static Color surfaceOf(BuildContext context) =>
      isDark(context) ? activePalette().darkSurface : Colors.white;

  static Color headingOf(BuildContext context) =>
      isDark(context) ? darkText : activePalette().heading;

  static Color textOf(BuildContext context) =>
      isDark(context) ? darkText : text;

  static Color mutedOf(BuildContext context) =>
      isDark(context) ? darkMuted : muted;

  static Color borderOf(BuildContext context) =>
      isDark(context) ? activePalette().darkBorder : activePalette().border;

  static Color accentOf(BuildContext context) =>
      isDark(context) ? activePalette().darkAccent : activePalette().primary;

  static Color softAccentOf(BuildContext context) =>
      isDark(context) ? activePalette().darkSoft : activePalette().soft;
}

ThemeData medicusTheme({AppColorTheme palette = AppColorTheme.violet}) {
  final spec = paletteSpecFor(palette);
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    colorScheme: ColorScheme.fromSeed(
      seedColor: spec.primary,
      primary: spec.primary,
      brightness: Brightness.light,
    ),
    scaffoldBackgroundColor: spec.bg,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: MC.text,
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: spec.border),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: spec.primary,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: spec.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: spec.border),
      ),
    ),
    textTheme: ThemeData.light().textTheme.apply(
          bodyColor: MC.text,
          displayColor: MC.text,
          fontFamilyFallback: const ['Cairo', 'Tajawal', 'Segoe UI', 'Arial'],
        ),
  );
}

ThemeData medicusDarkTheme({AppColorTheme palette = AppColorTheme.violet}) {
  final spec = paletteSpecFor(palette);
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: ColorScheme.fromSeed(
      seedColor: spec.darkAccent,
      primary: spec.darkAccent,
      brightness: Brightness.dark,
      surface: spec.darkSurface,
    ),
    scaffoldBackgroundColor: spec.darkBg,
    appBarTheme: AppBarTheme(
      backgroundColor: spec.darkSurface,
      foregroundColor: MC.darkText,
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: CardThemeData(
      color: spec.darkSurface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: spec.darkBorder),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: spec.darkInput,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: spec.darkBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: spec.darkBorder),
      ),
    ),
    textTheme: ThemeData.dark().textTheme.apply(
          bodyColor: MC.darkText,
          displayColor: MC.darkText,
          fontFamilyFallback: const ['Cairo', 'Tajawal', 'Segoe UI', 'Arial'],
        ),
  );
}

class NavItem {
  final IconData icon;
  final String label;
  final Widget page;
  const NavItem(this.icon, this.label, this.page);
}

class MedicusShell extends StatefulWidget {
  final String appName;
  final List<NavItem> items;
  final void Function(String patientId)? onOpenFollowUpPatient;
  final int todoPendingCount;
  final VoidCallback? onOpenTodoBoard;
  const MedicusShell({
    super.key,
    required this.appName,
    required this.items,
    this.onOpenFollowUpPatient,
    this.todoPendingCount = 0,
    this.onOpenTodoBoard,
  });

  @override
  State<MedicusShell> createState() => _MedicusShellState();
}

class _MedicusShellState extends State<MedicusShell> {
  int i = 0;

  @override
  void initState() {
    super.initState();
    final u = FirebaseAuth.instance.currentUser;
    if (u != null) {
      appState.startForUser(u);
    }
  }

  Future<void> _showAddDepartmentDialog() async {
    final ctrl = TextEditingController();
    String? err;
    await showDialog<void>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, setD) => AlertDialog(
          title: const Text('Add Department'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: ctrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Department name',
                hintText: 'e.g. PICU, ICU, Ward',
              ),
              onSubmitted: (_) async {
                final res = await appState.addDepartment(ctrl.text);
                if (res == null) {
                  if (d.mounted) Navigator.pop(d);
                  if (mounted) setState(() => i = 0);
                } else {
                  setD(() => err = res);
                }
              },
            ),
            if (err != null) ...[
              const SizedBox(height: 8),
              Text(err!,
                  style: const TextStyle(color: Colors.red, fontSize: 12)),
            ],
          ]),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final res = await appState.addDepartment(ctrl.text);
                if (res == null) {
                  if (d.mounted) Navigator.pop(d);
                  if (mounted) setState(() => i = 0);
                } else {
                  setD(() => err = res);
                }
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
  }

  Future<void> _confirmDeleteDepartment(Department dept) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Delete "${dept.name}"?'),
        content: const Text(
          'This removes the department from the sidebar. Make sure no active patients remain in it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) {
      final err = await appState.deleteDepartment(dept.id);
      if (err != null && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(err)));
      }
    }
  }

  void _showOnlineUsersDialog() {
    showDialog<void>(
      context: context,
      builder: (d) => ListenableBuilder(
        listenable: appState,
        builder: (d, _) {
          final users = appState.onlineUsers;
          return AlertDialog(
            title: Row(children: [
              const Icon(Icons.circle, color: Color(0xFF1FA37A), size: 12),
              const SizedBox(width: 8),
              Text('Connected now (${users.length})'),
            ]),
            content: SizedBox(
              width: 380,
              child: users.isEmpty
                  ? const Text(
                      'No active staff detected right now.',
                      style: TextStyle(color: MC.muted),
                    )
                  : SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final u in users)
                            ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: CircleAvatar(
                                radius: 16,
                                backgroundColor:
                                    MC.blue.withValues(alpha: 0.12),
                                child: Text(
                                  u.name.isNotEmpty
                                      ? u.name[0].toUpperCase()
                                      : 'U',
                                  style: const TextStyle(
                                    color: MC.blue,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              title: Text(
                                u.uid == appState.currentUid
                                    ? '${u.name} (You)'
                                    : u.name,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text(
                                '${u.roleLabel.isNotEmpty ? '${u.roleLabel} · ' : ''}${u.deptName} · ${u.pageLabel}',
                                style: const TextStyle(fontSize: 12),
                              ),
                              trailing: const Icon(Icons.circle,
                                  color: Color(0xFF1FA37A), size: 9),
                            ),
                        ],
                      ),
                    ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(d),
                child: const Text('Close'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final wide = MediaQuery.of(context).size.width >= 800;
        final safeIndex = i < widget.items.length ? i : 0;
        final item = widget.items[safeIndex];
        final title = safeIndex == 0
            ? '${item.label} · ${appState.selectedDeptName}'
            : item.label;
        final onlineCount = appState.onlineUsers.length;

        final side = _Sidebar(
          name: widget.appName,
          items: widget.items,
          selected: safeIndex,
          onTap: (v) {
            setState(() => i = v);
            appState.setCurrentPage(v == 0
                ? 'Patients (${appState.selectedDeptName})'
                : widget.items[v].label);
            if (!wide) Navigator.pop(context);
          },
          onSelectDepartment: (deptId) {
            appState.selectDepartment(deptId);
            setState(() => i = 0);
            if (!wide) Navigator.pop(context);
          },
          onAddDepartment:
              appState.canManageDepartments ? _showAddDepartmentDialog : null,
          onDeleteDepartment:
              appState.canManageDepartments ? _confirmDeleteDepartment : null,
        );

        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => appState.recordUserActivity(),
          child: Scaffold(
          drawer: wide ? null : Drawer(child: side),
          appBar: wide
              ? null
              : AppBar(
                  title: Text(title, style: const TextStyle(fontSize: 17)),
                  actions: [
                    _ThemeToggleButton(
                      isDark: MC.isDark(context),
                      onTap: () => appState.toggleDarkMode(),
                    ),
                    _OnlinePill(
                      count: onlineCount,
                      onTap: _showOnlineUsersDialog,
                    ),
                    const SizedBox(width: 8),
                  ],
                ),
          bottomNavigationBar: wide
              ? null
              : NavigationBar(
                  height: 64,
                  backgroundColor: MC.surfaceOf(context),
                  indicatorColor: MC.softAccentOf(context),
                  selectedIndex: safeIndex >= 1 && widget.onOpenTodoBoard != null
                      ? safeIndex + 1
                      : safeIndex,
                  onDestinationSelected: (dest) {
                    if (widget.onOpenTodoBoard != null && dest == 1) {
                      widget.onOpenTodoBoard!.call();
                      return;
                    }
                    final next = (widget.onOpenTodoBoard != null && dest > 1)
                        ? dest - 1
                        : dest;
                    if (next < widget.items.length) {
                      setState(() => i = next);
                      appState.setCurrentPage(next == 0
                          ? 'Patients (${appState.selectedDeptName})'
                          : widget.items[next].label);
                    }
                  },
                  destinations: [
                    NavigationDestination(
                      icon: Icon(widget.items[0].icon),
                      label: widget.items[0].label,
                    ),
                    if (widget.onOpenTodoBoard != null)
                      NavigationDestination(
                        icon: Badge(
                          isLabelVisible: widget.todoPendingCount > 0,
                          label: Text('${widget.todoPendingCount}'),
                          child: const Icon(Icons.checklist_rounded),
                        ),
                        label: 'To Do',
                      ),
                    for (var idx = 1; idx < widget.items.length; idx++)
                      NavigationDestination(
                        icon: Icon(widget.items[idx].icon),
                        label: widget.items[idx].label,
                      ),
                  ],
                ),
          body: Stack(
            children: [
              Column(
                children: [
                  if (!AppEnv.isProd)
                    Container(
                      width: double.infinity,
                      color: const Color(0xFFB45309),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 4),
                      child: Text(
                        'Environment: ${AppEnv.bannerLabel} — changes do not affect live production',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  if (!appState.isOnline)
                    Container(
                      width: double.infinity,
                      color: const Color(0xFF334155),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 5),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.cloud_off, color: Colors.amber, size: 15),
                          SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Offline mode — showing cached patient data; edits sync automatically when reconnected.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  Expanded(
                    child: Row(
                      children: [
                        if (wide) SizedBox(width: 235, child: side),
                        Expanded(
                          child: Column(
                            children: [
                              if (wide)
                                _TopBar(
                                  title: title,
                                  onlineCount: onlineCount,
                                  onOnlineTap: _showOnlineUsersDialog,
                                ),
                              Expanded(child: item.page),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (appState.liveBannerAlert != null)
                Positioned(
                  top: 10,
                  left: 12,
                  right: 12,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: _WhatsAppHeadsUpBanner(
                        alert: appState.liveBannerAlert!,
                        onTap: () {
                          final pid = appState.liveBannerAlert!.patientId;
                          appState.dismissLiveBanner();
                          if (pid.isNotEmpty) {
                            widget.onOpenFollowUpPatient?.call(pid);
                          }
                        },
                        onDismiss: appState.dismissLiveBanner,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        );
      },
    );
  }
}

class _WhatsAppHeadsUpBanner extends StatelessWidget {
  final FollowUpAlert alert;
  final VoidCallback onTap;
  final VoidCallback onDismiss;

  const _WhatsAppHeadsUpBanner({
    required this.alert,
    required this.onTap,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = MC.isDark(context);
    final bg = isDark ? const Color(0xFF1F2C34) : Colors.white;
    final titleColor = isDark ? Colors.white : const Color(0xFF111B21);
    final bodyColor = isDark ? const Color(0xFFAEBAC1) : const Color(0xFF54656F);
    return Dismissible(
      key: ValueKey('banner_${alert.id}'),
      direction: DismissDirection.up,
      onDismissed: (_) => onDismiss(),
      child: Material(
        color: bg,
        elevation: 10,
        shadowColor: Colors.black.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: const Color(0xFF25D366).withValues(alpha: 0.45),
                width: 1.2,
              ),
            ),
            child: Row(children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: Color(0xFF25D366),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.notifications_active_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(children: [
                      Expanded(
                        child: Text(
                          alert.patientName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: titleColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Text(
                        'now',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF25D366),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 2),
                    Text(
                      alert.note,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.2,
                        color: bodyColor,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Dismiss',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.close, size: 17, color: bodyColor),
                onPressed: onDismiss,
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _ThemeToggleButton extends StatelessWidget {
  final bool isDark;
  final VoidCallback onTap;
  const _ThemeToggleButton({required this.isDark, required this.onTap});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: isDark ? 'Switch to Light Mode' : 'Switch to Night Shift Dark Mode',
        onPressed: onTap,
        icon: Icon(
          isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
          color: isDark ? Colors.amber : MC.mutedOf(context),
          size: 20,
        ),
      );
}

class _OnlinePill extends StatelessWidget {
  final int count;
  final VoidCallback onTap;
  const _OnlinePill({required this.count, required this.onTap});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFF1FA37A).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: const Color(0xFF1FA37A).withValues(alpha: 0.35),
              ),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.circle, size: 8, color: Color(0xFF1FA37A)),
              const SizedBox(width: 6),
              Text(
                '$count online',
                style: const TextStyle(
                  color: Color(0xFF157A5B),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ]),
          ),
        ),
      );
}

class _Sidebar extends StatelessWidget {
  final String name;
  final List<NavItem> items;
  final int selected;
  final ValueChanged<int> onTap;
  final ValueChanged<String> onSelectDepartment;
  final VoidCallback? onAddDepartment;
  final ValueChanged<Department>? onDeleteDepartment;

  const _Sidebar({
    required this.name,
    required this.items,
    required this.selected,
    required this.onTap,
    required this.onSelectDepartment,
    this.onAddDepartment,
    this.onDeleteDepartment,
  });

  @override
  Widget build(BuildContext context) {
    final depts = appState.accessibleDepartments;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [MC.activePalette().sideTop, MC.activePalette().sideBottom],
        ),
      ),
      child: SafeArea(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(children: [
                const Icon(Icons.local_hospital, color: Colors.white),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                ),
              ]),
            ),
            for (var k = 0; k < items.length; k++)
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                child: Material(
                  color: k == selected
                      ? Colors.white.withValues(alpha: 0.18)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                  child: ListTile(
                    dense: true,
                    onTap: () => onTap(k),
                    leading: Icon(items[k].icon, color: Colors.white, size: 20),
                    title: Text(items[k].label,
                        style: const TextStyle(color: Colors.white)),
                  ),
                ),
              ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Divider(color: Colors.white24, height: 1),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(children: [
                const Expanded(
                  child: Text(
                    'DEPARTMENTS',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1,
                    ),
                  ),
                ),
                if (onAddDepartment != null)
                  InkWell(
                    onTap: onAddDepartment,
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.add, color: Colors.white, size: 14),
                          SizedBox(width: 2),
                          Text(
                            'Add',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 4),
            for (final dept in depts)
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                child: Material(
                  color: (selected == 0 && appState.selectedDeptId == dept.id)
                      ? Colors.white.withValues(alpha: 0.22)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                  child: ListTile(
                    dense: true,
                    onTap: () => onSelectDepartment(dept.id),
                    leading: const Icon(Icons.apartment_outlined,
                        color: Colors.white, size: 19),
                    title: Text(
                      dept.name,
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: appState.selectedDeptId == dept.id
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (appState.selectedDeptId == dept.id)
                          const Icon(Icons.check,
                              color: Colors.white, size: 16),
                        if (onDeleteDepartment != null &&
                            dept.id != AppState.defaultDeptId)
                          IconButton(
                            tooltip: 'Delete ${dept.name}',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 28,
                              minHeight: 28,
                            ),
                            icon: const Icon(Icons.delete_outline,
                                color: Colors.white70, size: 16),
                            onPressed: () => onDeleteDepartment!(dept),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  final String title;
  final int onlineCount;
  final VoidCallback onOnlineTap;

  const _TopBar({
    required this.title,
    required this.onlineCount,
    required this.onOnlineTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: MC.surfaceOf(context),
        border: Border(bottom: BorderSide(color: MC.borderOf(context))),
      ),
      child: Row(children: [
        Text(
          title,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        const Spacer(),
        _ThemeToggleButton(
          isDark: MC.isDark(context),
          onTap: () => appState.toggleDarkMode(),
        ),
        const SizedBox(width: 4),
        _OnlinePill(count: onlineCount, onTap: onOnlineTap),
        const SizedBox(width: 10),
        Tooltip(
          message:
              '${appState.currentUserName} (${appState.currentRole.label})',
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: MC.blue,
              child: Text(
                appState.currentInitial,
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
            ),
            const SizedBox(width: 6),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  appState.currentUserName,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    height: 1.1,
                  ),
                ),
                Text(
                  appState.currentRole.label,
                  style: const TextStyle(
                    fontSize: 10,
                    color: MC.muted,
                    fontWeight: FontWeight.w500,
                    height: 1.1,
                  ),
                ),
              ],
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Card with a navy title, like "General information" in the design.
class SectionCard extends StatelessWidget {
  final String title;
  final Widget child;
  final Widget? trailing;

  const SectionCard({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: MC.headingOf(context),
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ),
              ?trailing,
              if (trailing == null)
                Icon(Icons.info_outline, size: 16, color: MC.mutedOf(context)),
            ]),
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    );
  }
}
