import 'package:flutter/material.dart';

import 'core/theme/app_theme.dart';
import 'data/repositories/history_repository.dart';
import 'data/repositories/settings_repository.dart';
import 'features/shell/app_shell.dart';

class QrStudioApp extends StatelessWidget {
  const QrStudioApp({super.key, required this.settings, required this.history});

  final SettingsRepository settings;
  final HistoryRepository history;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final seed = AppTheme.seeds[settings.seedIndex % AppTheme.seeds.length];
        return MaterialApp(
          title: 'QR Studio',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(seed),
          darkTheme: AppTheme.dark(seed),
          themeMode: settings.themeMode,
          home: AppShell(history: history, settings: settings),
        );
      },
    );
  }
}
