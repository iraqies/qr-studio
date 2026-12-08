import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/qr_entry.dart';

/// Single source of truth for every QR code the user made, scanned or fixed.
class HistoryRepository extends ChangeNotifier {
  HistoryRepository._(this._prefs, this._entries);

  static const _key = 'qrstudio.history.v1';
  static const _maxEntries = 500;

  final SharedPreferences _prefs;
  final List<QrEntry> _entries;

  static Future<HistoryRepository> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    final entries = <QrEntry>[];
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map<String, dynamic>) entries.add(QrEntry.fromJson(item));
          }
        }
      } on FormatException {
        // Corrupted history: start clean instead of crashing.
      }
    }
    entries.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return HistoryRepository._(prefs, entries);
  }

  List<QrEntry> get entries => List.unmodifiable(_entries);

  List<QrEntry> get favorites => _entries.where((e) => e.favorite).toList();

  List<QrEntry> search(String query, {EntryKind? kind}) {
    final q = query.trim().toLowerCase();
    return _entries.where((e) {
      if (kind != null && e.kind != kind) return false;
      if (q.isEmpty) return true;
      return e.label.toLowerCase().contains(q) || e.content.toLowerCase().contains(q);
    }).toList();
  }

  Future<void> add(QrEntry entry) async {
    _entries.insert(0, entry);
    if (_entries.length > _maxEntries) {
      _entries.removeRange(_maxEntries, _entries.length);
    }
    notifyListeners();
    await _persist();
  }

  Future<void> toggleFavorite(String id) async {
    final index = _entries.indexWhere((e) => e.id == id);
    if (index == -1) return;
    final entry = _entries[index];
    _entries[index] = entry.copyWith(favorite: !entry.favorite);
    notifyListeners();
    await _persist();
  }

  Future<void> remove(String id) async {
    _entries.removeWhere((e) => e.id == id);
    notifyListeners();
    await _persist();
  }

  Future<void> clear() async {
    _entries.clear();
    notifyListeners();
    await _persist();
  }

  Future<void> _persist() =>
      _prefs.setString(_key, jsonEncode([for (final e in _entries) e.toJson()]));
}
