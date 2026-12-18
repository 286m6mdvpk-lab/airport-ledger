import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'vision_api.dart';

abstract interface class VisionSettingsStore {
  Future<VisionApiConfig> loadConfig();

  Future<void> saveConfig(VisionApiConfig config);
}

class SettingsService implements VisionSettingsStore {
  SettingsService({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const String _baseUrlKey = 'vision_api_base_url';
  static const String _apiKeyKey = 'vision_api_key';
  static const String _modelKey = 'vision_api_model';

  final FlutterSecureStorage _storage;

  @override
  Future<VisionApiConfig> loadConfig() async {
    final String baseUrl = (await _storage.read(key: _baseUrlKey)) ?? '';
    final String apiKey = (await _storage.read(key: _apiKeyKey)) ?? '';
    final String model = (await _storage.read(key: _modelKey)) ?? '';
    return VisionApiConfig(
      endpoint: baseUrl.trim(),
      apiKey: apiKey.trim(),
      model: model.trim(),
    );
  }

  @override
  Future<void> saveConfig(VisionApiConfig config) async {
    await _storage.write(
      key: _baseUrlKey,
      value: config.endpoint.trim(),
    );
    await _storage.write(
      key: _apiKeyKey,
      value: config.apiKey.trim(),
    );
    await _storage.write(
      key: _modelKey,
      value: config.model.trim(),
    );
  }
}
