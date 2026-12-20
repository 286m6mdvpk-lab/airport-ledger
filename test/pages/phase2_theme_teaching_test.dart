import 'package:airport_ledger/db/task_dao.dart';
import 'package:airport_ledger/main.dart';
import 'package:airport_ledger/pages/teaching_mode_page.dart';
import 'package:airport_ledger/pages/settings_page.dart';
import 'package:airport_ledger/services/clipboard_service.dart';
import 'package:airport_ledger/services/photo_storage.dart';
import 'package:airport_ledger/services/reminder_service.dart';
import 'package:airport_ledger/services/vision_api.dart';
import 'package:airport_ledger/services/sound_effect_service.dart';
import 'package:airport_ledger/theme/app_themes.dart';
import 'package:airport_ledger/view_models/task_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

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
  late TaskDao dao;
  late TaskViewModel vm;

  setUp(() async {
    ffi.sqfliteFfiInit();
    dao = TaskDao(
      databaseFactory: ffi.databaseFactoryFfi,
      databasePath: ffi.inMemoryDatabasePath,
    );
    vm = TaskViewModel(
      taskDao: dao,
      visionApi: VisionApi(),
      reminderService: ReminderService(),
      photoStorage: PhotoStorage(),
      clipboardWriter: const SystemClipboardWriter(),
    );
    await vm.initialize();
    await vm.recordNotification(at: DateTime(2026, 12, 19, 8, 0));
    await vm.setGate('568A');
  });

  tearDown(() async => dao.close());

  testWidgets('switching appearance modes keeps task data intact', (
    WidgetTester tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);

    final ThemeController controller = ThemeController(
      store: _MemoryThemeStore(),
    );
    await controller.load();
    final String taskId = vm.task!.id;
    final int notifyTime = vm.task!.notifyTime!;

    await tester.pumpWidget(
      AirportLedgerApp(viewModel: vm, themeController: controller),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    for (final AppAppearanceMode mode in AppAppearanceMode.values) {
      await controller.setAppearanceMode(mode);
      await tester.pumpAndSettle();
      expect(find.textContaining('Apple 原生风'), findsWidgets);
      expect(vm.task!.id, taskId);
      expect(vm.task!.notifyTime, notifyTime);
      expect(vm.task!.gate, '568A');
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('teaching mode has seven steps, previous, next and skip', (
    WidgetTester tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(home: const TeachingModePage()),
    );
    await tester.pumpAndSettle();

    expect(find.text('1 / 7'), findsOneWidget);
    expect(find.text('01'), findsOneWidget);
    expect(find.text('新建任务并选择机位'), findsOneWidget);
    expect(find.byKey(const Key('teaching-prev')), findsOneWidget);

    for (int step = 1; step < 7; step += 1) {
      await tester.tap(find.byKey(const Key('teaching-next')));
      await tester.pumpAndSettle();
      expect(find.text('${step + 1} / 7'), findsOneWidget);
      expect(
        find.text('${step + 1}'.padLeft(2, '0')),
        findsOneWidget,
      );
      if (step == 1) {
        expect(find.text('记录通知时间'), findsOneWidget);
      }
      if (step == 2) {
        expect(find.text('记录到场并自动复制短句'), findsOneWidget);
      }
    }
    expect(find.text('统计与 PDF 导出'), findsOneWidget);

    await tester.tap(find.byKey(const Key('teaching-prev')));
    await tester.pumpAndSettle();
    expect(find.text('6 / 7'), findsOneWidget);

    await tester.tap(find.byKey(const Key('teaching-skip')));
    await tester.pumpAndSettle();
    expect(find.byType(TeachingModePage), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings switches Apple appearance and keeps sound controls', (
    WidgetTester tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    addTearDown(() async {
      await SoundEffectService.instance.setEnabled(true);
      await SoundEffectService.instance.setHapticsEnabled(true);
    });

    final ThemeController controller = ThemeController(
      store: _MemoryThemeStore(),
    );
    await controller.load();
    await tester.pumpWidget(
      AppThemeScope(
        controller: controller,
        child: MaterialApp(
          theme: buildAppThemeData(controller.theme),
          home: SettingsPage(
            viewModel: vm,
            offlineModelAvailable: () async => true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('外观与深色模式'), findsOneWidget);
    expect(
      find.text('只保留 Apple 原生风，可跟随系统或手动切换'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('appearance-mode-control')), findsOneWidget);
    expect(find.text('跟随系统'), findsOneWidget);
    expect(find.text('浅色'), findsOneWidget);
    expect(find.text('深色'), findsOneWidget);

    await controller.setAppearanceMode(AppAppearanceMode.dark);
    await tester.pumpAndSettle();
    expect(controller.appearanceMode, AppAppearanceMode.dark);
    expect(controller.theme.brightness, Brightness.dark);
    expect(tester.takeException(), isNull);
  });
}
