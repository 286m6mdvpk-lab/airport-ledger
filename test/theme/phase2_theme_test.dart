import 'dart:io';

import 'package:airport_ledger/theme/app_themes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

class _MemoryThemeStore implements ThemePreferenceStore {
  final Map<String, String> values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }
}

void main() {
  test('single appearance, sound and haptics persist locally', () async {
    final _MemoryThemeStore store = _MemoryThemeStore();
    final ThemeController first = ThemeController(store: store);
    await first.load();

    expect(first.themeId, AppThemeId.apple);
    expect(first.theme.label, 'Apple 原生风');
    expect(first.appearanceMode, AppAppearanceMode.system);
    expect(first.soundEnabled, isTrue);
    expect(first.hapticsEnabled, isTrue);

    await first.setAppearanceMode(AppAppearanceMode.dark);
    await first.setSoundEnabled(false);
    await first.setHapticsEnabled(false);

    final ThemeController reopened = ThemeController(store: store);
    await reopened.load();
    expect(reopened.themeId, AppThemeId.apple);
    expect(reopened.appearanceMode, AppAppearanceMode.dark);
    expect(reopened.theme.assetId, 'apple');
    expect(reopened.theme.brightness, Brightness.dark);
    expect(reopened.soundEnabled, isFalse);
    expect(reopened.hapticsEnabled, isFalse);
  });

  test('Apple light and dark variants share one semantic system', () {
    for (final AppThemeSpec spec in <AppThemeSpec>[
      AppThemeSpec.rose,
      AppThemeSpec.appleDark,
    ]) {
      expect(spec.primary, isNot(spec.backgroundBottom));
      expect(spec.text, isNot(spec.surface));
      expect(spec.assetId, 'apple');
      expect(spec.cardRadius, 18);
    }
    expect(AppThemeSpec.rose.brightness, Brightness.light);
    expect(AppThemeSpec.appleDark.brightness, Brightness.dark);
    expect(AppThemeSpec.appleDark.id, AppThemeSpec.rose.id);
    expect(AppThemeSpec.all, <AppThemeSpec>[AppThemeSpec.appleLight]);
  });

  test('legacy theme preferences migrate to Apple only', () async {
    final _MemoryThemeStore store = _MemoryThemeStore();
    store.values[ThemeController.themeKey] = 'minecraft';
    final ThemeController controller = ThemeController(store: store);

    await controller.load();

    expect(controller.themeId, AppThemeId.apple);
    expect(controller.theme.assetId, 'apple');
  });

  test('fixed cyber brand icons and launch pages exist at expected sizes', () {
    final Map<String, int> expected = <String, int>{
      'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png': 1024,
      'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-60x60@3x.png': 180,
      'ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage@3x.png': 504,
      'android/app/src/main/res/mipmap-mdpi/ic_launcher.png': 48,
      'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png': 192,
      'android/app/src/main/res/drawable/launch_brand.png': 256,
    };
    for (final MapEntry<String, int> entry in expected.entries) {
      final File file = File(entry.key);
      expect(file.existsSync(), isTrue, reason: file.path);
      final img.Image? decoded = img.decodePng(file.readAsBytesSync());
      expect(decoded, isNotNull, reason: file.path);
      expect(decoded!.width, entry.value, reason: file.path);
    }
  });
}
