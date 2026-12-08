import 'package:flutter/material.dart';

import '../../data/repositories/history_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../create/create_screen.dart';
import '../fix/fix_screen.dart';
import '../history/history_screen.dart';
import '../home/home_screen.dart';
import '../scan/scan_screen.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.history, required this.settings});

  final HistoryRepository history;
  final SettingsRepository settings;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;
  final Set<int> _visited = {0};

  void _go(int index) => setState(() {
        _index = index;
        _visited.add(index);
      });

  @override
  Widget build(BuildContext context) {
    final screens = [
      HomeScreen(history: widget.history, settings: widget.settings, onNavigate: _go),
      CreateScreen(history: widget.history),
      ScanScreen(history: widget.history),
      FixScreen(history: widget.history),
      HistoryScreen(history: widget.history),
    ];
    return Scaffold(
      body: IndexedStack(
        index: _index,
        // Lazily build tabs on first visit: the camera screens should not
        // start up before they are actually opened.
        children: [
          for (var i = 0; i < screens.length; i++)
            _visited.contains(i) ? screens[i] : const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _go,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.qr_code_2_outlined), selectedIcon: Icon(Icons.qr_code_2_rounded), label: 'Create'),
          NavigationDestination(icon: Icon(Icons.qr_code_scanner_outlined), selectedIcon: Icon(Icons.qr_code_scanner_rounded), label: 'Scan'),
          NavigationDestination(icon: Icon(Icons.healing_outlined), selectedIcon: Icon(Icons.healing_rounded), label: 'Fix'),
          NavigationDestination(icon: Icon(Icons.history_outlined), selectedIcon: Icon(Icons.history_rounded), label: 'History'),
        ],
      ),
    );
  }
}
