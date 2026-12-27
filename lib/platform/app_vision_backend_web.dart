import '../services/settings_service.dart';
import '../services/vision_api.dart';

class AppVisionBackend {
  AppVisionBackend._(this.engine);

  factory AppVisionBackend.create() {
    final SettingsService settings = SettingsService();
    return AppVisionBackend._(
      VisionApi(configProvider: settings.loadConfig),
    );
  }

  final VisionApi engine;

  Future<bool> isModelAvailable() async => true;
}
