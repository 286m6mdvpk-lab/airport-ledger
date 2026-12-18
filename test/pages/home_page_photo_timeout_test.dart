import 'dart:async';

import 'package:airport_ledger/db/task_dao.dart';
import 'package:airport_ledger/models/task.dart';
import 'package:airport_ledger/pages/home_page.dart';
import 'package:airport_ledger/services/photo_storage.dart';
import 'package:airport_ledger/services/reminder_service.dart';
import 'package:airport_ledger/services/vision_api.dart';
import 'package:airport_ledger/view_models/task_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';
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

class _HangingPhotoStorage extends PhotoStorage {
  @override
  Future<String?> pickAndPersist(
    ImageSource source, {
    required String taskId,
  }) {
    return Completer<String?>().future;
  }
}

void main() {
  testWidgets('photo pickup timeout clears overlay and shows explicit error', (
    WidgetTester tester,
  ) async {
    final TaskViewModel viewModel = TaskViewModel(
      taskDao: _MemoryTaskDao(Task.create()),
      visionApi: VisionApi(
        client: MockClient((request) async => throw UnimplementedError()),
      ),
      reminderService: ReminderService(),
      photoStorage: _HangingPhotoStorage(),
      photoAcquisitionTimeout: const Duration(milliseconds: 30),
    );
    await viewModel.initialize();

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(home: HomePage(viewModel: viewModel)),
    );
    await tester.pumpAndSettle();

    final Finder pickButton = find.text('拍签单识别');
    await tester.scrollUntilVisible(
      pickButton,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(pickButton);
    await tester.pumpAndSettle();
    await tester.tap(pickButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('拍照'));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.pumpAndSettle();

    expect(find.textContaining('获取照片超时'), findsOneWidget);
    expect(find.text('正在获取照片...'), findsNothing);
    expect(viewModel.pickingPhoto, isFalse);
    expect(tester.takeException(), isNull);
  });
}
