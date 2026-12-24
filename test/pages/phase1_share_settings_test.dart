import 'package:airport_ledger/db/task_dao.dart';
import 'package:airport_ledger/pages/group_share_page.dart';
import 'package:airport_ledger/pages/settings_page.dart';
import 'package:airport_ledger/services/clipboard_service.dart';
import 'package:airport_ledger/services/gallery_saver_service.dart';
import 'package:airport_ledger/services/group_share_service.dart';
import 'package:airport_ledger/services/photo_storage.dart';
import 'package:airport_ledger/services/reminder_service.dart';
import 'package:airport_ledger/services/vision_api.dart';
import 'package:airport_ledger/view_models/task_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

class _ClipboardFake implements ClipboardWriter {
  String? text;

  @override
  Future<void> writeText(String value) async {
    text = value;
  }
}

class _GalleryFake implements GallerySaver {
  @override
  Future<void> saveImages(List<String> paths) async {}
}

class _ShareFake implements GroupShareGateway {
  String? text;

  @override
  Future<void> share({
    required String text,
    required List<String> imagePaths,
    Rect? sharePositionOrigin,
  }) async {
    this.text = text;
  }
}

void main() {
  late TaskDao dao;
  late _ClipboardFake clipboard;
  late _ShareFake share;
  late TaskViewModel vm;

  setUp(() async {
    ffi.sqfliteFfiInit();
    dao = TaskDao(
      databaseFactory: ffi.databaseFactoryFfi,
      databasePath: ffi.inMemoryDatabasePath,
    );
    clipboard = _ClipboardFake();
    share = _ShareFake();
    vm = TaskViewModel(
      taskDao: dao,
      visionApi: VisionApi(),
      reminderService: ReminderService(),
      photoStorage: PhotoStorage(),
      clipboardWriter: clipboard,
      shareGateway: share,
      gallerySaver: _GalleryFake(),
    );
    await vm.initialize();
  });

  tearDown(() async => dao.close());

  testWidgets('share page asks whether sent before marking', (
    WidgetTester tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(home: GroupSharePage(viewModel: vm)),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('已自动复制最新台账文字'), findsOneWidget);
    expect(vm.task!.sentToGroup, isFalse);

    await tester.tap(find.text('仅发送台账文字'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pumpAndSettle();
    expect(find.text('是否已发送？'), findsOneWidget);
    expect(vm.task!.sentToGroup, isFalse);

    await tester.tap(find.text('已发送'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pump();
    expect(vm.task!.sentToGroup, isTrue);
    await tester.pump(const Duration(seconds: 4));
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings exposes reminder switch and diagnostics', (
    WidgetTester tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: SettingsPage(
          viewModel: vm,
          offlineModelAvailable: () async => true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('内置 PP-OCRv5 Mobile'), findsOneWidget);
    expect(find.text('已就绪'), findsOneWidget);
    expect(find.text('制作人：区域二大队四中队'), findsOneWidget);
    expect(find.byKey(const Key('arrival-reminder-switch')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('诊断日志'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    expect(find.text('诊断日志'), findsOneWidget);
    expect(vm.arrivalReminderEnabled, isFalse);

    await tester.ensureVisible(
      find.byKey(const Key('arrival-reminder-switch')),
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('arrival-reminder-switch')));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pump();
    expect(vm.arrivalReminderEnabled, isTrue);
    expect(tester.takeException(), isNull);
  });
}
