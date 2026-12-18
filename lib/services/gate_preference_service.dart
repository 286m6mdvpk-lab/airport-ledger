import 'package:shared_preferences/shared_preferences.dart';

abstract class GatePreferenceStore {
  Future<String?> loadGate();
  Future<void> saveGate(String gate);
}

class NoopGatePreferenceStore implements GatePreferenceStore {
  const NoopGatePreferenceStore();

  @override
  Future<String?> loadGate() async => null;

  @override
  Future<void> saveGate(String gate) async {}
}

class SharedPreferencesGateStore implements GatePreferenceStore {
  const SharedPreferencesGateStore();

  static const String _gateKey = 'last_selected_gate';

  @override
  Future<String?> loadGate() async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    return preferences.getString(_gateKey);
  }

  @override
  Future<void> saveGate(String gate) async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    await preferences.setString(_gateKey, gate);
  }
}
