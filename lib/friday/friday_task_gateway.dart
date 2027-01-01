import 'package:image_picker/image_picker.dart';

import '../models/gate_selection.dart';
import '../models/task.dart';
import '../view_models/task_view_model.dart';

class FridayArrivalResult {
  const FridayArrivalResult({
    required this.taskId,
    required this.message,
    required this.createdWithoutNotification,
  });

  final String taskId;
  final String message;
  final bool createdWithoutNotification;
}

class FridayWorkSummary {
  const FridayWorkSummary({
    required this.total,
    required this.inProgress,
    required this.completed,
    required this.unposted,
    required this.awaitingWithdrawalGates,
  });

  final int total;
  final int inProgress;
  final int completed;
  final int unposted;
  final List<String> awaitingWithdrawalGates;
}

abstract class FridayTaskGateway {
  Future<void> recordNotification({
    required int gateNumber,
    required DateTime capturedAt,
    String? suffix,
  });

  Future<FridayArrivalResult> recordArrival({
    required int gateNumber,
    required DateTime capturedAt,
  });

  Future<void> recordWithdrawal({
    required int gateNumber,
    required DateTime capturedAt,
  });

  Future<String> generateLedger({int? gateNumber});

  Future<void> openCamera();

  Future<bool> hasCameraTarget();

  Future<FridayWorkSummary> workSummary();

  Future<String> currentTaskSummary();

  Future<String> copyArrivalSentence();
}

class LedgerFridayTaskGateway implements FridayTaskGateway {
  LedgerFridayTaskGateway(this._viewModel);

  final TaskViewModel _viewModel;

  @override
  Future<void> recordNotification({
    required int gateNumber,
    required DateTime capturedAt,
    String? suffix,
  }) async {
    await _viewModel.createTask();
    await _viewModel.setGate('$gateNumber${suffix ?? ''}');
    await _viewModel.setTaskType(TaskFields.defaultTaskType);
    await _viewModel.recordNotification(at: capturedAt, audit: true);
  }

  @override
  Future<FridayArrivalResult> recordArrival({
    required int gateNumber,
    required DateTime capturedAt,
  }) async {
    final Task? matched = _findArrivalTask(gateNumber, capturedAt);
    if (matched != null) {
      await _viewModel.selectTask(matched.id);
      final String message = await _viewModel.recordArrival(
        taskId: matched.id,
        at: capturedAt,
        audit: true,
      );
      return FridayArrivalResult(
        taskId: matched.id,
        message: message,
        createdWithoutNotification: false,
      );
    }
    final Task created = await _viewModel.createTask();
    await _viewModel.setGate('$gateNumber');
    await _viewModel.setTaskType(TaskFields.defaultTaskType);
    final String message = await _viewModel.recordArrivalWithoutNotification(
      taskId: created.id,
      at: capturedAt,
      audit: true,
    );
    return FridayArrivalResult(
      taskId: created.id,
      message: message,
      createdWithoutNotification: true,
    );
  }

  @override
  Future<void> recordWithdrawal({
    required int gateNumber,
    required DateTime capturedAt,
  }) async {
    final Task? matched = _findWithdrawalTask(gateNumber, capturedAt);
    if (matched == null) {
      throw StateError('未找到 $gateNumber 当日已到岗且未撤岗的任务');
    }
    await _viewModel.selectTask(matched.id);
    await _viewModel.recordWithdrawal(
      taskId: matched.id,
      at: capturedAt,
      audit: true,
    );
  }

  @override
  Future<String> generateLedger({int? gateNumber}) async {
    final Task? task = gateNumber == null
        ? _viewModel.task
        : _findLatestTask(gateNumber, DateTime.now());
    if (task == null) {
      throw StateError('当前没有可生成台账的任务');
    }
    await _viewModel.selectTask(task.id);
    final selection = await _viewModel.prepareGroupShare(taskId: task.id);
    return selection.text;
  }

  @override
  Future<void> openCamera() async {
    await _viewModel.pickSignPhoto(ImageSource.camera);
  }

  @override
  Future<bool> hasCameraTarget() async => _viewModel.task != null;

  @override
  Future<FridayWorkSummary> workSummary() async {
    final DateTime now = DateTime.now();
    final List<Task> todayTasks = _viewModel.allTasks
        .where((Task task) => _sameLocalDay(task.businessDate, now))
        .toList(growable: false);
    final List<String> awaiting = todayTasks
        .where((Task task) => task.leaveTime == null)
        .map((Task task) => task.fields.gate.trim())
        .where((String gate) => gate.isNotEmpty)
        .toSet()
        .toList(growable: false);
    final int unposted = todayTasks
        .where((Task task) => task.leaveTime != null && !task.sentToGroup)
        .length;
    return FridayWorkSummary(
      total: _viewModel.todayStats.total,
      inProgress: _viewModel.todayStats.inProgress,
      completed: _viewModel.todayStats.completed,
      unposted: unposted,
      awaitingWithdrawalGates: awaiting,
    );
  }

  @override
  Future<String> currentTaskSummary() async {
    final Task? task = _viewModel.task;
    if (task == null) return '当前没有打开的任务。';
    return '当前任务 ${task.fields.gate.isEmpty ? '未选机位' : task.fields.gate}，'
        '${task.fields.flightNo.isEmpty ? '未识别航班' : '航班 ${task.fields.flightNo}'}，'
        '状态${task.statusLabel}。';
  }

  @override
  Future<String> copyArrivalSentence() {
    return _viewModel.copyArrivalSentence();
  }

  Task? _findArrivalTask(int gateNumber, DateTime at) {
    final List<Task> candidates =
        _viewModel.allTasks
            .where(
              (Task task) =>
                  _taskGateNumber(task) == gateNumber &&
                  _sameLocalDay(task.businessDate, at) &&
                  task.notifyTime != null &&
                  task.arriveTime == null,
            )
            .toList(growable: false)
          ..sort(
            (Task a, Task b) =>
                (b.notifyTime ?? b.createdAt).compareTo(a.notifyTime ?? a.createdAt),
          );
    return candidates.isEmpty ? null : candidates.first;
  }

  Task? _findWithdrawalTask(int gateNumber, DateTime at) {
    final List<Task> candidates =
        _viewModel.allTasks
            .where(
              (Task task) =>
                  _taskGateNumber(task) == gateNumber &&
                  _sameLocalDay(task.businessDate, at) &&
                  task.arriveTime != null &&
                  task.leaveTime == null,
            )
            .toList(growable: false)
          ..sort(
            (Task a, Task b) =>
                (b.arriveTime ?? b.updatedAt).compareTo(a.arriveTime ?? a.updatedAt),
          );
    return candidates.isEmpty ? null : candidates.first;
  }

  Task? _findLatestTask(int gateNumber, DateTime at) {
    final List<Task> candidates =
        _viewModel.allTasks
            .where(
              (Task task) =>
                  _taskGateNumber(task) == gateNumber && _sameLocalDay(task.businessDate, at),
            )
            .toList(growable: false)
          ..sort(
            (Task a, Task b) =>
                (b.notifyTime ?? b.createdAt).compareTo(a.notifyTime ?? a.createdAt),
          );
    return candidates.isEmpty ? null : candidates.first;
  }

  int? _taskGateNumber(Task task) {
    return GateSelection.tryParse(task.fields.gate)?.number;
  }

  bool _sameLocalDay(DateTime left, DateTime right) {
    return left.year == right.year && left.month == right.month && left.day == right.day;
  }
}
