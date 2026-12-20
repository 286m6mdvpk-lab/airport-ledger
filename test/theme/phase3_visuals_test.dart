import 'dart:io';

import 'package:airport_ledger/theme/app_themes.dart';
import 'package:flutter_test/flutter_test.dart';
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
  });
}
