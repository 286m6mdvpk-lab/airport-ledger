import 'package:flutter/foundation.dart';

class FridayFeature {
  const FridayFeature._();

  static const bool preview = bool.fromEnvironment(
    'FRIDAY_PREVIEW',
    defaultValue: false,
  );

  static bool enabledFor({
    required bool isWeb,
    required TargetPlatform platform,
    bool previewEnabled = preview,
  }) {
    if (previewEnabled) {
      return true;
    }
    return !isWeb && platform == TargetPlatform.iOS;
  }

  static bool get enabled => enabledFor(
    isWeb: kIsWeb,
    platform: defaultTargetPlatform,
  );
}
