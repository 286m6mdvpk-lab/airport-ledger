import 'dart:ui' show Size;

import 'package:airport_ledger/db/task_dao.dart';
import 'package:airport_ledger/main.dart';
import 'package:airport_ledger/services/photo_storage.dart';
import 'package:airport_ledger/services/reminder_service.dart';
import 'package:airport_ledger/services/vision_api.dart';
import 'package:airport_ledger/view_models/task_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Scrollable;
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

void main() {
  testWidgets('home renders on phone and tablet widths without overflow', (
    WidgetTester tester,
  ) async {
    ffi.sqfliteFfiInit();
    final TaskDao dao = TaskDao(
      databaseFactory: ffi.databaseFactoryFfi,
      databasePath: ffi.inMemoryDatabasePath,
    );
    addTearDown(() => tester.runAsync(dao.close));

    final TaskViewModel viewModel = TaskViewModel(
      taskDao: dao,
      visionApi: VisionApi(),
      reminderService: ReminderService(),
      photoStorage: PhotoStorage(),
    );
    await tester.runAsync(viewModel.initialize);

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(AirportLedgerApp(viewModel: viewModel));
    await tester.pumpAndSettle();

    expect(find.text('机场安检台账'), findsOneWidget);
    expect(find.text('通知时间'), findsOneWidget);
    expect(find.text('完毕'), findsOneWidget);
    expect(find.byTooltip('修改开始检查时间'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final Finder pickButton = find.text('拍签单识别');
    await tester.scrollUntilVisible(
      pickButton,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(pickButton);
    await tester.pumpAndSettle();
    expect(find.text('拍照'), findsOneWidget);
    expect(find.text('从相册选择'), findsOneWidget);
    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();

    tester.view.physicalSize = const Size(1024, 768);
    await tester.pumpAndSettle();

    expect(find.text('签单照片与识别'), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();

    expect(find.text('台账预览'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
