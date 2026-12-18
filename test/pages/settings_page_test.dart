import 'package:airport_ledger/pages/settings_page.dart';
import 'package:airport_ledger/services/sound_effect_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  tearDown(() => SoundEffectService.instance.setEnabled(true));

  testWidgets('settings shows the bundled OCR engine without API fields', (
    WidgetTester tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: SettingsPage(offlineModelAvailable: () async => true),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('内置识别引擎'), findsOneWidget);
    expect(find.text('PP-OCRv5 Mobile · 完全离线'), findsOneWidget);
    expect(find.text('已就绪'), findsOneWidget);
    expect(find.textContaining('无需 API Key'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sound switch changes the global button sound state', (
    WidgetTester tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: SettingsPage(offlineModelAvailable: () async => true),
      ),
    );
    await tester.pumpAndSettle();

    final Finder enabled = find.text('按键音效：开启');
    await tester.ensureVisible(enabled);
    await tester.tap(enabled);
    await tester.pump();

    expect(SoundEffectService.instance.enabled, isFalse);
    expect(find.text('按键音效：关闭'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('missing bundled model is shown explicitly', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SettingsPage(offlineModelAvailable: () async => false),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('资源缺失'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
