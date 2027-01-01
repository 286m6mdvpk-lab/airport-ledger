import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'friday_models.dart';

class FridaySettingsStore {
  const FridaySettingsStore();

  static const String _settingsKey = 'friday_settings_v1';
  static const String _logsKey = 'friday_logs_v1';

  Future<FridaySettings> loadSettings() async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    final String? raw = preferences.getString(_settingsKey);
    if (raw == null || raw.isEmpty) {
      return const FridaySettings();
    }
    try {
      return FridaySettings.fromJson(
        Map<String, dynamic>.from(jsonDecode(raw) as Map<dynamic, dynamic>),
      );
    } catch (_) {
      return const FridaySettings();
    }
  }

  Future<void> saveSettings(FridaySettings settings) async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    await preferences.setString(_settingsKey, jsonEncode(settings.toJson()));
  }

  Future<List<FridayLogEntry>> loadLogs() async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    final String? raw = preferences.getString(_logsKey);
    if (raw == null || raw.isEmpty) {
      return const <FridayLogEntry>[];
    }
    try {
      final List<dynamic> decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map<dynamic, dynamic>>()
          .map(
            (Map<dynamic, dynamic> item) =>
                FridayLogEntry.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList(growable: false);
    } catch (_) {
      return const <FridayLogEntry>[];
    }
  }

  Future<void> saveLogs(List<FridayLogEntry> logs) async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    final List<Map<String, dynamic>> encoded = logs
        .take(120)
        .map((FridayLogEntry item) => item.toJson())
        .toList(growable: false);
    await preferences.setString(_logsKey, jsonEncode(encoded));
  }
}
