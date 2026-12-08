import 'dart:async';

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

class _AppShellState extends State<AppShell> with SingleTickerProviderStateMixin {
  // Tabs that own the camera. Only one of them may be mounted at a time,
  // otherwise the two camera plugins fight over the device and the preview
  // freezes.
  static const int _scanTab = 2;
  static const int _fixTab = 3;

  int _index = 0;
  int _selected = 0;
  final Set<int> _visited = {0};
  bool _switching = false;

  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 170),
    value: 1,
  );
  late final Animation<double> _opacity = CurvedAnimation(
    parent: _fade,
    curve: Curves.easeOut,
    reverseCurve: Curves.easeIn,
  );

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  bool get _reducedMotion => MediaQuery.disableAnimationsOf(context);

  Future<void> _go(int next) async {
    if (next != _selected) setState(() => _selected = next);
    if (_switching) return; // the running loop picks up the latest selection
    _switching = true;
    final reduceMotion = _reducedMotion;
    final fadeDuration = reduceMotion
        ? const Duration(milliseconds: 60)
        : const Duration(milliseconds: 170);
    _fade.duration = fadeDuration;
    try {
      while (mounted && _index != _selected) {
        final next = _selected;
        final fromCamera = _index == _scanTab || _index == _fixTab;
        final toCamera = next == _scanTab || next == _fixTab;

        await _fade.reverse(); // fade the current tab out
        if (!mounted) return;

        if (fromCamera) {
          // Unmount the camera tab first so its controller is disposed...
          setState(() => _visited.remove(_index));
          // ...and give the platform time to actually release the camera
          // before the next screen opens it.
          await Future<void>.delayed(const Duration(milliseconds: 250));
          if (!mounted) return;
        }

        setState(() {
          _index = next;
          _visited.add(next);
        });

        // Entering a camera tab: it needs a frame to start up, fade in anyway.
        if (!fromCamera && toCamera) {
          await Future<void>.delayed(const Duration(milliseconds: 80));
          if (!mounted) return;
        }

        await _fade.forward();
      }
    } finally {
      _switching = false;
    }
  }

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
      body: FadeTransition(
        opacity: _opacity,
        child: IndexedStack(
          index: _index,
          // Lazily build tabs on first visit: the camera screens should not
          // start up before they are actually opened.
          children: [
            for (var i = 0; i < screens.length; i++)
              _visited.contains(i) ? screens[i] : const SizedBox.shrink(),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selected,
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
