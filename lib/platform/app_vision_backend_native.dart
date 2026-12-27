import '../services/offline_vision_engine.dart';
import '../services/vision_api.dart';

class AppVisionBackend {
  AppVisionBackend._(this.engine);

  factory AppVisionBackend.create() {
    return AppVisionBackend._(OfflineVisionEngine());
  }

  final VisionApi engine;

  Future<bool> isModelAvailable() async {
    final VisionApi current = engine;
    return current is OfflineVisionEngine ? current.isModelAvailable() : false;
  }
}
