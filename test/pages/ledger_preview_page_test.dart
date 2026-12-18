import 'package:airport_ledger/db/task_dao.dart';
import 'package:airport_ledger/models/task.dart';
import 'package:airport_ledger/pages/ledger_preview_page.dart';
import 'package:airport_ledger/services/photo_storage.dart';
import 'package:airport_ledger/services/reminder_service.dart';
import 'package:airport_ledger/services/vision_api.dart';
import 'package:airport_ledger/view_models/task_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

class _MemoryTaskDao extends TaskDao {
  _MemoryTaskDao(this.tasks);

  final List<Task> tasks;

  @override
  Future<Task?> getLatestActiveTask() async => tasks.first;

  @override
  Future<Task?> getLatestTask() async => tasks.first;

  @override
  Future<List<Task>> getAllTasks() async => List<Task>.of(tasks);

  @override
  Future<void> upsert(Task task) async {
    final int index = tasks.indexWhere((Task item) => item.id == task.id);
    if (index < 0) {
      tasks.add(task);
    } else {
      tasks[index] = task;
    }
  }
}

void main() {
  testWidgets('preview shows fixed ledger text with copy and share actions', (
    WidgetTester tester,
  ) async {
    int at(int hour, int minute) {
      return DateTime(2026, 12, 18, hour, minute).millisecondsSinceEpoch;
    }

    final Task task = Task.create().copyWith(
      notifiedAtMillis: at(20, 5),
      arrivedAtMillis: at(20, 10),
      startCheckAtMillis: at(20, 12),
      withdrawAtMillis: at(20, 32),
      checkCompleteAtMillis: at(20, 30),
      fields: const TaskFields(
        gate: 'A12',
        baggageCount: 3,
        securityStaff: <String>['张三', '李四'],
        groundStaff: '某地服',
        flightNo: 'CZ1234',
        aircraftNo: 'B-1234',
        carrierRep: '南方航空',
      ),
    );
    final TaskDao dao = _MemoryTaskDao(<Task>[task]);

    final TaskViewModel viewModel = TaskViewModel(
      taskDao: dao,
      visionApi: VisionApi(
        client: MockClient((request) async => throw UnimplementedError()),
      ),
      reminderService: ReminderService(),
      photoStorage: PhotoStorage(),
    );
    await viewModel.initialize();

    await tester.pumpWidget(
      MaterialApp(
        home: LedgerPreviewPage(viewModel: viewModel),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining('12月18日2005时接调度通知，前往A12进行溢出行李安检'),
      findsOneWidget,
    );
    expect(find.text('复制'), findsOneWidget);
    expect(find.text('分享'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
