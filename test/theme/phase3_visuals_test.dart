import 'dart:io';
import 'dart:typed_data';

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
  testWidgets('phase three scene art and avatars paint for every theme', (
    WidgetTester tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);

    final ThemeController controller = ThemeController(
      store: _MemoryThemeStore(),
    );
    await controller.load();

    for (final AppThemeSpec spec in AppThemeSpec.all) {
      await controller.setTheme(spec.id);
      for (final ThemeScene scene in ThemeScene.values) {
        await tester.pumpWidget(
          AppThemeScope(
            controller: controller,
            child: MaterialApp(
              theme: buildAppThemeData(spec),
              home: ThemeBackdrop(
                spec: spec,
                scene: scene,
                child: ThemePanel(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '${spec.label} ${scene.name}',
                        style: TextStyle(color: spec.text),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        children: <Widget>[
                          for (int level = 1; level <= 4; level += 1)
                            ThemeTaskAvatar(
                              seed: level - 1,
                              level: level,
                              size: 58,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(
          tester.takeException(),
          isNull,
          reason: '${spec.id.name}/${scene.name} painted with an exception',
        );
        expect(find.byType(ThemeTaskAvatar), findsNWidgets(4));
      }
    }
  });

  test('interactive desktop preview contains all themes and resolves sounds', () {
    final File preview = File('preview/phase3_theme_preview.html');
    expect(preview.existsSync(), isTrue);
    final String html = preview.readAsStringSync();
    for (final AppThemeSpec spec in AppThemeSpec.all) {
      expect(html, contains(spec.id.name));
    }
    expect(html, contains('大法环'));
    expect(html, contains('THWIP!'));
    expect(html, contains('离线音效'));
    expect(html, contains('data-screen="home"'));
    expect(html, contains('data-screen="task"'));
    expect(html, contains('data-screen="teaching"'));

    const List<String> effects = <String>[
      'new_task',
      'notify',
      'arrive',
      'leave',
      'edit_time',
      'copy_sentence',
      'scan_start',
      'scan_ok',
      'scan_fail',
      'shutter',
      'battery_ok',
      'wechat_sent',
      'pdf_done',
      'warn_reset_delete',
      'teach_next',
      'teach_prev',
      'theme_switch',
    ];
    for (final AppThemeSpec spec in AppThemeSpec.all) {
      for (final String effect in effects) {
        expect(
          File('assets/audio/${spec.assetId}/$effect.wav').existsSync(),
          isTrue,
          reason: '${spec.id.name}/$effect.wav',
        );
      }
    }
  });

  test('custom layout workbench exposes live controls and exportable notes', () {
    final File workbench = File('preview/layout_workbench.html');
    expect(workbench.existsSync(), isTrue);
    final String html = workbench.readAsStringSync();
    expect(html, contains('自定义排版工作台'));
    expect(html, contains('layout-settings'));
    expect(html, contains('preview-element-selected'));
    expect(html, contains('下载反馈报告'));
    expect(html, contains('localStorage'));
    expect(html, contains('phase3_theme_preview.html?embed=1'));
    expect(html, contains('主页面'));
    expect(html, contains('任务界面'));
    expect(html, contains('教学界面'));
    expect(html, contains('teachingProgress'));
    expect(html, contains('taskTimeline'));
    expect(html, contains('owBackgroundGallery'));
    expect(html, contains('recordedBackgroundGallery'));
    expect(html, contains('recordedCartoonGallery'));
    expect(html, contains('overwatchSoundBank'));
    expect(html, contains('soundPack'));
    expect(html, contains('backgroundControls'));
    expect(html, contains('completed-sound'));
  });

  test('overwatch highlight asset library is complete and media is valid', () {
    final File manifestFile = File(
      'preview/asset_library/overwatch/audio/manifest.json',
    );
    expect(manifestFile.existsSync(), isTrue);

    final Directory backgrounds = Directory(
      'preview/asset_library/overwatch/backgrounds',
    );
    final Directory cartoons = Directory(
      'preview/asset_library/overwatch/cartoons',
    );
    expect(
      backgrounds.listSync().whereType<File>().where(
        (File file) => file.path.endsWith('.jpg'),
      ),
      hasLength(8),
    );
    expect(
      cartoons.listSync().whereType<File>().where(
        (File file) => file.path.endsWith('.jpg'),
      ),
      hasLength(8),
    );

    for (final File file in backgrounds.listSync().whereType<File>()) {
      if (!file.path.endsWith('.jpg')) {
        continue;
      }
      final img.Image? decoded = img.decodeJpg(file.readAsBytesSync());
      expect(decoded, isNotNull, reason: file.path);
      expect(decoded!.width, 780, reason: file.path);
      expect(decoded.height, 1688, reason: file.path);
    }
    for (final File file in cartoons.listSync().whereType<File>()) {
      if (!file.path.endsWith('.jpg')) {
        continue;
      }
      final img.Image? decoded = img.decodeJpg(file.readAsBytesSync());
      expect(decoded, isNotNull, reason: file.path);
      expect(decoded!.width, 512, reason: file.path);
      expect(decoded.height, 512, reason: file.path);
    }

    final List<String> effects = <String>[
      'new_task',
      'notify',
      'arrive',
      'leave',
      'edit_time',
      'copy_sentence',
      'scan_start',
      'scan_ok',
      'scan_fail',
      'shutter',
      'battery_ok',
      'wechat_sent',
      'pdf_done',
      'warn_reset_delete',
      'teach_next',
      'teach_prev',
      'theme_switch',
    ];
    for (final String effect in effects) {
      final File file = File(
        'preview/asset_library/overwatch/audio/$effect.wav',
      );
      expect(file.existsSync(), isTrue, reason: file.path);
      final Uint8List bytes = file.readAsBytesSync();
      final ByteData data = ByteData.sublistView(bytes);
      expect(String.fromCharCodes(bytes.take(4)), 'RIFF');
      expect(data.getUint16(22, Endian.little), 1);
      expect(data.getUint32(24, Endian.little), 44100);
      expect(data.getUint16(34, Endian.little), 16);
      int peak = 0;
      for (int offset = 44; offset + 1 < bytes.length; offset += 2) {
        final int value = data.getInt16(offset, Endian.little).abs();
        if (value > peak) {
          peak = value;
        }
      }
      expect(peak, greaterThan(500), reason: file.path);
      expect(peak, lessThan(32000), reason: file.path);
    }

    final File recordedManifest = File(
      'preview/asset_library/recorded/manifest.json',
    );
    expect(recordedManifest.existsSync(), isTrue);
    for (final String effect in effects) {
      final File file = File(
        'preview/asset_library/recorded/audio/$effect.wav',
      );
      expect(file.existsSync(), isTrue, reason: file.path);
      final Uint8List bytes = file.readAsBytesSync();
      final ByteData data = ByteData.sublistView(bytes);
      expect(String.fromCharCodes(bytes.take(4)), 'RIFF');
      expect(data.getUint16(22, Endian.little), 1);
      expect(data.getUint32(24, Endian.little), 44100);
      expect(data.getUint16(34, Endian.little), 16);
    }
  });

  test('single SwiftUI-style preview includes light, dark and adaptive sounds', () {
    final File preview = File('preview/apple_ui_preview.html');
    expect(preview.existsSync(), isTrue);
    final String html = preview.readAsStringSync();
    expect(html, contains('data-appearance="light"'));
    expect(html, contains('深色模式'));
    expect(html, contains('data-view="home"'));
    expect(html, contains('data-view="task"'));
    expect(html, contains('data-view="teaching"'));
    expect(html, contains('asset_library/apple/audio/'));

    const List<String> effects = <String>[
      'new_task',
      'notify',
      'arrive',
      'leave',
      'edit_time',
      'copy_sentence',
      'scan_start',
      'scan_ok',
      'scan_fail',
      'shutter',
      'battery_ok',
      'wechat_sent',
      'pdf_done',
      'warn_reset_delete',
      'teach_next',
      'teach_prev',
      'theme_switch',
    ];
    for (final String effect in effects) {
      final File file = File(
        'preview/asset_library/apple/audio/$effect.wav',
      );
      expect(file.existsSync(), isTrue, reason: file.path);
      final Uint8List bytes = file.readAsBytesSync();
      final ByteData data = ByteData.sublistView(bytes);
      expect(String.fromCharCodes(bytes.take(4)), 'RIFF');
      expect(data.getUint16(22, Endian.little), 1);
      expect(data.getUint32(24, Endian.little), 44100);
      expect(data.getUint16(34, Endian.little), 16);
    }
  });
}
