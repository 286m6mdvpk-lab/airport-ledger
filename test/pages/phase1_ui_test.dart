import 'package:airport_ledger/db/task_dao.dart';
import 'package:airport_ledger/models/task.dart';
import 'package:airport_ledger/pages/home_page.dart';
import 'package:airport_ledger/pages/task_execution_page.dart';
import 'package:airport_ledger/services/clipboard_service.dart';
import 'package:airport_ledger/services/photo_storage.dart';
import 'package:airport_ledger/services/reminder_service.dart';
import 'package:airport_ledger/services/vision_api.dart';
import 'package:airport_ledger/view_models/task_view_model.dart';
import 'package:airport_ledger/widgets/top_toast.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

class _ClipboardFake implements ClipboardWriter {
  final List<String> values = <String>[];

  @override
  Future<void> writeText(String text) async {
    values.add(text);
  }
}

void main() {
  late TaskDao dao;
  late TaskViewModel vm;
  late _ClipboardFake clipboard;

  setUp(() async {
    ffi.sqfliteFfiInit();
    dao = TaskDao(
      databaseFactory: ffi.databaseFactoryFfi,
      databasePath: ffi.inMemoryDatabasePath,
    );
    clipboard = _ClipboardFake();
    vm = TaskViewModel(
      taskDao: dao,
      visionApi: VisionApi(),
      reminderService: ReminderService(),
      photoStorage: PhotoStorage(),
      clipboardWriter: clipboard,
    );
    await vm.initialize();
  });

  tearDown(() async => dao.close());

  Future<void> setPhone(WidgetTester tester, Size size) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
  }

  testWidgets('home is responsive and exposes multi-task controls', (
    WidgetTester tester,
  ) async {
    await setPhone(tester, const Size(390, 844));
    await tester.pumpWidget(MaterialApp(home: HomePage(viewModel: vm)));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('机场现场安检台账'), findsOneWidget);
    expect(find.text('今日总单'), findsOneWidget);
    expect(find.byKey(const Key('task-search-field')), findsOneWidget);
    expect(find.byKey(const Key('new-task-button')), findsOneWidget);
    expect(find.text('合并导出PDF'), findsOneWidget);
    expect(find.text('教学模式'), findsOneWidget);
    expect(
      find.byKey(ValueKey<String>('task-unwithdrawn-${vm.task!.id}')),
      findsOneWidget,
    );
    expect(
      find.byKey(ValueKey<String>('task-ungrouped-${vm.task!.id}')),
      findsOneWidget,
    );
    expect(find.text('未撤岗'), findsWidgets);
    expect(find.text('未发群'), findsWidgets);
    expect(vm.task!.fields.gate, '');
    expect(tester.takeException(), isNull);

    await setPhone(tester, const Size(900, 1100));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('execution page has fixed timeline, clickable clock picker and actions', (
    WidgetTester tester,
  ) async {
    await setPhone(tester, const Size(390, 844));
    await tester.pumpWidget(
      MaterialApp(home: TaskExecutionPage(viewModel: vm)),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('execution-gate')), findsOneWidget);
    expect(find.byKey(const Key('execution-flight')), findsOneWidget);
    expect(find.byKey(const Key('reset-task-button')), findsOneWidget);
    for (final String label in <String>['通知', '到场', '开始', '完毕', '撤岗']) {
      expect(find.byKey(Key('timeline-$label')), findsOneWidget);
    }
    expect(find.byKey(const Key('record-notification')), findsOneWidget);
    expect(find.byKey(const Key('record-arrival')), findsOneWidget);
    expect(find.byKey(const Key('record-withdrawal')), findsOneWidget);
    expect(find.byKey(const Key('capture-sign-photo')), findsOneWidget);

    await tester.tap(find.byKey(const Key('timeline-通知')));
    await tester.pumpAndSettle();
    expect(find.byType(CupertinoDatePicker), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('top toast appears above and never covers bottom actions', (
    WidgetTester tester,
  ) async {
    await setPhone(tester, const Size(390, 844));
    await tester.pumpWidget(
      MaterialApp(home: TaskExecutionPage(viewModel: vm)),
    );
    await tester.pumpAndSettle();
    BuildContext context = tester.element(find.byType(TaskExecutionPage));
    TopToast.show(context, '顶部测试提示');
    await tester.pump();

    final Finder toast = find.byKey(const Key('top-toast-message'));
    expect(toast, findsOneWidget);
    final double toastTop = tester.getTopLeft(toast).dy;
    expect(toastTop, lessThan(80));

    final Finder bottomAction = find.text('行李拍照');
    expect(
      toastTop,
      lessThan(tester.getTopLeft(bottomAction).dy),
    );
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('arrival page exposes the exact copyable short sentence', (
    WidgetTester tester,
  ) async {
    await setPhone(tester, const Size(390, 844));
    final Task current = vm.task!;
    final Task arrived = current.copyWith(
      notifyTime: DateTime(2026, 12, 23, 18, 38).millisecondsSinceEpoch,
      arriveTime: DateTime(2026, 12, 23, 18, 41).millisecondsSinceEpoch,
      startCheckTime: DateTime(2026, 12, 23, 18, 43).millisecondsSinceEpoch,
      fields: current.fields.copyWith(gate: '568A'),
    );
    await tester.runAsync(() async {
      await dao.upsert(arrived);
      await vm.selectTask(arrived.id);
    });

    await tester.pumpWidget(
      MaterialApp(home: TaskExecutionPage(viewModel: vm)),
    );
    await tester.pumpAndSettle();

    const String expected = '2026年12月23日1838时接调度通知，前往568A登机口进行溢出行李安检，1841时到达现场。';
    expect(find.byKey(const Key('arrival-sentence-text')), findsOneWidget);
    expect(find.text(expected), findsOneWidget);
    expect(find.byKey(const Key('copy-arrival-sentence')), findsOneWidget);

    await tester.tap(find.byKey(const Key('copy-arrival-sentence')));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 60)),
    );
    await tester.pump();
    expect(clipboard.values.last, expected);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('recognition asks whether manual fields should be kept', (
    WidgetTester tester,
  ) async {
    await setPhone(tester, const Size(390, 844));
    final Task current = vm.task!;
    final Task manual = current.copyWith(
      fields: current.fields.copyWith(flightNo: 'CZ3561', gate: '568A'),
      manualRecognizedFields: const <String>{'flightNo', 'gate'},
      photosJson: '["/missing-sign.jpg"]',
    );
    await tester.runAsync(() async {
      await dao.upsert(manual);
      await dao.insertPhoto(
        taskId: manual.id,
        path: '/missing-sign.jpg',
        kind: PhotoKind.sign,
      );
      await vm.selectTask(manual.id);
    });

    await tester.pumpWidget(
      MaterialApp(home: TaskExecutionPage(viewModel: vm)),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('重新识别'),
      260,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    await tester.tap(find.text('重新识别'));
    await tester.pumpAndSettle();

    expect(find.text('识别结果如何处理人工修改？'), findsOneWidget);
    expect(
      find.byKey(const Key('preserve-manual-recognition')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('overwrite-manual-recognition')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
