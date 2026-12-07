import 'package:flutter/material.dart';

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
  const MedicusShell({super.key, required this.appName, required this.items});

  @override
  State<MedicusShell> createState() => _MedicusShellState();
}

class _MedicusShellState extends State<MedicusShell> {
  int i = 0;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 800;
    final item = widget.items[i];
    final side = _Sidebar(
      name: widget.appName,
      items: widget.items,
      selected: i,
      onTap: (v) {
        setState(() => i = v);
        if (!wide) Navigator.pop(context);
      },
    );
    return Scaffold(
      drawer: wide ? null : Drawer(child: side),
      appBar: wide ? null : AppBar(title: Text(item.label)),
      body: Row(
        children: [
          if (wide) SizedBox(width: 220, child: side),
          Expanded(
            child: Column(
              children: [
                if (wide) _TopBar(title: item.label),
                Expanded(child: item.page),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  final String name;
  final List<NavItem> items;
  final int selected;
  final ValueChanged<int> onTap;
  const _Sidebar({
    required this.name,
    required this.items,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [MC.sideTop, MC.sideBottom],
        ),
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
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
          ],
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  final String title;
  const _TopBar({required this.title});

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
        const SizedBox(
          width: 220,
          child: TextField(
            decoration: InputDecoration(
              hintText: 'Search',
              prefixIcon: Icon(Icons.search, size: 18),
            ),
          ),
        ),
        const SizedBox(width: 12),
        const Icon(Icons.notifications_none, color: MC.muted),
        const SizedBox(width: 12),
        const CircleAvatar(
          radius: 14,
          backgroundColor: MC.blue,
          child: Text('U', style: TextStyle(color: Colors.white, fontSize: 12)),
        ),
      ]),
    );
  }
}

/// Card with a navy title, like "General information" in the design.
class SectionCard extends StatelessWidget {
  final String title;
  final Widget child;
  const SectionCard({super.key, required this.title, required this.child});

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
