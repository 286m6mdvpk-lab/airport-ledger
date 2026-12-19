import 'dart:io';

import 'package:airport_ledger/theme/app_themes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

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
  test('theme, sound and haptics persist locally', () async {
    final _MemoryThemeStore store = _MemoryThemeStore();
    final ThemeController first = ThemeController(store: store);
    await first.load();

    expect(first.themeId, AppThemeId.rose);
    expect(first.theme.label, '玫瑰红与白色');
    expect(first.soundEnabled, isTrue);
    expect(first.hapticsEnabled, isTrue);

    await first.setTheme(AppThemeId.eldenRing);
    await first.setSoundEnabled(false);
    await first.setHapticsEnabled(false);

    final ThemeController reopened = ThemeController(store: store);
    await reopened.load();
    expect(reopened.themeId, AppThemeId.eldenRing);
    expect(reopened.theme.assetId, 'elden');
    expect(reopened.soundEnabled, isFalse);
    expect(reopened.hapticsEnabled, isFalse);
  });

  test('five themes expose distinct palettes and shared color contrast', () {
    expect(AppThemeSpec.all.length, 5);
    expect(
      AppThemeSpec.all.map((AppThemeSpec item) => item.label).toSet().length,
      5,
    );
    for (final AppThemeSpec spec in AppThemeSpec.all) {
      expect(spec.primary, isNot(spec.backgroundBottom));
      expect(spec.text, isNot(spec.surface));
      expect(spec.assetId, isNotEmpty);
    }
    expect(AppThemeSpec.rose.primary.r, greaterThan(0.6));
    expect(AppThemeSpec.spiderverse.borderWidth, greaterThanOrEqualTo(3));
    expect(AppThemeSpec.minecraft.cardRadius, 0);
    expect(AppThemeSpec.eldenRing.brightness.name, 'dark');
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
