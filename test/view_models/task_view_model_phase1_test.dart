import 'dart:ui';

import 'package:airport_ledger/db/task_dao.dart';
import 'package:airport_ledger/models/task.dart';
import 'package:airport_ledger/services/battery_recognition_service.dart';
import 'package:airport_ledger/services/clipboard_service.dart';
import 'package:airport_ledger/services/gallery_saver_service.dart';
import 'package:airport_ledger/services/group_share_service.dart';
import 'package:airport_ledger/services/ledger_builder.dart';
import 'package:airport_ledger/services/photo_storage.dart';
import 'package:airport_ledger/services/reminder_service.dart';
import 'package:airport_ledger/services/vision_api.dart';
import 'package:airport_ledger/view_models/task_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

class _ReminderFake extends ReminderService {
  int scheduled = 0;
  int cancelled = 0;

  @override
  Future<void> scheduleArrivalReminder(int arrivedAtMillis) async {
    scheduled += 1;
  }

  @override
  Future<void> cancelArrivalReminder() async {
    cancelled += 1;
  }
}

class _VisionFake extends VisionApi {
  _VisionFake({VisionRecognitionResult? result})
    : result = result ?? VisionRecognitionResult.pending('pending');

  VisionRecognitionResult result;

  @override
  Future<VisionRecognitionResult> recognizeImage(String imagePath) async {
    return result;
  }
}

class _PhotoFake extends PhotoStorage {
  int count = 0;
  Object? error;
  final List<PhotoKind> kinds = <PhotoKind>[];

  @override
  Future<String?> pickAndPersist(
    ImageSource source, {
    required String taskId,
    PhotoKind kind = PhotoKind.sign,
  }) async {
    if (error != null) {
      throw error!;
    }
    kinds.add(kind);
    count += 1;
    return '/local/${taskId}_${kind.name}_$count.jpg';
  }
}

class _ClipboardFake implements ClipboardWriter {
  final List<String> values = <String>[];

  @override
  Future<void> writeText(String text) async {
    values.add(text);
  }
}

class _ShareFake implements GroupShareGateway {
  String? text;
  List<String> paths = <String>[];

  @override
  Future<void> share({
    required String text,
    required List<String> imagePaths,
    Rect? sharePositionOrigin,
  }) async {
    this.text = text;
    paths = imagePaths;
  }
}

class _GalleryFake implements GallerySaver {
  List<String> saved = <String>[];

  @override
  Future<void> saveImages(List<String> paths) async {
    saved = paths;
    for (final String path in paths) {
      // No file system assertion is needed for the in-memory flow.
      if (path.isEmpty) {
        throw StateError('empty path');
      }
    }
  }
}

class _BatteryFake implements BatteryCandidateRecognizer {
  @override
  Future<List<BatteryItem>> recognizeBatteryCandidates(String imagePath) async {
    return const <BatteryItem>[
      BatteryItem(name: '充电宝', quantity: 1),
    ];
  }
}

void main() {
  late TaskDao dao;
  late _ReminderFake reminder;
  late _VisionFake vision;
  late _PhotoFake photos;
  late _ClipboardFake clipboard;
  late _ShareFake share;
  late _GalleryFake gallery;
  late _BatteryFake battery;
  late TaskViewModel vm;

  setUp(() async {
    ffi.sqfliteFfiInit();
    dao = TaskDao(
      databaseFactory: ffi.databaseFactoryFfi,
      databasePath: ffi.inMemoryDatabasePath,
    );
    reminder = _ReminderFake();
    vision = _VisionFake();
    photos = _PhotoFake();
    clipboard = _ClipboardFake();
    share = _ShareFake();
    gallery = _GalleryFake();
    battery = _BatteryFake();
    vm = TaskViewModel(
      taskDao: dao,
      visionApi: vision,
      reminderService: reminder,
      photoStorage: photos,
      clipboardWriter: clipboard,
      shareGateway: share,
      gallerySaver: gallery,
      batteryRecognizer: battery,
    );
    await vm.initialize();
  });

  tearDown(() async => dao.close());

  test('new task starts with empty gate and reminder default off', () {
    expect(vm.task!.fields.gate, '');
    expect(vm.arrivalReminderEnabled, isFalse);
  });

  test('arrival writes exact clipboard and gate/type changes overwrite it', () async {
    await vm.recordNotification(at: DateTime(2026, 12, 19, 5, 58));
    await vm.setGate('562');
    final String arrival = await vm.recordArrival(
      at: DateTime(2026, 12, 19, 6, 1),
    );
    expect(
      clipboard.values.last,
      '2026年12月19日0558时接调度通知，前往562登机口进行溢出行李安检，0601时到达现场。',
    );
    expect(arrival, contains('已自动复制到剪贴板'));
    expect(reminder.scheduled, 0);

    await vm.setGate('562A');
    expect(
      clipboard.values.last,
      contains('前往562A登机口进行溢出行李安检'),
    );
    await vm.setTaskType('登机口行李延伸服务');
    expect(
      clipboard.values.last,
      contains('登机口行李延伸服务'),
    );
  });

  test('reminder schedules only after user enables it', () async {
    await vm.setReminderEnabled(true);
    await vm.recordNotification(at: DateTime(2026, 12, 19, 5, 58));
    await vm.recordArrival(at: DateTime(2026, 12, 19, 6, 1));
    expect(reminder.scheduled, 1);
  });

  test('withdrawal defaults to minus two minutes and both times are editable', () async {
    final Task task = vm.task!;
    await vm.recordNotification(at: DateTime(2026, 12, 16, 20, 5));
    await vm.recordArrival(at: DateTime(2026, 12, 16, 20, 10));
    await vm.setStartCheckTime(DateTime(2000, 1, 1, 20, 12));
    await vm.recordWithdrawal(at: DateTime(2026, 12, 16, 20, 44));
    expect(formatHHmm(vm.task!.withdrawAtMillis!), '2044');
    expect(formatHHmm(vm.task!.checkCompleteTime!), '2042');

    await vm.setCheckCompleteTime(DateTime(2000, 1, 1, 20, 41));
    await vm.setWithdrawalTime(DateTime(2000, 1, 1, 20, 45));
    expect(formatHHmm(vm.task!.checkCompleteTime!), '2041');
    expect(formatHHmm(vm.task!.withdrawAtMillis!), '2045');
    expect(task.id, vm.task!.id);
  });

  test('earlier arrival and withdrawal times roll to next day', () async {
    await vm.recordNotification(at: DateTime(2026, 12, 19, 23, 58));
    await vm.setArrivalTime(DateTime(2000, 1, 1, 0, 1));
    final DateTime arrival = DateTime.fromMillisecondsSinceEpoch(
      vm.task!.arriveTime!,
    );
    expect(arrival, DateTime(2026, 12, 20, 0, 1));

    final Task crossDay = Task.create().copyWith(
      notifyTime: DateTime(2026, 12, 19, 23, 50).millisecondsSinceEpoch,
      arriveTime: DateTime(2026, 12, 20, 0, 1).millisecondsSinceEpoch,
      startCheckTime: DateTime(2026, 12, 20, 0, 5).millisecondsSinceEpoch,
    );
    await dao.upsert(crossDay);
    await vm.selectTask(crossDay.id);
    await vm.setWithdrawalTime(DateTime(2000, 1, 1, 0, 20));
    expect(
      DateTime.fromMillisecondsSinceEpoch(vm.task!.leaveTime!),
      DateTime(2026, 12, 20, 0, 20),
    );
    expect(vm.task!.businessDate, DateTime(2026, 12, 19, 23, 50));
  });

  test('manual time and key field changes create audit logs', () async {
    await vm.recordNotification(at: DateTime(2026, 12, 19, 8, 0));
    await vm.setArrivalTime(DateTime(2000, 1, 1, 8, 2));
    await vm.setGate('568A');
    await vm.setTaskType('登机口行李延伸服务');
    await vm.applyFields(
      vm.task!.fields.copyWith(
        flightNo: 'cz3561',
        aircraftNo: 'b32ge',
        baggageCount: 7,
        securityStaff: const <String>['黄冠智', '王旭'],
        carrierRep: '邱婷',
      ),
    );

    final Iterable<String> fields = vm.taskAuditLogs.map(
      (AuditLog log) => log.fieldName,
    );
    expect(fields, containsAll(<String>['到场时间', '机位', '任务类型', '件数']));
    expect(vm.task!.fields.flightNo, 'CZ3561');
    expect(vm.task!.fields.aircraftNo, 'B-32GE');
  });

  test('manual sign fields are tracked and recognition can preserve or overwrite them', () async {
    await vm.applyFields(
      vm.task!.fields.copyWith(
        flightNo: 'CZ3561',
        aircraftNo: 'B-32GE',
        gate: '568A',
        baggageCount: 7,
        securityStaff: const <String>['黄冠智'],
      ),
    );
    expect(
      vm.task!.manualRecognizedFields,
      containsAll(<String>['flightNo', 'aircraftNo', 'gate', 'baggageCount']),
    );

    vision.result = VisionRecognitionResult.recognized(
      const TaskFields(
        airline: '深圳航空',
        flightDate: '2026.12.23',
        flightNo: 'ZH9521',
        aircraftNo: 'B-5778',
        gate: '544',
        baggageCount: 2,
        staffCount: 2,
        securityStaff: <String>['楚浩天'],
        carrierRep: '刘康林',
      ),
    );
    await vm.pickSignPhoto(
      ImageSource.camera,
      mergeMode: RecognitionMergeMode.preserveManual,
    );
    expect(vm.task!.flightNo, 'CZ3561');
    expect(vm.task!.aircraftNo, 'B-32GE');
    expect(vm.task!.gate, '568A');
    expect(vm.task!.baggageCount, 7);
    expect(vm.task!.flightDate, '2026.12.23');
    expect(vm.task!.staffCount, 2);
    expect(vm.task!.carrierRep, '刘康林');

    await vm.pickSignPhoto(
      ImageSource.camera,
      mergeMode: RecognitionMergeMode.overwriteManual,
    );
    expect(vm.task!.flightNo, 'ZH9521');
    expect(vm.task!.aircraftNo, 'B-5778');
    expect(vm.task!.gate, '544');
    expect(vm.task!.baggageCount, 2);
    expect(vm.task!.manualRecognizedFields, isEmpty);
  });

  test('recognized blank counts stay null instead of zero', () async {
    vision.result = VisionRecognitionResult.recognized(
      const TaskFields(
        airline: '深圳航空',
        flightDate: '2026.12.19',
        flightNo: 'ZH9521',
        aircraftNo: 'B-5778',
        gate: '544',
        baggageCount: null,
        staffCount: null,
        securityStaff: <String>['黄冠智', '楚浩天'],
        carrierRep: '刘康林',
      ),
    );
    await vm.pickSignPhoto(ImageSource.camera);
    expect(vm.task!.baggageCount, isNull);
    expect(vm.task!.staffCount, isNull);
    expect(vm.task!.fields.securityStaff, <String>['黄冠智', '楚浩天']);
    expect(vm.task!.fields.groundStaff, '');
  });

  test('battery candidates require confirmation before changing result', () async {
    await vm.pickBatteryPhoto(ImageSource.camera);
    expect(vm.batteryCandidates.single.name, '充电宝');
    expect(vm.task!.checkResult, TaskFields.defaultCheckResult);

    await vm.confirmBatteryCandidates(vm.batteryCandidates);
    expect(vm.task!.checkResult, '检查出1个充电宝已让旅客随身携带');
    expect(vm.task!.batteryItems.single.name, '充电宝');
  });

  test('group share copies ledger, preserves photo order, fallback saves gallery', () async {
    await vm.pickLuggagePhoto(ImageSource.camera);
    await vm.pickBatteryPhoto(ImageSource.camera);
    await vm.pickSignPhoto(ImageSource.camera);
    final GroupShareSelection selection = await vm.prepareGroupShare();

    expect(
      selection.photos.map((TaskPhoto p) => p.kind),
      <PhotoKind>[PhotoKind.sign, PhotoKind.luggage, PhotoKind.battery],
    );
    expect(clipboard.values.last, selection.text);

    await vm.saveImagesToGalleryAndCopyLedger(
      selection: selection,
      paths: selection.photos.map((TaskPhoto p) => p.path).toList(),
    );
    expect(gallery.saved.length, 3);
    expect(clipboard.values.last, selection.text);

    await vm.markSentToGroup(true);
    expect(vm.task!.sentToGroup, isTrue);
    await vm.markSentToGroup(false);
    expect(vm.task!.sentToGroup, isFalse);
  });

  test('reset clears data/photos but keeps audit logs; delete removes task', () async {
    await vm.recordNotification(at: DateTime(2026, 12, 19, 8, 0));
    await vm.setGate('562');
    await vm.pickSignPhoto(ImageSource.camera);
    final String id = vm.task!.id;
    expect(vm.taskAuditLogs, isNotEmpty);

    await vm.resetTask();
    expect(vm.task!.id, id);
    expect(vm.task!.notifyTime, isNull);
    expect(vm.task!.gate, '');
    expect(vm.taskPhotos, isEmpty);
    expect(vm.taskAuditLogs, isNotEmpty);

    await vm.deleteTask(id);
    expect(vm.tasks.where((Task task) => task.id == id), isEmpty);
    expect(await dao.getAuditLogs(id), isEmpty);
  });

  test('clear photos marks cleaned and permission failure is explicit', () async {
    await vm.pickSignPhoto(ImageSource.camera);
    await vm.clearPhotos();
    expect(vm.task!.photosCleared, isTrue);
    expect(vm.taskPhotos, isEmpty);

    photos.error = Exception('permission denied');
    await expectLater(
      vm.pickLuggagePhoto(ImageSource.camera),
      throwsA(
        isA<TaskOperationException>().having(
          (TaskOperationException e) => e.message,
          'message',
          contains('系统设置'),
        ),
      ),
    );
    expect(
      vm.diagnosticLogs.any(
        (DiagnosticLog log) => log.category == 'permission',
      ),
      isTrue,
    );
  });

  test('multi-task list keeps active first and completed card retains level', () async {
    final Task done = Task.create().copyWith(
      notifyTime: DateTime.now().millisecondsSinceEpoch,
      arriveTime: DateTime.now().millisecondsSinceEpoch,
      startCheckTime: DateTime.now().millisecondsSinceEpoch,
      leaveTime: DateTime.now().millisecondsSinceEpoch,
      checkCompleteTime: DateTime.now().millisecondsSinceEpoch,
      growthLevel: 4,
    );
    await dao.upsert(done);
    await vm.search('');
    expect(vm.tasks.first.isWithdrawn, isFalse);
    expect(vm.growthLevelFor(done), 4);
  });

  test('large local storage triggers cleanup hint threshold', () {
    expect(
      vm.shouldPromptStorageCleanup(
        TaskViewModel.storageCleanupPromptBytes - 1,
      ),
      isFalse,
    );
    expect(
      vm.shouldPromptStorageCleanup(
        TaskViewModel.storageCleanupPromptBytes,
      ),
      isTrue,
    );
  });
}
