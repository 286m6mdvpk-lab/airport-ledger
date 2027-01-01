import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import '../db/task_dao.dart';
import '../models/gate_selection.dart';
import '../models/task.dart';
import '../repositories/task_repository.dart';
import '../services/account_service.dart';
import '../services/battery_recognition_service.dart';
import '../services/clipboard_service.dart';
import '../services/gallery_saver_service.dart';
import '../services/group_share_service.dart';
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

class TodayStats {
  const TodayStats({
    required this.total,
    required this.inProgress,
    required this.completed,
  });

  final int total;
  final int inProgress;
  final int completed;
}

class GroupShareSelection {
  const GroupShareSelection({
    required this.task,
    required this.text,
    required this.photos,
    this.clipboardCopied = true,
  });

  final Task task;
  final String text;
  final List<TaskPhoto> photos;
  final bool clipboardCopied;
}

class TaskViewModel extends ChangeNotifier {
  TaskViewModel({
    required TaskDao taskDao,
    required this.visionApi,
    required this.reminderService,
    required this.photoStorage,
    this.photoAcquisitionTimeout = const Duration(seconds: 30),
    this.clipboardWriter = const SystemClipboardWriter(),
    GroupShareGateway? shareGateway,
    GallerySaver? gallerySaver,
    BatteryCandidateRecognizer? batteryRecognizer,
    TaskRepository? repository,
    this.accountService,
  }) : _repository = repository ?? TaskRepository(taskDao),
       shareGateway = shareGateway ?? const SystemGroupShareGateway(),
       gallerySaver = gallerySaver ?? const GalGallerySaver(),
       batteryRecognizer =
           batteryRecognizer ??
           (visionApi is BatteryCandidateRecognizer
               ? visionApi as BatteryCandidateRecognizer
               : null);

  static const String reminderSettingKey = 'arrival_reminder_enabled';
  static const int pageSize = 20;
  static const int storageCleanupPromptBytes = 200 * 1024 * 1024;

  final VisionApi visionApi;
  final ReminderService reminderService;
  final PhotoStorage photoStorage;
  final Duration photoAcquisitionTimeout;
  final ClipboardWriter clipboardWriter;
  final GroupShareGateway shareGateway;
  final GallerySaver gallerySaver;
  final BatteryCandidateRecognizer? batteryRecognizer;
  final TaskRepository _repository;
  final AccountService? accountService;

  List<Task> _tasks = const <Task>[];
  List<Task> _statsTasks = const <Task>[];
  Task? _task;
  List<TaskPhoto> _taskPhotos = const <TaskPhoto>[];
  List<AuditLog> _taskAuditLogs = const <AuditLog>[];
  List<DiagnosticLog> _diagnosticLogs = const <DiagnosticLog>[];
  List<BatteryItem> _batteryCandidates = const <BatteryItem>[];
  int _loadedPages = 1;
  bool _hasMore = false;
  bool _initializing = true;
  bool _pickingPhoto = false;
  bool _recognizing = false;
  bool _loadingMore = false;
  bool _arrivalReminderEnabled = false;
  bool _clipboardAutoCopyFailed = false;
  String? _inPageReminderNotice;
  Timer? _inPageReminderTimer;
  String? _lastError;
  String _query = '';
  String? _statusFilter;

  List<Task> get tasks => List<Task>.unmodifiable(_tasks);
  List<Task> get allTasks => List<Task>.unmodifiable(_statsTasks);
  List<Task> get history => tasks;
  Task? get task => _task;
  List<TaskPhoto> get taskPhotos => List<TaskPhoto>.unmodifiable(_taskPhotos);
  List<AuditLog> get taskAuditLogs => List<AuditLog>.unmodifiable(_taskAuditLogs);
  List<DiagnosticLog> get diagnosticLogs => List<DiagnosticLog>.unmodifiable(_diagnosticLogs);
  List<BatteryItem> get batteryCandidates => List<BatteryItem>.unmodifiable(_batteryCandidates);
  bool get initializing => _initializing;
  bool get pickingPhoto => _pickingPhoto;
  bool get recognizing => _recognizing;
  bool get loadingMore => _loadingMore;
  bool get hasMore => _hasMore;
  bool get arrivalReminderEnabled => _arrivalReminderEnabled;
  bool get clipboardAutoCopyFailed => _clipboardAutoCopyFailed;
  String? get inPageReminderNotice => _inPageReminderNotice;
  String? get lastError => _lastError;
  String get query => _query;
  String? get statusFilter => _statusFilter;

  TodayStats get todayStats {
    final DateTime now = DateTime.now();
    final Iterable<Task> today = _statsTasks.where(
      (Task item) =>
          item.notifyTime != null &&
          _sameCalendarDay(
            DateTime.fromMillisecondsSinceEpoch(item.notifyTime!),
            now,
          ),
    );
    final int total = today.length;
    final int completed = today.where((Task item) => item.isWithdrawn).length;
    return TodayStats(
      total: total,
      inProgress: total - completed,
      completed: completed,
    );
  }

  Future<void> initialize() async {
    _initializing = true;
    notifyListeners();
    try {
      final String? reminderSetting = await _repository.loadSetting(
        reminderSettingKey,
      );
      _arrivalReminderEnabled = reminderSetting == 'true';
      await _reloadLists();
      if (_statsTasks.isEmpty) {
        final Task created = Task.create();
        await _repository.saveTask(created);
        await _reloadLists(selectId: created.id);
      } else {
        final Task selected = _task ?? _statsTasks.first;
        await selectTask(selected.id);
      }
      _diagnosticLogs = await _repository.loadDiagnosticLogs();
      _lastError = null;
    } catch (error) {
      _lastError = '本地台账数据加载失败：$error';
    } finally {
      _initializing = false;
      notifyListeners();
    }
  }

  void failInitialization(Object error) {
    _initializing = false;
    _lastError = error.toString();
    notifyListeners();
  }

  Future<void> search(String query, {String? status}) async {
    _query = query.trim();
    _statusFilter = status;
    _loadedPages = 1;
    await _reloadLists(selectId: _task?.id);
    notifyListeners();
  }

  Future<void> loadMore() async {
    if (_loadingMore || !_hasMore) {
      return;
    }
    _loadingMore = true;
    notifyListeners();
    try {
      _loadedPages += 1;
      await _reloadLists(selectId: _task?.id);
    } finally {
      _loadingMore = false;
      notifyListeners();
    }
  }

  Future<Task> createTask() async {
    final Task created = Task.create();
    await _repository.saveTask(created);
    _query = '';
    _statusFilter = null;
    _loadedPages = 1;
    await _reloadLists(selectId: created.id);
    await selectTask(created.id);
    notifyListeners();
    return created;
  }

  Future<void> selectTask(String id) async {
    final Task? selected = await _repository.getTask(id);
    if (selected == null) {
      throw const TaskOperationException('任务不存在或已删除');
    }
    _task = selected;
    _taskPhotos = await _repository.loadPhotos(id);
    _taskAuditLogs = await _repository.loadAuditLogs(id);
    _batteryCandidates = const <BatteryItem>[];
    notifyListeners();
  }

  Future<void> setReminderEnabled(bool enabled) async {
    _arrivalReminderEnabled = enabled;
    if (!enabled) {
      _inPageReminderTimer?.cancel();
      _inPageReminderTimer = null;
      _inPageReminderNotice = null;
    }
    await _repository.saveSetting(reminderSettingKey, enabled ? 'true' : 'false');
    notifyListeners();
  }

  void dismissInPageReminder() {
    if (_inPageReminderNotice == null) {
      return;
    }
    _inPageReminderNotice = null;
    notifyListeners();
  }

  Future<String> recordNotification({
    String? taskId,
    DateTime? at,
    bool audit = false,
  }) async {
    final Task current = await _resolveTask(taskId);
    final int now = (at ?? DateTime.now()).millisecondsSinceEpoch;
    final Task updated = current.copyWith(
      notifyTime: now,
      status: _deriveStatusForTask(
        notifyTime: now,
        arriveTime: current.arriveTime,
        startCheckTime: current.startCheckTime,
        leaveTime: current.leaveTime,
      ),
    );
    await _saveTask(updated, old: current, audit: audit, reason: '通知时间');
    return '已记录通知时间 ${formatHHmm(now)}';
  }

  Future<String> recordArrival({
    String? taskId,
    DateTime? at,
    bool audit = false,
  }) async {
    final Task current = await _resolveTask(taskId);
    if (current.notifyTime == null) {
      throw const TaskOperationException('请先记录通知时间');
    }
    int now = (at ?? DateTime.now()).millisecondsSinceEpoch;
    if (now < current.notifyTime!) {
      now = DateTime.fromMillisecondsSinceEpoch(
        now,
      ).add(const Duration(days: 1)).millisecondsSinceEpoch;
    }
    final int defaultStart = DateTime.fromMillisecondsSinceEpoch(now)
        .add(LedgerTimingRules.startCheckDelay)
        .millisecondsSinceEpoch;
    final int nextStart = current.startCheckManual
        ? _ensureNotBefore(
            current.startCheckTime ?? defaultStart,
            now,
          )
        : defaultStart;
    final Task updated = current.copyWith(
      arriveTime: now,
      startCheckTime: nextStart,
      status: '已到岗',
    );
    await _saveTask(updated, old: current, audit: audit, reason: '到场时间');

    final bool copied = await _writeArrivalSentence(updated);
    String reminderMessage = '到岗提醒未开启';
    if (_arrivalReminderEnabled) {
      try {
        await reminderService.scheduleArrivalReminder(now);
        reminderMessage = '已安排 2 分钟后提醒';
        if (reminderService.usesInPageFallback) {
          _scheduleInPageReminder(now);
        }
      } catch (error) {
        reminderMessage = '提醒设置失败，请在系统设置中检查通知权限';
        await _recordDiagnostic(
          taskId: updated.id,
          category: 'reminder',
          message: error.toString(),
        );
      }
    }
    final String copyMessage = copied ? '已自动复制到剪贴板' : '自动复制失败，请手动复制短句';
    return '已记录到场时间 ${formatHHmm(now)}，开始检查预填 '
        '${formatHHmm(nextStart)}；$reminderMessage；$copyMessage';
  }

  /// Friday-only fallback for a strong radio arrival phrase when no earlier
  /// notification task exists. Notification time stays empty for manual fill;
  /// no arrival sentence is copied until that required time exists.
  Future<String> recordArrivalWithoutNotification({
    String? taskId,
    DateTime? at,
    bool audit = true,
  }) async {
    final Task current = await _resolveTask(taskId);
    if (current.notifyTime != null) {
      return recordArrival(taskId: current.id, at: at, audit: audit);
    }
    final int now = (at ?? DateTime.now()).millisecondsSinceEpoch;
    final int defaultStart = DateTime.fromMillisecondsSinceEpoch(now)
        .add(LedgerTimingRules.startCheckDelay)
        .millisecondsSinceEpoch;
    final Task updated = current.copyWith(
      arriveTime: now,
      startCheckTime: defaultStart,
      status: '已到岗',
    );
    await _saveTask(updated, old: current, audit: audit, reason: '到场时间');
    return '已记录到场时间 ${formatHHmm(now)}，开始检查预填 '
        '${formatHHmm(defaultStart)}；未找到通知时间，请手动补录';
  }

  Future<String> recordWithdrawal({
    String? taskId,
    DateTime? at,
    bool audit = false,
  }) async {
    final Task current = await _resolveTask(taskId);
    final int? start = current.startCheckTime;
    if (start == null) {
      throw const TaskOperationException('请先记录到场时间');
    }
    int now = (at ?? DateTime.now()).millisecondsSinceEpoch;
    final int? notified = current.notifyTime;
    if (notified != null && now < notified) {
      now = DateTime.fromMillisecondsSinceEpoch(
        now,
      ).add(const Duration(days: 1)).millisecondsSinceEpoch;
    }
    final int defaultComplete = DateTime.fromMillisecondsSinceEpoch(now)
        .subtract(LedgerTimingRules.checkCompleteLead)
        .millisecondsSinceEpoch;
    if (defaultComplete < start) {
      throw const TaskOperationException(
        '当前时间过早：撤岗前提前量不能早于开始检查时间',
      );
    }
    final int nextComplete = current.checkCompleteManual
        ? _ensureNotBefore(current.checkCompleteTime ?? defaultComplete, start)
        : defaultComplete;
    final int level = (growthLevelFor(current, tasks: _statsTasks) + 1).clamp(
      1,
      4,
    );
    final Task updated = current.copyWith(
      leaveTime: now,
      endCheckTime: nextComplete,
      status: '已撤岗',
      growthLevel: level,
    );
    await _saveTask(updated, old: current, audit: audit, reason: '撤岗时间');
    try {
      await reminderService.cancelArrivalReminder();
    } catch (_) {
      // Reminder cancellation never blocks task closure.
    }
    _inPageReminderTimer?.cancel();
    _inPageReminderTimer = null;
    _inPageReminderNotice = null;
    return '已记录撤岗时间 ${formatHHmm(now)}，检查完毕时间自动计算为 '
        '${formatHHmm(nextComplete)}';
  }

  Future<String> setNotificationTime(DateTime selected) async {
    final Task current = _requireTask();
    final DateTime reference = DateTime.fromMillisecondsSinceEpoch(
      current.notifyTime ?? current.createdAt,
    );
    final DateTime value = _buildTime(reference, selected);
    final Task next = _normalizeTimeline(
      current.copyWith(
        notifyTime: value.millisecondsSinceEpoch,
        status: _deriveStatusForTask(
          notifyTime: value.millisecondsSinceEpoch,
          arriveTime: current.arriveTime,
          startCheckTime: current.startCheckTime,
          leaveTime: current.leaveTime,
        ),
      ),
    );
    await _saveTask(next, old: current, audit: true, reason: '通知时间');
    return '通知时间已更新为 ${formatHHmm(next.notifyTime!)}';
  }

  Future<String> setArrivalTime(DateTime selected) async {
    final Task current = _requireTask();
    final DateTime reference = DateTime.fromMillisecondsSinceEpoch(
      current.notifyTime ?? current.createdAt,
    );
    int value = _buildTime(reference, selected).millisecondsSinceEpoch;
    if (current.notifyTime != null && value < current.notifyTime!) {
      value = _plusOneDay(value);
    }
    int nextStart = current.startCheckManual
        ? current.startCheckTime ?? _plusDuration(value, LedgerTimingRules.startCheckDelay)
        : _plusDuration(value, LedgerTimingRules.startCheckDelay);
    if (nextStart < value) {
      nextStart = _plusOneDay(nextStart);
    }
    final Task next = _normalizeTimeline(
      current.copyWith(
        arriveTime: value,
        startCheckTime: nextStart,
        status: current.leaveTime == null ? '已到岗' : '已撤岗',
      ),
    );
    await _saveTask(next, old: current, audit: true, reason: '到场时间');
    if (current.hasPhoto) {
      await _writeArrivalSentence(next);
    }
    return '到场时间已更新为 ${formatHHmm(value)}';
  }

  Future<String> setStartCheckTime(DateTime selected) async {
    final Task current = _requireTask();
    final int? arrived = current.arriveTime;
    if (arrived == null) {
      throw const TaskOperationException('请先记录到场时间');
    }
    int value = _alignAfter(
      DateTime.fromMillisecondsSinceEpoch(arrived),
      selected,
      arrived,
    ).millisecondsSinceEpoch;
    final Task next = _normalizeTimeline(
      current.copyWith(
        startCheckTime: value,
        startCheckManual: true,
      ),
    );
    await _saveTask(next, old: current, audit: true, reason: '开始检查时间');
    return '开始检查时间已更新为 ${formatHHmm(value)}';
  }

  Future<String> setCheckCompleteTime(DateTime selected) async {
    final Task current = _requireTask();
    final int reference = current.leaveTime ?? current.startCheckTime ?? current.createdAt;
    int value = _alignAfter(
      DateTime.fromMillisecondsSinceEpoch(reference),
      selected,
      current.startCheckTime ?? 0,
    ).millisecondsSinceEpoch;
    final Task next = _normalizeTimeline(
      current.copyWith(
        endCheckTime: value,
        checkCompleteManual: true,
      ),
    );
    await _saveTask(next, old: current, audit: true, reason: '检查完毕时间');
    return '检查完毕时间已更新为 ${formatHHmm(value)}';
  }

  Future<String> setWithdrawalTime(DateTime selected) async {
    final Task current = _requireTask();
    final int reference = current.notifyTime ?? current.createdAt;
    int value = _alignAfter(
      DateTime.fromMillisecondsSinceEpoch(reference),
      selected,
      reference,
    ).millisecondsSinceEpoch;
    if (current.startCheckTime != null) {
      final int defaultComplete = DateTime.fromMillisecondsSinceEpoch(value)
          .subtract(LedgerTimingRules.checkCompleteLead)
          .millisecondsSinceEpoch;
      if (defaultComplete < current.startCheckTime!) {
        throw const TaskOperationException(
          '撤岗时间过早：检查完毕时间不能早于开始检查时间',
        );
      }
    }
    final int nextComplete = current.checkCompleteManual
        ? current.checkCompleteTime ?? _subtractDuration(value, LedgerTimingRules.checkCompleteLead)
        : _subtractDuration(value, LedgerTimingRules.checkCompleteLead);
    final Task next = _normalizeTimeline(
      current.copyWith(
        leaveTime: value,
        endCheckTime: nextComplete,
        status: '已撤岗',
        growthLevel: (growthLevelFor(current, tasks: _statsTasks) + 1).clamp(
          1,
          4,
        ),
      ),
    );
    await _saveTask(next, old: current, audit: true, reason: '撤岗时间');
    return '撤岗时间已更新为 ${formatHHmm(value)}';
  }

  /// Compatibility entry used by the original time picker.
  Future<String> setStartCheck(DateTime selected) => setStartCheckTime(selected);

  Future<String> setGate(String value) async {
    final String gate = value.trim();
    final GateSelection? parsed = GateSelection.tryParse(gate);
    if (parsed == null) {
      throw const TaskOperationException(
        '机位范围须为 500–599，字母后缀仅支持无、A、B',
      );
    }
    final Task current = _requireTask();
    final Task updated = current.copyWith(
      fields: current.fields.copyWith(gate: parsed.value),
      manualRecognizedFields: <String>{
        ...current.manualRecognizedFields,
        'gate',
      },
    );
    await _saveTask(updated, old: current, audit: true, reason: '机位');
    if (updated.arriveTime != null) {
      final bool copied = await _writeArrivalSentence(updated);
      return copied ? '短句已更新并复制' : '机位已更新，自动复制失败，请手动复制';
    }
    return '机位已更新为 ${parsed.value}';
  }

  Future<String> setGateForTask(String taskId, String value) async {
    final Task? previous = _task;
    await selectTask(taskId);
    final String message = await setGate(value);
    if (previous != null && previous.id != taskId) {
      _task = await _repository.getTask(previous.id);
    }
    return message;
  }

  Future<String> setTaskType(String value) async {
    final String taskType = value.trim().isEmpty ? TaskFields.defaultTaskType : value.trim();
    final Task current = _requireTask();
    final Task updated = current.copyWith(
      fields: current.fields.copyWith(taskType: taskType),
    );
    await _saveTask(updated, old: current, audit: true, reason: '任务类型');
    if (updated.arriveTime != null) {
      final bool copied = await _writeArrivalSentence(updated);
      return copied ? '短句已更新并复制' : '任务类型已更新，自动复制失败，请手动复制';
    }
    return '任务类型已更新为 $taskType';
  }

  Future<bool> applyFields(TaskFields value) async {
    final Task current = _requireTask();
    final TaskFields normalized = value.hasNoLuggage
        ? value.copyWith(
            boxNote: '',
            batteryItems: const <BatteryItem>[],
            checkResult: TaskFields.noLuggageCheckResult,
          )
        : value;
    final Task updated = current.copyWith(
      fields: normalized,
      startCheckTime: normalized.hasNoLuggage ? null : current.startCheckTime,
      checkCompleteTime: current.checkCompleteTime,
      recognitionStatus: RecognitionStatus.recognized,
      recognitionError: null,
      manualRecognizedFields: <String>{
        ...current.manualRecognizedFields,
        ...current.fields.changedRecognitionFields(normalized),
      },
    );
    await _saveTask(updated, old: current, audit: true, reason: '签单字段');
    bool copied = false;
    if (updated.arriveTime != null) {
      copied = await _writeArrivalSentence(updated);
    }
    return copied;
  }

  Future<void> setBoxNote(String value) async {
    final Task current = _requireTask();
    final Task updated = current.copyWith(
      fields: current.fields.copyWith(boxNote: value.trim()),
      recognitionStatus: RecognitionStatus.recognized,
    );
    await _saveTask(updated, old: current, audit: true, reason: '箱数备注');
  }

  Future<void> setServiceStaffMode(ServiceStaffMode mode) async {
    final Task current = _requireTask();
    final Task updated = current.copyWith(
      fields: current.fields.copyWith(serviceStaffMode: mode),
    );
    await _saveTask(updated, old: current, audit: true, reason: '服务方输出');
  }

  Future<void> confirmBatteryCandidates(List<BatteryItem> items) async {
    final Task current = _requireTask();
    final TaskFields nextFields = current.fields.copyWith(
      batteryItems: List<BatteryItem>.unmodifiable(items),
      checkResult: current.fields
          .copyWith(
            batteryItems: items,
          )
          .batteryInspectionSentence,
    );
    final Task updated = current.copyWith(
      fields: nextFields,
      recognitionStatus: RecognitionStatus.recognized,
    );
    _batteryCandidates = const <BatteryItem>[];
    await _saveTask(updated, old: current, audit: true, reason: '锂电池物品');
  }

  Future<void> addBatteryItem(BatteryItem item) async {
    final Task current = _requireTask();
    final List<BatteryItem> items = <BatteryItem>[
      ...current.batteryItems,
      item,
    ];
    await confirmBatteryCandidates(items);
  }

  Future<void> removeBatteryItem(int index) async {
    final Task current = _requireTask();
    final List<BatteryItem> items = <BatteryItem>[...current.batteryItems];
    if (index >= 0 && index < items.length) {
      items.removeAt(index);
    }
    await confirmBatteryCandidates(items);
  }

  Future<void> setBatteryDisposition(String value) async {
    final Task current = _requireTask();
    final TaskFields updatedFields = current.fields
        .copyWith(
          batteryDisposition: value.trim(),
        )
        .copyWith(
          checkResult: current.fields
              .copyWith(
                batteryDisposition: value.trim(),
              )
              .batteryInspectionSentence,
        );
    await _saveTask(
      current.copyWith(fields: updatedFields),
      old: current,
      audit: true,
      reason: '锂电池处置',
    );
  }

  Future<String> copyArrivalSentence() async {
    final bool copied = await _writeArrivalSentence(_requireTask());
    if (!copied) {
      throw const TaskOperationException('复制失败，请检查系统剪贴板权限');
    }
    return '已复制到剪贴板';
  }

  String arrivalSentence() {
    return LedgerBuilder.buildArrivalSentence(_requireTask());
  }

  Future<bool> pickPhotoAndRecognize(
    ImageSource source, {
    RecognitionMergeMode mergeMode = RecognitionMergeMode.preserveManual,
  }) {
    return pickSignPhoto(source, mergeMode: mergeMode);
  }

  Future<bool> pickSignPhoto(
    ImageSource source, {
    RecognitionMergeMode mergeMode = RecognitionMergeMode.preserveManual,
  }) {
    return _pickPhoto(source, PhotoKind.sign, mergeMode: mergeMode);
  }

  Future<bool> pickLuggagePhoto(ImageSource source) {
    return _pickPhoto(source, PhotoKind.luggage);
  }

  Future<bool> pickBatteryPhoto(ImageSource source) {
    return _pickPhoto(source, PhotoKind.battery);
  }

  Future<bool> _pickPhoto(
    ImageSource source,
    PhotoKind kind, {
    RecognitionMergeMode mergeMode = RecognitionMergeMode.preserveManual,
  }) async {
    final Task current = _requireTask();
    if (_pickingPhoto) {
      return false;
    }
    _pickingPhoto = true;
    notifyListeners();
    String? path;
    try {
      path = await photoStorage
          .pickAndPersist(source, taskId: current.id, kind: kind)
          .timeout(photoAcquisitionTimeout);
    } on TimeoutException {
      throw const TaskOperationException('获取照片超时，请重试或从相册选择');
    } catch (error) {
      final String message = error.toString().toLowerCase();
      if (message.contains('permission') || message.contains('权限')) {
        await _recordDiagnostic(
          taskId: current.id,
          category: 'permission',
          message: '相机或相册权限被拒绝',
        );
        throw const TaskOperationException(
          '相机或相册权限被拒绝，请在系统设置中开启照片/相机权限后重试',
        );
      }
      await _recordDiagnostic(
        taskId: current.id,
        category: 'photo',
        message: error.toString(),
      );
      throw TaskOperationException('获取或保存照片失败：$error');
    } finally {
      _pickingPhoto = false;
      notifyListeners();
    }
    if (path == null) {
      return false;
    }

    final TaskPhoto photo = await _repository.addPhoto(
      taskId: current.id,
      path: path,
      kind: kind,
    );
    final Task latest = await _repository.getTask(current.id) ?? current;
    final List<String> paths = <String>[...latest.photos, photo.path];
    final Task withPhoto = latest.copyWith(
      photosJson: jsonEncode(paths),
      photosCleared: false,
      recognitionStatus: kind == PhotoKind.sign
          ? RecognitionStatus.pending
          : latest.recognitionStatus,
      recognitionError: null,
    );
    await _repository.saveTask(withPhoto);
    _task = withPhoto;
    _taskPhotos = await _repository.loadPhotos(current.id);
    await _reloadLists(selectId: current.id);
    notifyListeners();

    if (kind == PhotoKind.sign) {
      await _runRecognition(mergeMode: mergeMode);
    } else if (kind == PhotoKind.battery) {
      await _recognizeBatteryCandidates(path);
    }
    return true;
  }

  Future<void> _recognizeBatteryCandidates(String path) async {
    if (batteryRecognizer == null) {
      return;
    }
    try {
      _batteryCandidates = await batteryRecognizer!
          .recognizeBatteryCandidates(path)
          .timeout(const Duration(seconds: 8));
      notifyListeners();
    } catch (error) {
      await _recordDiagnostic(
        taskId: _task?.id,
        category: 'battery_recognition',
        message: error.toString(),
      );
    }
  }

  Future<void> retryRecognition({
    RecognitionMergeMode mergeMode = RecognitionMergeMode.preserveManual,
  }) async {
    _requireTask();
    final List<TaskPhoto> signs = _taskPhotos
        .where((TaskPhoto photo) => photo.kind == PhotoKind.sign)
        .toList(growable: false);
    if (signs.isEmpty) {
      throw const TaskOperationException('请先拍摄或选择签单照片');
    }
    await _runRecognition(
      explicitPath: signs.last.path,
      mergeMode: mergeMode,
    );
  }

  Future<void> _runRecognition({
    String? explicitPath,
    RecognitionMergeMode mergeMode = RecognitionMergeMode.preserveManual,
  }) async {
    final Task before = _requireTask();
    final String? path = explicitPath ?? before.photoPath;
    if (path == null) {
      throw const TaskOperationException('本地签单照片不存在');
    }
    _recognizing = true;
    _task = before.copyWith(
      recognitionStatus: RecognitionStatus.recognizing,
      recognitionError: null,
    );
    await _repository.saveTask(_task!);
    notifyListeners();

    try {
      final VisionRecognitionResult result = await visionApi.recognizeImage(
        path,
      );
      final Task latest = await _repository.getTask(before.id) ?? _task!;
      if (result.isRecognized) {
        TaskFields merged = latest.fields.mergeRecognized(
          result.fields,
          manualFields: before.manualRecognizedFields,
          mode: mergeMode,
        );
        if (merged.hasNoLuggage) {
          merged = merged.copyWith(
            boxNote: '',
            batteryItems: const <BatteryItem>[],
            checkResult: TaskFields.noLuggageCheckResult,
          );
        }
        _task = latest.copyWith(
          fields: merged,
          startCheckTime: merged.hasNoLuggage ? null : latest.startCheckTime,
          recognitionStatus: RecognitionStatus.recognized,
          recognitionError: null,
          manualRecognizedFields: mergeMode == RecognitionMergeMode.overwriteManual
              ? const <String>{}
              : before.manualRecognizedFields,
        );
      } else {
        _task = latest.copyWith(
          recognitionStatus: RecognitionStatus.pending,
          recognitionError: result.message ?? '签单识别待重试，可人工填写',
        );
      }
      await _repository.saveTask(_task!);
    } catch (error) {
      final Task latest = await _repository.getTask(before.id) ?? _task!;
      _task = latest.copyWith(
        recognitionStatus: RecognitionStatus.pending,
        recognitionError: '签单识别待重试，可先人工填写',
      );
      await _repository.saveTask(_task!);
      await _recordDiagnostic(
        taskId: before.id,
        category: 'recognition',
        message: error.toString(),
      );
    } finally {
      _recognizing = false;
      await _reloadLists(selectId: before.id);
      notifyListeners();
    }
  }

  Future<void> deletePhoto(int photoId) async {
    final Task current = _requireTask();
    await deletePhotoForTask(current.id, photoId);
  }

  Future<void> deletePhotoForTask(String taskId, int photoId) async {
    final Task? current = await _repository.getTask(taskId);
    if (current == null) {
      return;
    }
    final List<TaskPhoto> photos = await _repository.loadPhotos(taskId);
    TaskPhoto? match;
    for (final TaskPhoto photo in photos) {
      if (photo.id == photoId) {
        match = photo;
        break;
      }
    }
    if (match == null) {
      return;
    }
    await photoStorage.deletePaths(<String>[match.path]);
    await _repository.removePhoto(photoId);
    final List<TaskPhoto> remaining = await _repository.loadPhotos(taskId);
    final Task updated = current.copyWith(
      photosJson: jsonEncode(
        remaining.map((TaskPhoto photo) => photo.path).toList(growable: false),
      ),
      photosCleared: remaining.isEmpty,
    );
    await _repository.saveTask(updated);
    if (_task?.id == taskId) {
      _task = updated;
      _taskPhotos = remaining;
    }
    await _reloadLists(selectId: _task?.id ?? taskId);
    notifyListeners();
  }

  Future<void> clearPhotos() async {
    final Task current = _requireTask();
    await clearPhotosForTask(current.id);
  }

  Future<void> clearPhotosForTask(String taskId) async {
    final Task? current = await _repository.getTask(taskId);
    if (current == null) {
      return;
    }
    final List<TaskPhoto> photos = await _repository.loadPhotos(taskId);
    await photoStorage.deletePaths(
      photos.map((TaskPhoto photo) => photo.path),
    );
    await _repository.clearPhotoRows(taskId);
    final Task updated = current.copyWith(
      photosJson: '[]',
      photosCleared: true,
    );
    await _repository.saveTask(updated);
    if (_task?.id == taskId) {
      _task = updated;
      _taskPhotos = const <TaskPhoto>[];
    }
    await _reloadLists(selectId: _task?.id ?? taskId);
    notifyListeners();
  }

  Future<int> localPhotoBytes() async {
    final List<TaskPhoto> photos = await _repository.loadPhotosForTasks(
      _statsTasks.map((Task task) => task.id).toList(growable: false),
    );
    int total = 0;
    for (final TaskPhoto photo in photos) {
      try {
        total += await PhotoStorage.byteLength(photo.path);
      } catch (_) {
        // Unreadable files are ignored for the storage hint.
      }
    }
    return total;
  }

  bool shouldPromptStorageCleanup(int bytes) {
    return bytes >= storageCleanupPromptBytes;
  }

  Future<void> resetTask({String? taskId}) async {
    final Task current = await _resolveTask(taskId);
    final List<TaskPhoto> photos = await _repository.loadPhotos(current.id);
    await photoStorage.deletePaths(photos.map((TaskPhoto photo) => photo.path));
    await _repository.clearPhotoRows(current.id);
    final Task refreshed = Task(
      id: current.id,
      createdAt: current.createdAt,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
      fields: const TaskFields(gate: ''),
      photosJson: '[]',
      recognitionStatus: RecognitionStatus.idle,
      growthLevel: 1,
    );
    await _repository.saveTask(refreshed);
    _batteryCandidates = const <BatteryItem>[];
    await _reloadLists(selectId: current.id);
    if (_task?.id == current.id) {
      await selectTask(current.id);
    }
    notifyListeners();
  }

  Future<void> deleteTask(String id) async {
    final Task? target = await _repository.getTask(id);
    if (target == null) {
      return;
    }
    final List<TaskPhoto> photos = await _repository.loadPhotos(id);
    await photoStorage.deletePaths(photos.map((TaskPhoto photo) => photo.path));
    await _repository.deleteTask(id);
    if (_task?.id == id) {
      _task = null;
      _taskPhotos = const <TaskPhoto>[];
      _taskAuditLogs = const <AuditLog>[];
    }
    await _reloadLists();
    if (_statsTasks.isNotEmpty && _task == null) {
      await selectTask(_statsTasks.first.id);
    }
    notifyListeners();
  }

  Future<void> markSentToGroup(bool sent, {String? taskId}) async {
    final Task current = await _resolveTask(taskId);
    final Task updated = current.copyWith(sentToGroup: sent);
    await _saveTask(updated, old: current, audit: false, reason: '发群状态');
  }

  Future<GroupShareSelection> prepareGroupShare({
    String? taskId,
  }) async {
    final Task current = await _resolveTask(taskId);
    final String text = LedgerBuilder.validate(current).isValid
        ? LedgerBuilder.build(current)
        : LedgerBuilder.buildPreview(current);
    bool clipboardCopied = true;
    try {
      await clipboardWriter.writeText(text);
    } catch (error) {
      clipboardCopied = false;
      await _recordDiagnostic(
        taskId: current.id,
        category: 'clipboard',
        message: error.toString(),
      );
    }
    final List<TaskPhoto> photos = await _repository.loadPhotos(current.id);
    final List<TaskPhoto> ordered = <TaskPhoto>[
      ...photos.where((TaskPhoto photo) => photo.kind == PhotoKind.sign),
      ...photos.where((TaskPhoto photo) => photo.kind == PhotoKind.luggage),
      ...photos.where((TaskPhoto photo) => photo.kind == PhotoKind.battery),
    ];
    return GroupShareSelection(
      task: current,
      text: text,
      photos: ordered,
      clipboardCopied: clipboardCopied,
    );
  }

  Future<bool> saveImagesToGalleryAndCopyLedger({
    required GroupShareSelection selection,
    required List<String> paths,
  }) async {
    await gallerySaver.saveImages(paths);
    try {
      await clipboardWriter.writeText(selection.text);
      return true;
    } catch (error) {
      await _recordDiagnostic(
        taskId: selection.task.id,
        category: 'clipboard',
        message: error.toString(),
      );
      return false;
    }
  }

  Future<void> createDiagnostic({
    String? taskId,
    required String category,
    required String message,
  }) async {
    await _recordDiagnostic(
      taskId: taskId ?? _task?.id,
      category: category,
      message: message,
    );
    _diagnosticLogs = await _repository.loadDiagnosticLogs();
    notifyListeners();
  }

  String diagnosticLogText() {
    return _diagnosticLogs
        .map((DiagnosticLog log) {
          final DateTime time = DateTime.fromMillisecondsSinceEpoch(
            log.createdAt,
          );
          return '${_formatTimestamp(time)} [${log.category}] ${log.message}';
        })
        .join('\n');
  }

  int growthLevelFor(Task task, {List<Task>? tasks}) {
    if (task.isWithdrawn) {
      return task.growthLevel.clamp(1, 4);
    }
    int stage = 0;
    if (task.notifyTime != null) {
      stage = 1;
    }
    if (task.arriveTime != null) {
      stage = 2;
    }
    if (task.photos.isNotEmpty ||
        task.batteryItems.isNotEmpty ||
        task.recognitionStatus == RecognitionStatus.recognized) {
      stage = 3;
    }
    final int todayVolume = todayStats.total;
    final int volumeBonus = todayVolume >= 4 ? 1 : 0;
    return (1 + stage + volumeBonus).clamp(1, 4);
  }

  Future<List<TaskPhoto>> photosForTask(String taskId) {
    return _repository.loadPhotos(taskId);
  }

  Future<List<TaskPhoto>> photosForTasks(List<String> taskIds) {
    return _repository.loadPhotosForTasks(taskIds);
  }

  Future<void> startNextTask() => createTask();

  Future<Task> _resolveTask(String? taskId) async {
    if (taskId == null || _task?.id == taskId) {
      return _requireTask();
    }
    final Task? found = await _repository.getTask(taskId);
    if (found == null) {
      throw const TaskOperationException('任务不存在或已删除');
    }
    return found;
  }

  Task _requireTask() {
    final Task? value = _task;
    if (value == null) {
      throw const TaskOperationException('当前任务尚未加载');
    }
    return value;
  }

  Future<void> _saveTask(
    Task next, {
    Task? old,
    required bool audit,
    required String reason,
  }) async {
    if (audit && old != null) {
      final List<AuditLog> logs = _diffLogs(old, next);
      await _repository.addAuditLogs(logs);
    }
    await _repository.saveTask(next);
    final String? selectedId = _task?.id;
    await _reloadLists(selectId: selectedId ?? next.id);
    if (_task?.id == next.id) {
      _task = next;
      _taskPhotos = await _repository.loadPhotos(next.id);
      _taskAuditLogs = await _repository.loadAuditLogs(next.id);
    }
    notifyListeners();
    unawaited(_syncCompletedTask(next));
  }

  Future<void> _syncCompletedTask(Task task) async {
    final AccountService? service = accountService;
    if (service == null || !service.isLoggedIn) {
      return;
    }
    try {
      await service.syncTaskIfNeeded(task);
    } catch (error) {
      await _recordDiagnostic(
        taskId: task.id,
        category: 'account_sync',
        message: error.toString(),
      );
    }
  }

  Future<void> _reloadLists({String? selectId}) async {
    _statsTasks = await _repository.loadTasks(limit: 1000);
    _tasks = await _repository.loadTasks(
      query: _query,
      status: _statusFilter,
      limit: _loadedPages * pageSize,
      offset: 0,
    );
    _hasMore = _statsTasks.length > _loadedPages * pageSize;
    final String? targetId = selectId ?? _task?.id ?? (_tasks.isEmpty ? null : _tasks.first.id);
    if (targetId != null) {
      _task = await _repository.getTask(targetId);
    } else {
      _task = null;
    }
  }

  List<AuditLog> _diffLogs(Task old, Task next) {
    final int now = DateTime.now().millisecondsSinceEpoch;
    final List<AuditLog> logs = <AuditLog>[];
    void add(String field, String oldValue, String newValue) {
      if (oldValue == newValue) {
        return;
      }
      logs.add(
        AuditLog(
          id: 0,
          taskId: old.id,
          fieldName: field,
          oldValue: oldValue,
          newValue: newValue,
          changedAt: now,
        ),
      );
    }

    add('通知时间', _auditTime(old.notifyTime), _auditTime(next.notifyTime));
    add('到场时间', _auditTime(old.arriveTime), _auditTime(next.arriveTime));
    add(
      '开始检查时间',
      _auditTime(old.startCheckTime),
      _auditTime(next.startCheckTime),
    );
    add(
      '检查完毕时间',
      _auditTime(old.checkCompleteTime),
      _auditTime(next.checkCompleteTime),
    );
    add('撤岗时间', _auditTime(old.leaveTime), _auditTime(next.leaveTime));
    add('机位', old.gate, next.gate);
    add('任务类型', old.taskType, next.taskType);
    add('航空公司', old.airline, next.airline);
    add('航班日期', old.flightDate, next.flightDate);
    add('航班号', old.flightNo, next.flightNo);
    add('机号', old.aircraftNo, next.aircraftNo);
    add('件数', old.baggageCount?.toString() ?? '', next.baggageCount?.toString() ?? '');
    add('保障人数', old.staffCount?.toString() ?? '', next.staffCount?.toString() ?? '');
    add('检查人', old.inspector, next.inspector);
    add('服务方', old.groundStaff, next.groundStaff);
    add('承运方', old.carrierRep, next.carrierRep);
    add('箱数备注', old.boxNote, next.boxNote);
    add('检查结果', old.checkResult, next.checkResult);
    add('锂电池物品', old.batteryItemsJson, next.batteryItemsJson);
    add('锂电池处置', old.batteryDisposition, next.batteryDisposition);
    add('服务方输出', old.serviceStaffMode.name, next.serviceStaffMode.name);
    add('备注', old.remark, next.remark);
    return logs;
  }

  Future<bool> _writeArrivalSentence(Task task) async {
    try {
      await clipboardWriter.writeText(LedgerBuilder.buildArrivalSentence(task));
      _clipboardAutoCopyFailed = false;
      return true;
    } catch (error) {
      _clipboardAutoCopyFailed = true;
      await _recordDiagnostic(
        taskId: task.id,
        category: 'clipboard',
        message: error.toString(),
      );
      return false;
    }
  }

  void _scheduleInPageReminder(int arrivedAtMillis) {
    _inPageReminderTimer?.cancel();
    final DateTime due = DateTime.fromMillisecondsSinceEpoch(
      arrivedAtMillis,
    ).add(const Duration(minutes: 2));
    final Duration delay = due.difference(DateTime.now());
    _inPageReminderTimer = Timer(
      delay.isNegative ? Duration.zero : delay,
      () {
        _inPageReminderNotice = '到岗已满 2 分钟，请确认并记录开始检查时间。';
        notifyListeners();
      },
    );
  }

  @override
  void dispose() {
    _inPageReminderTimer?.cancel();
    super.dispose();
  }

  Future<void> _recordDiagnostic({
    String? taskId,
    required String category,
    required String message,
  }) async {
    final String safeMessage = message.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
    await _repository.addDiagnosticLog(
      taskId: taskId,
      category: category,
      message: safeMessage.length > 240 ? '${safeMessage.substring(0, 240)}…' : safeMessage,
    );
    _diagnosticLogs = await _repository.loadDiagnosticLogs();
  }

  Task _normalizeTimeline(Task task) {
    int? notify = task.notifyTime;
    int? arrive = task.arriveTime;
    int? start = task.startCheckTime;
    int? complete = task.checkCompleteTime;
    int? leave = task.leaveTime;

    if (notify != null && arrive != null && arrive < notify) {
      arrive = _plusOneDay(arrive);
    }
    if (arrive != null && start != null && start < arrive) {
      start = _plusOneDay(start);
    }
    if (notify != null && leave != null && leave < notify) {
      leave = _plusOneDay(leave);
    }

    if (task.checkCompleteManual) {
      if (start != null && complete != null && complete < start) {
        complete = _plusOneDay(complete);
      }
      if (leave != null && complete != null && leave < complete) {
        leave = _plusOneDay(leave);
      }
    } else if (leave != null) {
      complete = _subtractDuration(leave, LedgerTimingRules.checkCompleteLead);
      while (start != null && complete! < start) {
        leave = _plusOneDay(leave!);
        complete = _subtractDuration(
          leave,
          LedgerTimingRules.checkCompleteLead,
        );
      }
    } else if (start != null && complete != null && complete < start) {
      complete = _plusOneDay(complete);
    }

    if (leave != null && complete != null && leave < complete) {
      leave = _plusOneDay(leave);
    }

    return task.copyWith(
      notifyTime: notify,
      arriveTime: arrive,
      startCheckTime: start,
      endCheckTime: complete,
      leaveTime: leave,
      status: _deriveStatusForTask(
        notifyTime: notify,
        arriveTime: arrive,
        startCheckTime: start,
        leaveTime: leave,
      ),
    );
  }

  DateTime _buildTime(DateTime reference, DateTime selected) {
    if (selected.year <= 2000) {
      return DateTime(
        reference.year,
        reference.month,
        reference.day,
        selected.hour,
        selected.minute,
      );
    }
    return selected;
  }

  DateTime _alignAfter(
    DateTime reference,
    DateTime selected,
    int minimumMillis,
  ) {
    DateTime value = _buildTime(reference, selected);
    if (minimumMillis > 0 && value.millisecondsSinceEpoch < minimumMillis) {
      value = value.add(const Duration(days: 1));
    }
    return value;
  }

  int _ensureNotBefore(int value, int minimum) {
    return value < minimum ? _plusOneDay(value) : value;
  }

  int _plusOneDay(int value) {
    return DateTime.fromMillisecondsSinceEpoch(
      value,
    ).add(const Duration(days: 1)).millisecondsSinceEpoch;
  }

  int _plusDuration(int value, Duration duration) {
    return DateTime.fromMillisecondsSinceEpoch(
      value,
    ).add(duration).millisecondsSinceEpoch;
  }

  int _subtractDuration(int value, Duration duration) {
    return DateTime.fromMillisecondsSinceEpoch(
      value,
    ).subtract(duration).millisecondsSinceEpoch;
  }

  String _auditTime(int? millis) {
    if (millis == null) {
      return '';
    }
    return _formatTimestamp(DateTime.fromMillisecondsSinceEpoch(millis));
  }

  String _formatTimestamp(DateTime value) {
    return '${value.year}-${value.month.toString().padLeft(2, '0')}-'
        '${value.day.toString().padLeft(2, '0')} '
        '${value.hour.toString().padLeft(2, '0')}:'
        '${value.minute.toString().padLeft(2, '0')}:'
        '${value.second.toString().padLeft(2, '0')}';
  }

  bool _sameCalendarDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  String _deriveStatusForTask({
    required int? notifyTime,
    required int? arriveTime,
    required int? startCheckTime,
    required int? leaveTime,
  }) {
    if (leaveTime != null) {
      return '已撤岗';
    }
    if (arriveTime != null || startCheckTime != null) {
      return '已到岗';
    }
    if (notifyTime != null) {
      return '已接通知';
    }
    return '待通知';
  }
}
