import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'app_state.dart';

class MC {
  static const navy = Color(0xFF123A6B);
  static const blue = Color(0xFF1E6FD9);
  static const sideTop = Color(0xFF14518F);
  static const sideBottom = Color(0xFF2B9AE8);
  static const bg = Color(0xFFF3F5F9);
  static const border = Color(0xFFDDE3EC);
  static const text = Color(0xFF1B2B45);
  static const muted = Color(0xFF8A96A8);
}

ThemeData medicusTheme() => ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: MC.blue),
      scaffoldBackgroundColor: MC.bg,
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: MC.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: MC.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: MC.border),
        ),
      ),
      textTheme: ThemeData.light().textTheme.apply(
            bodyColor: MC.text,
            displayColor: MC.text,
          ),
    );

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
  const MedicusShell({
    super.key,
    required this.appName,
    required this.items,
    this.onOpenFollowUpPatient,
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
              Text(err!, style: const TextStyle(color: Colors.red, fontSize: 12)),
            ],
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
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
                  ? const Text('No active staff detected right now.',
                      style: TextStyle(color: MC.muted))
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
                                backgroundColor: MC.blue.withValues(alpha: 0.12),
                                child: Text(
                                  u.name.isNotEmpty
                                      ? u.name[0].toUpperCase()
                                      : 'U',
                                  style: const TextStyle(
                                      color: MC.blue,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13),
                                ),
                              ),
                              title: Text(
                                u.uid == appState.currentUid
                                    ? '${u.name} (You)'
                                    : u.name,
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text(
                                '${u.deptName} · ${u.pageLabel}',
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
                  onPressed: () => Navigator.pop(d), child: const Text('Close')),
            ],
          );
        },
      ),
    );
  }

  void _showNotificationsDialog() {
    showDialog<void>(
      context: context,
      builder: (d) => ListenableBuilder(
        listenable: appState,
        builder: (d, _) {
          final alerts = appState.activeAlerts;
          final perm = appState.notificationPermission;
          return AlertDialog(
            title: const Row(children: [
              Icon(Icons.notifications_active_outlined, color: MC.blue),
              SizedBox(width: 8),
              Text('Follow Up Reminders'),
            ]),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (perm != 'granted' && perm != 'unsupported') ...[
                      Container(
                        padding: const EdgeInsets.all(10),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: MC.blue.withValues(alpha: 0.3)),
                        ),
                        child: Row(children: [
                          const Expanded(
                            child: Text(
                              'Allow browser notifications to receive Follow Up alerts on your phone.',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: () => appState.requestNotificationPermission(),
                            child: const Text('Enable'),
                          ),
                        ]),
                      ),
                    ],
                    if (alerts.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Text(
                          'No due or upcoming Follow Up reminders right now.',
                          style: TextStyle(color: MC.muted),
                        ),
                      ),
                    for (final a in alerts)
                      Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: Icon(
                            Icons.assignment_turned_in_outlined,
                            color: a.isOverdue ? Colors.red : const Color(0xFF00897B),
                          ),
                          title: Text('${a.patientName} · ${a.remainingText}',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                                color: a.isOverdue ? Colors.red : MC.navy,
                              )),
                          subtitle: Text(
                            '${a.note}${a.createdBy.isNotEmpty ? '\nby ${a.createdBy}' : ''}',
                            style: const TextStyle(fontSize: 12),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (widget.onOpenFollowUpPatient != null)
                                TextButton(
                                  onPressed: () {
                                    Navigator.pop(d);
                                    widget.onOpenFollowUpPatient!(a.patientId);
                                  },
                                  child: const Text('Open'),
                                ),
                              IconButton(
                                tooltip: 'Dismiss',
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: () => appState.dismissAlert(a.id),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(d), child: const Text('Close')),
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
        final item = widget.items[i];
        final title = i == 0 ? '${item.label} · ${appState.selectedDeptName}' : item.label;
        final onlineCount = appState.onlineUsers.length;
        final alertCount = appState.activeAlerts.length;

        final side = _Sidebar(
          name: widget.appName,
          items: widget.items,
          selected: i,
          onTap: (v) {
            setState(() => i = v);
            appState.setCurrentPage(
                v == 0 ? 'Patients (${appState.selectedDeptName})' : widget.items[v].label);
            if (!wide) Navigator.pop(context);
          },
          onSelectDepartment: (deptId) {
            appState.selectDepartment(deptId);
            setState(() => i = 0);
            if (!wide) Navigator.pop(context);
          },
          onAddDepartment: appState.isAdmin ? _showAddDepartmentDialog : null,
        );

        return Scaffold(
          drawer: wide ? null : Drawer(child: side),
          appBar: wide
              ? null
              : AppBar(
                  title: Text(title, style: const TextStyle(fontSize: 17)),
                  actions: [
                    _OnlinePill(count: onlineCount, onTap: _showOnlineUsersDialog),
                    _NotificationBell(
                        count: alertCount, onTap: _showNotificationsDialog),
                  ],
                ),
          body: Row(
            children: [
              if (wide) SizedBox(width: 235, child: side),
              Expanded(
                child: Column(
                  children: [
                    if (wide)
                      _TopBar(
                        title: title,
                        onlineCount: onlineCount,
                        alertCount: alertCount,
                        onOnlineTap: _showOnlineUsersDialog,
                        onNotificationsTap: _showNotificationsDialog,
                      ),
                    Expanded(child: item.page),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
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
                  color: const Color(0xFF1FA37A).withValues(alpha: 0.35)),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.circle, size: 8, color: Color(0xFF1FA37A)),
              const SizedBox(width: 6),
              Text('$count online',
                  style: const TextStyle(
                      color: Color(0xFF157A5B),
                      fontSize: 12,
                      fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      );
}

class _NotificationBell extends StatelessWidget {
  final int count;
  final VoidCallback onTap;
  const _NotificationBell({required this.count, required this.onTap});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Follow Up reminders',
        onPressed: onTap,
        icon: Badge(
          isLabelVisible: count > 0,
          label: Text('$count'),
          child: Icon(
            count > 0 ? Icons.notifications_active : Icons.notifications_none,
            color: count > 0 ? const Color(0xFFD64545) : MC.muted,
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

  const _Sidebar({
    required this.name,
    required this.items,
    required this.selected,
    required this.onTap,
    required this.onSelectDepartment,
    this.onAddDepartment,
  });

  @override
  Widget build(BuildContext context) {
    final depts = appState.departments;
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [MC.sideTop, MC.sideBottom],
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
                  child: Text(name,
                      style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 16)),
                ),
              ]),
            ),
            for (var k = 0; k < items.length; k++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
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
                  child: Text('DEPARTMENTS',
                      style: TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1)),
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
                          Text('Add',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 4),
            for (final dept in depts)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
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
                    title: Text(dept.name,
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: appState.selectedDeptId == dept.id
                              ? FontWeight.w700
                              : FontWeight.w400,
                        )),
                    trailing: appState.selectedDeptId == dept.id
                        ? const Icon(Icons.check, color: Colors.white, size: 16)
                        : null,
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
  final int alertCount;
  final VoidCallback onOnlineTap;
  final VoidCallback onNotificationsTap;

  const _TopBar({
    required this.title,
    required this.onlineCount,
    required this.alertCount,
    required this.onOnlineTap,
    required this.onNotificationsTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: MC.border)),
      ),
      child: Row(children: [
        Text(title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        const Spacer(),
        _OnlinePill(count: onlineCount, onTap: onOnlineTap),
        const SizedBox(width: 8),
        _NotificationBell(count: alertCount, onTap: onNotificationsTap),
        const SizedBox(width: 8),
        Tooltip(
          message: appState.currentUserName,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: MC.blue,
              child: Text(appState.currentInitial,
                  style: const TextStyle(color: Colors.white, fontSize: 12)),
            ),
            const SizedBox(width: 6),
            Text(appState.currentUserName,
                style: const TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w600)),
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
                child: Text(title,
                    style: const TextStyle(
                        color: MC.navy,
                        fontWeight: FontWeight.w700,
                        fontSize: 14)),
              ),
              if (trailing != null) trailing!,
              if (trailing == null)
                const Icon(Icons.info_outline, size: 16, color: MC.muted),
            ]),
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    );
  }
}
