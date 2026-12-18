import 'package:shared_preferences/shared_preferences.dart';

enum RecognitionMode {
  offlineOnly,
  auto,
  cloudOnly,
}

extension RecognitionModeLabel on RecognitionMode {
  String get label {
    return switch (this) {
      RecognitionMode.offlineOnly => '仅离线',
      RecognitionMode.auto => '自动',
      RecognitionMode.cloudOnly => '仅云端',
    };
  }
}

abstract interface class RecognitionPreferenceStore {
  Future<RecognitionMode> loadMode();

  Future<void> saveMode(RecognitionMode mode);
}

class NoopRecognitionPreferenceStore implements RecognitionPreferenceStore {
  const NoopRecognitionPreferenceStore();

  @override
  Future<RecognitionMode> loadMode() async => RecognitionMode.cloudOnly;

  @override
  Future<void> saveMode(RecognitionMode mode) async {}
}

class SharedPreferencesRecognitionStore implements RecognitionPreferenceStore {
  const SharedPreferencesRecognitionStore();

  static const String _modeKey = 'recognition_mode';

  @override
  Future<RecognitionMode> loadMode() async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    final String? stored = preferences.getString(_modeKey);
    return RecognitionMode.values.firstWhere(
      (RecognitionMode mode) => mode.name == stored,
      orElse: () => RecognitionMode.cloudOnly,
    );
  }

  @override
  Future<void> saveMode(RecognitionMode mode) async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    await preferences.setString(_modeKey, mode.name);
  }
}
