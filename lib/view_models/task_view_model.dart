import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import '../db/task_dao.dart';
import '../models/gate_selection.dart';
import '../models/task.dart';
import '../services/clipboard_service.dart';
import '../services/gate_preference_service.dart';
import '../services/ledger_builder.dart';
import '../services/photo_storage.dart';
import '../services/reminder_service.dart';
import '../services/vision_api.dart';

class TaskOperationException implements Exception {
  const TaskOperationException(this.message);

  final String message;

  @override
  String toString() => message;
}

class TaskViewModel extends ChangeNotifier {
  TaskViewModel({
    required this.taskDao,
    required this.visionApi,
    required this.reminderService,
    required this.photoStorage,
    this.photoAcquisitionTimeout = const Duration(seconds: 30),
    this.clipboardWriter = const SystemClipboardWriter(),
    this.gatePreferences = const NoopGatePreferenceStore(),
  });

  final TaskDao taskDao;
  final VisionApi visionApi;
  final ReminderService reminderService;
  final PhotoStorage photoStorage;
  final Duration photoAcquisitionTimeout;
  final ClipboardWriter clipboardWriter;
  final GatePreferenceStore gatePreferences;

  LedgerTask? _task;
  List<LedgerTask> _history = const <LedgerTask>[];
  bool _initializing = true;
  bool _pickingPhoto = false;
  bool _recognizing = false;
  String? _lastError;

  LedgerTask? get task => _task;
  List<LedgerTask> get history => _history;
  bool get initializing => _initializing;
  bool get pickingPhoto => _pickingPhoto;
  bool get recognizing => _recognizing;
  String? get lastError => _lastError;

  Future<void> initialize() async {
    _initializing = true;
    notifyListeners();
    try {
      LedgerTask? active = await taskDao.getLatestTask();
      if (active == null) {
        active = LedgerTask.create();
        final String? savedGate = _normalizedSavedGate(
          await gatePreferences.loadGate(),
        );
        if (savedGate != null) {
          active = active.copyWith(gate: savedGate);
        }
      }
      _task = active;
      await taskDao.upsert(active);
      _history = await taskDao.getAllTasks();
      _lastError = null;
    } catch (error) {
      _lastError = '本地台账数据加载失败：$error';
      _task ??= LedgerTask.create();
    } finally {
      _initializing = false;
      notifyListeners();
    }
  }

  Future<String> recordNotification({DateTime? at}) async {
    final LedgerTask current = _requireTask();
    if (current.arrivedAtMillis != null) {
      throw const TaskOperationException('已记录到岗时间，不能重新覆盖通知时间');
    }
    final int now = (at ?? DateTime.now()).millisecondsSinceEpoch;
    await _replace(
      current.copyWith(
        notifiedAtMillis: now,
        arrivedAtMillis: null,
        startCheckAtMillis: null,
        withdrawAtMillis: null,
        checkCompleteAtMillis: null,
      ),
    );
    return '已记录通知时间 ${formatHHmm(now)}';
  }

  Future<String> recordArrival({DateTime? at}) async {
    final LedgerTask current = _requireTask();
    final int? notified = current.notifiedAtMillis;
    if (notified == null) {
      throw const TaskOperationException('请先记录通知时间');
    }
    final int now = (at ?? DateTime.now()).millisecondsSinceEpoch;
    if (now < notified) {
      throw const TaskOperationException('到岗时间不能早于通知时间');
    }
    final int prefillStart = now + const Duration(minutes: 2).inMilliseconds;
    await _replace(
      current.copyWith(
        arrivedAtMillis: now,
        startCheckAtMillis: prefillStart,
        withdrawAtMillis: null,
        checkCompleteAtMillis: null,
      ),
    );
    final bool copied = await _writeArrivalSentence();

    String reminderMessage = '已安排 2 分钟后提醒';
    try {
      await reminderService.scheduleArrivalReminder(now);
    } catch (_) {
      reminderMessage = '本地提醒未能设置，请自行留意开始检查时间';
    }
    final String copyMessage = copied ? '已自动复制到剪贴板' : '自动复制失败，请手动复制短句';
    return '已记录到岗时间 ${formatHHmm(now)}，开始检查预填 ${formatHHmm(prefillStart)}；$reminderMessage；$copyMessage';
  }

  Future<String> setStartCheck(DateTime selected) async {
    final LedgerTask current = _requireTask();
    final int? arrived = current.arrivedAtMillis;
    if (arrived == null) {
      throw const TaskOperationException('请先记录到岗时间');
    }
    if (current.isWithdrawn) {
      throw const TaskOperationException('已撤岗，不能再修改开始检查时间');
    }

    final DateTime arrival = DateTime.fromMillisecondsSinceEpoch(arrived);
    final DateTime value = DateTime(
      arrival.year,
      arrival.month,
      arrival.day,
      selected.hour,
      selected.minute,
    );
    final int millis = value.millisecondsSinceEpoch;
    if (millis < arrived) {
      throw const TaskOperationException('开始检查时间不能早于到岗时间');
    }
    await _replace(current.copyWith(startCheckAtMillis: millis));
    return '开始检查时间已更新为 ${formatHHmm(millis)}';
  }

  Future<String> setGate(String value) async {
    final String gate = value.trim();
    final GateSelection? parsed = GateSelection.tryParse(gate);
    if (parsed == null) {
      throw const TaskOperationException(
        '机位范围须为 500–599，字母后缀仅支持无、A、B',
      );
    }
    final String normalized = parsed.value;
    final LedgerTask current = _requireTask();
    final LedgerTask updated = current.copyWith(gate: normalized);
    await _replace(updated);
    await gatePreferences.saveGate(normalized);
    if (updated.arrivedAtMillis != null) {
      final bool copied = await _writeArrivalSentence(updated);
      return copied ? '短句已更新并复制' : '机位已更新，自动复制失败，请手动复制';
    }
    return '机位已更新为 $normalized';
  }

  Future<String> setTaskType(String value) async {
    final String taskType = value.trim().isEmpty ? TaskFields.defaultTaskType : value.trim();
    final LedgerTask current = _requireTask();
    final LedgerTask updated = current.copyWith(taskType: taskType);
    await _replace(updated);
    if (updated.arrivedAtMillis != null) {
      final bool copied = await _writeArrivalSentence(updated);
      return copied ? '短句已更新并复制' : '任务类型已更新，自动复制失败，请手动复制';
    }
    return '任务类型已更新为 $taskType';
  }

  Future<String> copyArrivalSentence() async {
    final bool copied = await _writeArrivalSentence();
    if (!copied) {
      throw const TaskOperationException('复制失败，请检查系统剪贴板权限');
    }
    return '已复制到剪贴板';
  }

  String arrivalSentence() {
    return LedgerBuilder.buildArrivalSentence(_requireTask());
  }

  Future<bool> _writeArrivalSentence([LedgerTask? value]) async {
    try {
      final String sentence = LedgerBuilder.buildArrivalSentence(
        value ?? _requireTask(),
      );
      await clipboardWriter.writeText(sentence);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<String> recordWithdrawal({DateTime? at}) async {
    final LedgerTask current = _requireTask();
    final int? start = current.startCheckAtMillis;
    if (start == null) {
      throw const TaskOperationException('请先记录开始检查时间');
    }
    final int now = (at ?? DateTime.now()).millisecondsSinceEpoch;
    const int twoMinutes = 2 * 60 * 1000;
    final int checkComplete = now - twoMinutes;
    if (checkComplete < start) {
      throw const TaskOperationException(
        '当前时间过早：撤岗前 2 分钟不能早于开始检查时间',
      );
    }
    await _replace(
      current.copyWith(
        withdrawAtMillis: now,
        checkCompleteAtMillis: checkComplete,
      ),
    );
    try {
      await reminderService.cancelArrivalReminder();
    } catch (_) {
      // Reminder cancellation failure must not block ledger closure.
    }
    return '已记录撤岗时间 ${formatHHmm(now)}，检查完毕时间自动计算为 ${formatHHmm(checkComplete)}';
  }

  Future<bool> pickPhotoAndRecognize(ImageSource source) async {
    final LedgerTask current = _requireTask();
    if (_pickingPhoto) {
      return false;
    }
    _pickingPhoto = true;
    notifyListeners();
    String? path;
    try {
      path = await photoStorage
          .pickAndPersist(source, taskId: current.id)
          .timeout(photoAcquisitionTimeout);
    } on TimeoutException {
      throw const TaskOperationException('获取照片超时，请重试或从相册选择');
    } catch (error) {
      throw TaskOperationException('获取或保存照片失败：$error');
    } finally {
      _pickingPhoto = false;
      notifyListeners();
    }
    if (path == null) {
      return false;
    }

    try {
      await taskDao.insertPhoto(taskId: current.id, path: path);
    } catch (error) {
      throw TaskOperationException('照片已保存到本地，但数据库记录失败：$error');
    }
    final LedgerTask latest = _requireTask();
    await _replace(
      latest.copyWith(
        photoPath: path,
        recognitionStatus: RecognitionStatus.pending,
        recognitionError: null,
      ),
    );
    await _runRecognition();
    return true;
  }

  Future<void> retryRecognition() async {
    final LedgerTask current = _requireTask();
    if (!current.hasPhoto) {
      throw const TaskOperationException('请先拍摄或选择签单照片');
    }
    await _runRecognition();
  }

  Future<void> _runRecognition() async {
    final LedgerTask before = _requireTask();
    final String? path = before.photoPath;
    if (path == null) {
      throw const TaskOperationException('本地签单照片不存在');
    }
    _recognizing = true;
    _task = before.copyWith(
      recognitionStatus: RecognitionStatus.recognizing,
      recognitionError: null,
    );
    await _saveCurrent();
    notifyListeners();

    try {
      final VisionRecognitionResult result = await visionApi.recognizeImage(
        path,
      );
      final LedgerTask latest = _requireTask();
      if (result.isRecognized) {
        _task = latest.copyWith(
          fields: result.fields,
          recognizedAtMillis: DateTime.now().millisecondsSinceEpoch,
          recognitionStatus: RecognitionStatus.recognized,
          recognitionError: null,
        );
      } else {
        _task = latest.copyWith(
          recognitionStatus: RecognitionStatus.pending,
          recognitionError: result.message ?? '签单识别待重试，可人工填写',
        );
      }
      await _saveCurrent();
    } catch (_) {
      final LedgerTask latest = _requireTask();
      _task = latest.copyWith(
        recognitionStatus: RecognitionStatus.pending,
        recognitionError: '签单识别待重试，可先人工填写',
      );
      await _saveCurrent();
    } finally {
      _recognizing = false;
      notifyListeners();
    }
  }

  Future<bool> applyFields(TaskFields fields) async {
    final LedgerTask current = _requireTask();
    final LedgerTask updated = current.copyWith(
      fields: fields,
      recognizedAtMillis: DateTime.now().millisecondsSinceEpoch,
      recognitionStatus: RecognitionStatus.recognized,
      recognitionError: null,
    );
    await _replace(updated);
    final GateSelection? parsedGate = GateSelection.tryParse(fields.gate);
    if (parsedGate != null) {
      try {
        await gatePreferences.saveGate(parsedGate.value);
      } catch (_) {
        // Preference failure must not discard the already-saved task fields.
      }
    }
    bool copied = false;
    if (updated.arrivedAtMillis != null) {
      copied = await _writeArrivalSentence(updated);
    }
    return copied;
  }

  Future<void> startNextTask() async {
    final LedgerTask current = _requireTask();
    if (!current.isWithdrawn) {
      throw const TaskOperationException('请先记录撤岗时间，再开始下一单');
    }
    LedgerTask next = LedgerTask.create();
    final String? savedGate = _normalizedSavedGate(
      await gatePreferences.loadGate(),
    );
    if (savedGate != null) {
      next = next.copyWith(gate: savedGate);
    }
    _task = next;
    await taskDao.upsert(next);
    _history = await taskDao.getAllTasks();
    notifyListeners();
  }

  Future<void> _replace(LedgerTask next) async {
    _task = next;
    _lastError = null;
    await taskDao.upsert(next);
    _history = await taskDao.getAllTasks();
    notifyListeners();
  }

  Future<void> _saveCurrent() async {
    final LedgerTask? current = _task;
    if (current == null) {
      return;
    }
    _lastError = null;
    await taskDao.upsert(current);
    _history = await taskDao.getAllTasks();
  }

  LedgerTask _requireTask() {
    final LedgerTask? value = _task;
    if (value == null) {
      throw const TaskOperationException('当前任务尚未加载');
    }
    return value;
  }

  String? _normalizedSavedGate(String? savedGate) {
    if (savedGate == null || savedGate.trim().isEmpty) {
      return null;
    }
    return GateSelection.tryParse(savedGate)?.value;
  }
}
