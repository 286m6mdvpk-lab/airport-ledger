import 'package:airport_ledger/db/task_dao.dart';
import 'package:airport_ledger/models/task.dart';
import 'package:airport_ledger/pages/home_page.dart';
import 'package:airport_ledger/services/clipboard_service.dart';
import 'package:airport_ledger/services/photo_storage.dart';
import 'package:airport_ledger/services/reminder_service.dart';
import 'package:airport_ledger/services/vision_api.dart';
import 'package:airport_ledger/theme/minecraft_theme.dart';
import 'package:airport_ledger/view_models/task_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _MemoryTaskDao extends TaskDao {
  _MemoryTaskDao(this.task);

  Task task;

  @override
  Future<Task?> getLatestTask() async => task;

  @override
  Future<List<Task>> getAllTasks() async => <Task>[task];

  @override
  Future<void> upsert(Task value) async {
    task = value;
  }
}

class _ClipboardFake implements ClipboardWriter {
  String? text;

  @override
  Future<void> writeText(String value) async {
    text = value;
  }
}

void main() {
  testWidgets('home exposes Minecraft controls, short sentence, and manual copy', (
    WidgetTester tester,
  ) async {
    final Task task = Task.create().copyWith(
      notifiedAtMillis: DateTime(
        2026,
        12,
        17,
        5,
        58,
      ).millisecondsSinceEpoch,
      arrivedAtMillis: DateTime(
        2026,
        12,
        17,
        6,
        1,
      ).millisecondsSinceEpoch,
      startCheckAtMillis: DateTime(
        2026,
        12,
        17,
        6,
        3,
      ).millisecondsSinceEpoch,
      fields: const TaskFields(gate: '562'),
    );
    final _ClipboardFake clipboard = _ClipboardFake();
    final TaskViewModel viewModel = TaskViewModel(
      taskDao: _MemoryTaskDao(task),
      visionApi: VisionApi(),
      reminderService: ReminderService(),
      photoStorage: PhotoStorage(),
      clipboardWriter: clipboard,
    );
    await viewModel.initialize();

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(home: HomePage(viewModel: viewModel)),
    );
    await tester.pumpAndSettle();

    expect(find.text('机场安检台账'), findsOneWidget);
    expect(find.text('通知时间'), findsOneWidget);
    expect(find.text('到岗时间'), findsOneWidget);
    expect(find.text('拍签单识别'), findsOneWidget);
    expect(find.text('撤岗时间'), findsOneWidget);
    expect(find.byKey(const Key('current-step-primary')), findsOneWidget);
    expect(find.text('拍摄或选择签单'), findsOneWidget);
    expect(find.textContaining('① 已记录'), findsOneWidget);
    expect(find.textContaining('② 已记录'), findsOneWidget);
    expect(find.textContaining('③ 相机 / 相册'), findsOneWidget);
    expect(find.byKey(const Key('gate-step-minus10')), findsOneWidget);
    expect(find.byKey(const Key('gate-step-minus1')), findsOneWidget);
    expect(find.byKey(const Key('gate-step-plus1')), findsOneWidget);
    expect(find.byKey(const Key('gate-step-plus10')), findsOneWidget);
    expect(find.byKey(const Key('gate-suffix-none')), findsOneWidget);
    expect(find.byKey(const Key('gate-suffix-a')), findsOneWidget);
    expect(find.byKey(const Key('gate-suffix-b')), findsOneWidget);
    expect(find.byKey(const Key('gate-suffix-c')), findsNothing);
    expect(find.byKey(const Key('task-type-overflow')), findsOneWidget);
    expect(find.byKey(const Key('open-ledger-preview')), findsOneWidget);
    expect(find.byKey(const Key('open-settings')), findsOneWidget);
    expect(
      tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .any(
            (CustomPaint paint) =>
                paint.painter is MinecraftBackdropPainter ||
                paint.painter is MinecraftGroundPainter,
          ),
      isTrue,
    );

    const String exactSentence = '12月17日0558时接调度通知，前往562进行溢出行李安检，0601时到达现场。';
    final Finder sentence = find.byKey(const Key('arrival-sentence-text'));
    await tester.scrollUntilVisible(
      sentence,
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text(exactSentence), findsOneWidget);

    final Finder copyButton = find.byKey(
      const Key('copy-arrival-sentence'),
    );
    await tester.ensureVisible(copyButton);
    await tester.pumpAndSettle();
    await tester.tap(copyButton);
    await tester.pumpAndSettle();
    expect(clipboard.text, exactSentence);
    expect(tester.takeException(), isNull);
  });

  testWidgets('gate step and suffix controls update the task and clipboard', (
    WidgetTester tester,
  ) async {
    final Task task = Task.create().copyWith(
      notifiedAtMillis: DateTime(
        2026,
        12,
        17,
        5,
        58,
      ).millisecondsSinceEpoch,
      arrivedAtMillis: DateTime(
        2026,
        12,
        17,
        6,
        1,
      ).millisecondsSinceEpoch,
      startCheckAtMillis: DateTime(
        2026,
        12,
        17,
        6,
        3,
      ).millisecondsSinceEpoch,
      fields: const TaskFields(gate: '548B'),
    );
    final _ClipboardFake clipboard = _ClipboardFake();
    final TaskViewModel viewModel = TaskViewModel(
      taskDao: _MemoryTaskDao(task),
      visionApi: VisionApi(),
      reminderService: ReminderService(),
      photoStorage: PhotoStorage(),
      clipboardWriter: clipboard,
    );
    await viewModel.initialize();

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(home: HomePage(viewModel: viewModel)),
    );
    await tester.pumpAndSettle();

    final Finder minusOne = find.byKey(const Key('gate-step-minus1'));
    await tester.ensureVisible(minusOne);
    await tester.pumpAndSettle();
    await tester.tap(minusOne);
    await tester.pumpAndSettle();

    expect(viewModel.task!.fields.gate, '547B');
    expect(
      clipboard.text,
      '12月17日0558时接调度通知，前往547B进行溢出行李安检，0601时到达现场。',
    );
    expect(tester.takeException(), isNull);
  });
}
