import 'package:airport_ledger/pages/settings_page.dart';
import 'package:airport_ledger/services/recognition_preferences.dart';
import 'package:airport_ledger/services/settings_service.dart';
import 'package:airport_ledger/services/vision_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _SettingsFake implements VisionSettingsStore {
  _SettingsFake();

  VisionApiConfig config = const VisionApiConfig(
    endpoint: '',
    apiKey: '',
    model: '',
  );

  @override
  Future<VisionApiConfig> loadConfig() async => config;

  @override
  Future<void> saveConfig(VisionApiConfig value) async {
    config = value;
  }
}

class _RecognitionStoreFake implements RecognitionPreferenceStore {
  RecognitionMode mode = RecognitionMode.cloudOnly;

  @override
  Future<RecognitionMode> loadMode() async => mode;

  @override
  Future<void> saveMode(RecognitionMode value) async {
    mode = value;
  }
}

void main() {
  testWidgets('settings page validates and saves URL, key, and model', (
    WidgetTester tester,
  ) async {
    final _SettingsFake store = _SettingsFake();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(home: SettingsPage(settingsService: store)),
    );
    await tester.pumpAndSettle();

    expect(find.byType(TextFormField), findsNWidgets(3));
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('保存设置'));
    await tester.pumpAndSettle();
    expect(find.text('请输入完整、有效的接口地址'), findsOneWidget);
    expect(find.text('请输入 API Key'), findsOneWidget);
    expect(find.text('请输入模型名称'), findsOneWidget);

    final Finder fields = find.byType(TextFormField);
    await tester.enterText(
      fields.at(0),
      'https://api.example.test/v1/chat/completions',
    );
    await tester.enterText(fields.at(1), 'local-test-key');
    await tester.enterText(fields.at(2), 'vision-test-model');
    await tester.ensureVisible(find.text('保存设置'));
    await tester.tap(find.text('保存设置'));
    await tester.pumpAndSettle();

    expect(store.config.endpoint, 'https://api.example.test/v1/chat/completions');
    expect(store.config.apiKey, 'local-test-key');
    expect(store.config.model, 'vision-test-model');
    expect(find.text('视觉 API 设置已安全保存'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('offline mode saves without requiring cloud API fields', (
    WidgetTester tester,
  ) async {
    final _SettingsFake store = _SettingsFake();
    final _RecognitionStoreFake recognition = _RecognitionStoreFake();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: SettingsPage(
          settingsService: store,
          recognitionPreferences: recognition,
          offlineModelAvailable: () async => true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const Key('recognition-mode-offlineOnly')),
    );
    await tester.pump();
    await tester.ensureVisible(find.text('保存设置'));
    await tester.tap(find.text('保存设置'));
    await tester.pumpAndSettle();

    expect(recognition.mode, RecognitionMode.offlineOnly);
    expect(store.config.endpoint, isEmpty);
    expect(find.text('离线识别模式已保存'), findsOneWidget);
    expect(find.textContaining('飞行模式也可识别'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
