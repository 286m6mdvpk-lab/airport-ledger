import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:airport_ledger/db/task_dao.dart';
import 'package:airport_ledger/models/task.dart';
import 'package:airport_ledger/services/clipboard_service.dart';
import 'package:airport_ledger/services/gate_preference_service.dart';
import 'package:airport_ledger/services/ledger_builder.dart';
import 'package:airport_ledger/services/photo_storage.dart';
import 'package:airport_ledger/services/reminder_service.dart';
import 'package:airport_ledger/services/vision_api.dart';
import 'package:airport_ledger/view_models/task_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

class _ReminderFake extends ReminderService {
  int scheduledCount = 0;
  int cancelledCount = 0;

  @override
  Future<void> scheduleArrivalReminder(int arrivedAtMillis) async {
    scheduledCount += 1;
  }

  @override
  Future<void> cancelArrivalReminder() async {
    cancelledCount += 1;
  }
}

class _VisionFake extends VisionApi {
  _VisionFake({this.result, this.onRecognize});

  final VisionRecognitionResult? result;
  final void Function()? onRecognize;

  @override
  Future<VisionRecognitionResult> recognizeImage(String imagePath) async {
    onRecognize?.call();
    return result ?? VisionRecognitionResult.recognized(const TaskFields());
  }
}

class _PhotoStorageFake extends PhotoStorage {
  @override
  Future<String?> pickAndPersist(
    ImageSource source, {
    required String taskId,
  }) async {
    return '/local/$taskId.jpg';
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

class _FakeImagePicker extends ImagePicker {
  _FakeImagePicker(this.pickedFile);

  final XFile? pickedFile;

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    return pickedFile;
  }
}

class _BlockingVisionApi extends VisionApi {
  final Completer<void> started = Completer<void>();
  final Completer<VisionRecognitionResult> result = Completer<VisionRecognitionResult>();

  @override
  Future<VisionRecognitionResult> recognizeImage(String imagePath) {
    if (!started.isCompleted) {
      started.complete();
    }
    return result.future;
  }
}

class _ClipboardFake implements ClipboardWriter {
  String? text;

  @override
  Future<void> writeText(String value) async {
    text = value;
  }
}

class _GatePreferenceFake implements GatePreferenceStore {
  _GatePreferenceFake({this.gate});

  String? gate;
  int saveCount = 0;

  @override
  Future<String?> loadGate() async => gate;

  @override
  Future<void> saveGate(String value) async {
    gate = value;
    saveCount += 1;
  }
}

void main() {
  late TaskDao dao;
  late _ReminderFake reminder;

  TaskViewModel createViewModel({
    VisionApi? visionApi,
    PhotoStorage? photoStorage,
    Duration photoAcquisitionTimeout = const Duration(seconds: 30),
    ClipboardWriter? clipboardWriter,
    GatePreferenceStore? gatePreferences,
  }) {
    return TaskViewModel(
      taskDao: dao,
      visionApi: visionApi ?? _VisionFake(),
      reminderService: reminder,
      photoStorage: photoStorage ?? _PhotoStorageFake(),
      photoAcquisitionTimeout: photoAcquisitionTimeout,
      clipboardWriter: clipboardWriter ?? _ClipboardFake(),
      gatePreferences: gatePreferences ?? _GatePreferenceFake(),
    );
  }

  setUp(() {
    ffi.sqfliteFfiInit();
    dao = TaskDao(
      databaseFactory: ffi.databaseFactoryFfi,
      databasePath: ffi.inMemoryDatabasePath,
    );
    reminder = _ReminderFake();
  });

  tearDown(() async {
    await dao.close();
  });

  test('arrival pre-fills start check and schedules 2-minute reminder', () async {
    final TaskViewModel viewModel = createViewModel();
    await viewModel.initialize();
    expect(viewModel.task!.statusLabel, '待通知');

    await expectLater(
      viewModel.recordArrival(),
      throwsA(isA<TaskOperationException>()),
    );

    await viewModel.recordNotification();
    expect(viewModel.task!.statusLabel, '已接通知');
    await viewModel.recordArrival();

    final LedgerTask task = viewModel.task!;
    expect(task.statusLabel, '已到岗');
    expect(task.startCheckAtMillis, task.arrivedAtMillis! + 120000);
    expect(reminder.scheduledCount, 1);
  });

  test('arrival copies the exact short sentence to the local clipboard', () async {
    final _ClipboardFake clipboard = _ClipboardFake();
    final _GatePreferenceFake preferences = _GatePreferenceFake();
    final TaskViewModel viewModel = createViewModel(
      clipboardWriter: clipboard,
      gatePreferences: preferences,
    );
    await viewModel.initialize();
    await viewModel.recordNotification(
      at: DateTime(2026, 12, 17, 5, 58),
    );

    final String message = await viewModel.recordArrival(
      at: DateTime(2026, 12, 17, 6, 1),
    );

    expect(
      clipboard.text,
      '12月17日0558时接调度通知，前往562进行溢出行李安检，0601时到达现场。',
    );
    expect(message, contains('已自动复制到剪贴板'));
  });

  test('gate and task type changes refresh and recopy the arrival sentence', () async {
    final _ClipboardFake clipboard = _ClipboardFake();
    final _GatePreferenceFake preferences = _GatePreferenceFake();
    final TaskViewModel viewModel = createViewModel(
      clipboardWriter: clipboard,
      gatePreferences: preferences,
    );
    await viewModel.initialize();
    await viewModel.recordNotification(
      at: DateTime(2026, 12, 17, 5, 58),
    );
    await viewModel.recordArrival(
      at: DateTime(2026, 12, 17, 6, 1),
    );

    final String gateMessage = await viewModel.setGate('562A');
    expect(gateMessage, '短句已更新并复制');
    expect(
      clipboard.text,
      '12月17日0558时接调度通知，前往562A进行溢出行李安检，0601时到达现场。',
    );
    expect(preferences.gate, '562A');

    final String typeMessage = await viewModel.setTaskType('登机口行李延伸服务');
    expect(typeMessage, '短句已更新并复制');
    expect(
      clipboard.text,
      '12月17日0558时接调度通知，前往562A进行登机口行李延伸服务，0601时到达现场。',
    );
  });

  test('rejects a gate outside the supported selector format', () async {
    final TaskViewModel viewModel = createViewModel();
    await viewModel.initialize();

    await expectLater(
      viewModel.setGate('562C'),
      throwsA(
        isA<TaskOperationException>().having(
          (TaskOperationException error) => error.message,
          'message',
          contains('500–599'),
        ),
      ),
    );
    expect(viewModel.task!.fields.gate, '562');
  });

  test('new task restores the last selected gate', () async {
    final _GatePreferenceFake preferences = _GatePreferenceFake(gate: '547B');
    final TaskViewModel viewModel = createViewModel(
      gatePreferences: preferences,
    );

    await viewModel.initialize();

    expect(viewModel.task!.fields.gate, '547B');
  });

  test('withdrawal calculates check-complete time as withdrawal minus two minutes', () async {
    final LedgerTask ready = LedgerTask.create().copyWith(
      notifiedAtMillis: DateTime(2026, 12, 16, 20, 5).millisecondsSinceEpoch,
      arrivedAtMillis: DateTime(2026, 12, 16, 20, 10).millisecondsSinceEpoch,
      startCheckAtMillis: DateTime(2026, 12, 16, 20, 12).millisecondsSinceEpoch,
    );
    await dao.upsert(ready);
    final TaskViewModel viewModel = createViewModel();
    await viewModel.initialize();

    await viewModel.recordWithdrawal(
      at: DateTime(2026, 12, 16, 20, 44),
    );

    final LedgerTask task = viewModel.task!;
    expect(task.statusLabel, '已撤岗');
    expect(formatHHmm(task.withdrawAtMillis!), '2044');
    expect(formatHHmm(task.checkCompleteAtMillis!), '2042');
    expect(reminder.cancelledCount, 1);
  });

  test('failed vision recognition is saved as pending without losing photo path', () async {
    RecognitionStatus? statusWhenRecognitionStarted;
    String? photosJsonWhenRecognitionStarted;
    final List<RecognitionStatus> observedStatuses = <RecognitionStatus>[];
    late final TaskViewModel viewModel;
    viewModel = createViewModel(
      visionApi: _VisionFake(
        result: VisionRecognitionResult.pending('当前无网络，照片已保存在本地'),
        onRecognize: () {
          statusWhenRecognitionStarted = viewModel.task!.recognitionStatus;
          photosJsonWhenRecognitionStarted = viewModel.task!.photosJson;
        },
      ),
    );
    await viewModel.initialize();
    viewModel.addListener(() {
      observedStatuses.add(viewModel.task!.recognitionStatus);
    });

    await viewModel.pickPhotoAndRecognize(ImageSource.camera);

    final LedgerTask task = viewModel.task!;
    expect(task.photoPath, endsWith('.jpg'));
    expect(task.photosJson, contains('/local/'));
    expect(task.recognitionStatus, RecognitionStatus.pending);
    expect(task.recognitionError, contains('照片已保存在本地'));
    expect(
      observedStatuses,
      containsAllInOrder(<RecognitionStatus>[
        RecognitionStatus.pending,
        RecognitionStatus.recognizing,
        RecognitionStatus.pending,
      ]),
    );
    expect(statusWhenRecognitionStarted, RecognitionStatus.recognizing);
    expect(photosJsonWhenRecognitionStarted, contains('/local/'));
  });

  test('hanging photo picker times out and clears picking state', () async {
    final TaskViewModel viewModel = createViewModel(
      photoStorage: _HangingPhotoStorage(),
      photoAcquisitionTimeout: const Duration(milliseconds: 20),
    );
    await viewModel.initialize();

    await expectLater(
      viewModel.pickPhotoAndRecognize(ImageSource.camera),
      throwsA(
        isA<TaskOperationException>().having(
          (TaskOperationException error) => error.message,
          'message',
          contains('获取照片超时'),
        ),
      ),
    );

    expect(viewModel.pickingPhoto, isFalse);
    expect(viewModel.recognizing, isFalse);
  });

  test('recognition does not block withdrawal and cannot overwrite leave times', () async {
    final _BlockingVisionApi vision = _BlockingVisionApi();
    final TaskViewModel viewModel = createViewModel(visionApi: vision);
    await viewModel.initialize();
    await viewModel.recordNotification(
      at: DateTime(2026, 12, 16, 20, 5),
    );
    await viewModel.recordArrival(
      at: DateTime(2026, 12, 16, 20, 10),
    );

    final Future<bool> recognition = viewModel.pickPhotoAndRecognize(
      ImageSource.camera,
    );
    await vision.started.future.timeout(const Duration(seconds: 1));
    expect(viewModel.recognizing, isTrue);

    await viewModel.recordWithdrawal(
      at: DateTime(2026, 12, 16, 20, 44),
    );
    expect(formatHHmm(viewModel.task!.withdrawAtMillis!), '2044');
    expect(formatHHmm(viewModel.task!.checkCompleteAtMillis!), '2042');

    vision.result.complete(
      VisionRecognitionResult.pending('视觉识别超时 8 秒'),
    );
    await recognition;

    final LedgerTask task = viewModel.task!;
    expect(formatHHmm(task.withdrawAtMillis!), '2044');
    expect(formatHHmm(task.checkCompleteAtMillis!), '2042');
    expect(task.recognitionStatus, RecognitionStatus.pending);
    expect(task.photoPath, isNotNull);
  });

  test('offline flow saves photo locally, completes times and builds exact ledger', () async {
    final Directory directory = await Directory.systemTemp.createTemp(
      'airport_ledger_offline_',
    );
    addTearDown(() => directory.delete(recursive: true));
    final Directory documents = Directory(p.join(directory.path, 'documents'));
    final File sourceFile = File(p.join(directory.path, 'source.jpg'));
    final img.Image sourceImage = img.Image(width: 80, height: 60);
    img.fill(sourceImage, color: img.ColorRgb8(215, 225, 235));
    await sourceFile.writeAsBytes(img.encodeJpg(sourceImage));
    final PhotoStorage storage = PhotoStorage(
      picker: _FakeImagePicker(XFile(sourceFile.path)),
      documentsDirectoryProvider: () async => documents,
    );
    final TaskViewModel viewModel = createViewModel(
      photoStorage: storage,
      visionApi: _VisionFake(
        result: VisionRecognitionResult.pending('当前无网络，照片已保存在本地'),
      ),
    );
    await viewModel.initialize();
    await viewModel.recordNotification(
      at: DateTime(2026, 12, 16, 20, 5),
    );
    await viewModel.recordArrival(
      at: DateTime(2026, 12, 16, 20, 10),
    );

    final bool picked = await viewModel.pickPhotoAndRecognize(
      ImageSource.gallery,
    );
    expect(picked, isTrue);
    final String photoPath = viewModel.task!.photoPath!;
    expect(await File(photoPath).exists(), isTrue);
    final List<dynamic> photos = jsonDecode(viewModel.task!.photosJson) as List<dynamic>;
    expect(photos, contains(photoPath));
    expect(viewModel.task!.recognitionStatus, RecognitionStatus.pending);

    await viewModel.applyFields(
      const TaskFields(
        gate: 'A12',
        baggageCount: 3,
        securityStaff: <String>['张三', '李四'],
        groundStaff: '某地服',
        flightNo: 'CZ1234',
        aircraftNo: 'B-1234',
        carrierRep: '南方航空',
      ),
    );
    await viewModel.recordWithdrawal(
      at: DateTime(2026, 12, 16, 20, 44),
    );

    final LedgerTask task = viewModel.task!;
    expect(formatHHmm(task.withdrawAtMillis!), '2044');
    expect(formatHHmm(task.checkCompleteAtMillis!), '2042');
    expect(
      LedgerBuilder.build(task),
      '12月16日2005时接调度通知，前往A12进行溢出行李安检，'
      '2010时到达现场。2012时开始检查，共检查开箱3件，'
      '未检查出锂电池设备（含锂电池设备），2042时开箱检查完毕，'
      '2044时撤岗\n'
      '检查人：张三、李四\n'
      '航班号：CZ1234\n'
      '机号：B-1234\n'
      '承运方：南方航空\n'
      '服务方工作人员：张三、李四、某地服',
    );
  });

  test('app initialization restores latest saved task fields and photo', () async {
    final LedgerTask saved = LedgerTask.create().copyWith(
      notifiedAtMillis: 1000,
      arrivedAtMillis: 2000,
      startCheckAtMillis: 3000,
      photoPath: '/local/restart.jpg',
      fields: const TaskFields(
        gate: 'B08',
        baggageCount: 5,
        securityStaff: <String>['王五'],
      ),
      recognitionStatus: RecognitionStatus.pending,
    );
    await dao.upsert(saved);

    final TaskViewModel restored = createViewModel();
    await restored.initialize();

    expect(restored.task!.id, saved.id);
    expect(restored.task!.notifiedAtMillis, 1000);
    expect(restored.task!.photoPath, '/local/restart.jpg');
    expect(restored.task!.fields.gate, 'B08');
    expect(restored.task!.fields.baggageCount, 5);
    expect(restored.task!.recognitionStatus, RecognitionStatus.pending);
  });
}
