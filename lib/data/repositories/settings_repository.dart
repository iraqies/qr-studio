import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App-wide preferences: theme mode and seed color.
class SettingsRepository extends ChangeNotifier {
  SettingsRepository._(this._prefs);

  static const _themeKey = 'qrstudio.settings.themeMode.v1';
  static const _seedKey = 'qrstudio.settings.seedIndex.v1';

  final SharedPreferences _prefs;

  static Future<SettingsRepository> load() async =>
      SettingsRepository._(await SharedPreferences.getInstance());

  ThemeMode get themeMode {
    switch (_prefs.getString(_themeKey)) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  int get seedIndex => _prefs.getInt(_seedKey) ?? 0;

  Future<void> setThemeMode(ThemeMode mode) async {
    await _prefs.setString(_themeKey, mode.name);
    notifyListeners();
  }

  Future<void> setSeedIndex(int index) async {
    await _prefs.setInt(_seedKey, index);
    notifyListeners();
  }
}
