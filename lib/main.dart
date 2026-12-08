import 'package:flutter/material.dart';

import 'app.dart';
import 'data/repositories/history_repository.dart';
import 'data/repositories/settings_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = await SettingsRepository.load();
  final history = await HistoryRepository.load();
  runApp(WeQrApp(settings: settings, history: history));
}
