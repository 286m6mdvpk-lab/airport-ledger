import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../models/gate_selection.dart';
import '../models/task.dart';
import '../services/ledger_builder.dart';
import '../services/sound_effect_service.dart';
import '../theme/app_themes.dart';
import '../view_models/task_view_model.dart';
import '../widgets/manual_copy_sentence_field.dart';
import '../widgets/stored_photo_image.dart';
import '../widgets/top_toast.dart';
import 'audit_log_page.dart';
import 'field_edit_sheet.dart';
import 'group_share_page.dart';
import 'ledger_preview_page.dart';

class TaskExecutionPage extends StatefulWidget {
  const TaskExecutionPage({super.key, required this.viewModel});

  final TaskViewModel viewModel;

  @override
  State<TaskExecutionPage> createState() => _TaskExecutionPageState();
}

class _TaskExecutionPageState extends State<TaskExecutionPage> {
  final Set<int> _selectedBatteryCandidates = <int>{};

  TaskViewModel get vm => widget.viewModel;

  Future<bool> _run(Future<String> Function() action) async {
    try {
      final String message = await action();
      if (mounted) {
        TopToast.show(context, message.isEmpty ? '操作已完成' : message);
      }
      return true;
    } on TaskOperationException catch (error) {
      if (mounted) {
        TopToast.show(context, error.message, error: true);
      }
      return false;
    } catch (error) {
      if (mounted) {
        TopToast.show(context, '操作失败：$error', error: true);
      }
      return false;
    }
  }

  Future<bool> _confirmRecord(Task task, String action) async {
    return await showDialog<bool>(
          context: context,
          builder: (BuildContext context) {
            return AlertDialog(
              title: Text('确认记录$action时间'),
              content: Text(
                '当前机位：${task.displayGate}\n'
                '航班号：${task.displayFlight}\n'
                '将取手机当前时间，确定继续吗？',
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('确认'),
                ),
              ],
            );
          },
        ) ??
        false;
  }

  Future<void> _record(Task task, String action) async {
    if (!await _confirmRecord(task, action)) {
      return;
    }
    final bool success = await _run(() {
      return switch (action) {
        '通知' => vm.recordNotification(),
        '到场' => vm.recordArrival(),
        _ => vm.recordWithdrawal(),
      };
    });
    if (success) {
      SoundEffectService.instance.playUnawaited(
        switch (action) {
          '通知' => UiSoundEffect.notify,
          '到场' => UiSoundEffect.arrive,
          _ => UiSoundEffect.leave,
        },
      );
    }
  }

  Future<void> _pickTime({
    required String label,
    required int? currentMillis,
    required Future<String> Function(DateTime selected) onSelected,
  }) async {
    DateTime selected = currentMillis == null
        ? DateTime.now()
        : DateTime.fromMillisecondsSinceEpoch(currentMillis);
    final DateTime? result = await showModalBottomSheet<DateTime>(
      context: context,
      builder: (BuildContext context) {
        return SafeArea(
          child: SizedBox(
            height: 340,
            child: Column(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    children: <Widget>[
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('取消'),
                      ),
                      Expanded(
                        child: Text(
                          '修改$label',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(selected),
                        child: const Text('完成'),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: CupertinoDatePicker(
                    mode: CupertinoDatePickerMode.time,
                    use24hFormat: true,
                    initialDateTime: selected,
                    minuteInterval: 1,
                    onDateTimeChanged: (DateTime value) {
                      selected = value;
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (result == null) {
      return;
    }
    final bool success = await _run(
      () => onSelected(DateTime(2000, 1, 1, result.hour, result.minute)),
    );
    if (success) {
      SoundEffectService.instance.playUnawaited(UiSoundEffect.editTime);
    }
  }

  Future<void> _reset(Task task) async {
    SoundEffectService.instance.playUnawaited(
      UiSoundEffect.warnResetDelete,
    );
    final bool confirmed =
        await showDialog<bool>(
          context: context,
          builder: (BuildContext context) {
            return AlertDialog(
              title: const Text('重置当前任务'),
              content: const Text(
                '将清空全部时间、签单字段、机位和照片，保留任务卡片与修改日志。确定继续吗？',
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('确认重置'),
                ),
              ],
            );
          },
        ) ??
        false;
    if (!confirmed) {
      return;
    }
    await vm.resetTask();
    if (mounted) {
      TopToast.show(context, '任务已重置，修改日志已保留');
    }
  }

  Future<void> _editFields(Task task) async {
    final TaskFields? value = await FieldEditSheet.show(
      context,
      initial: task.fields,
    );
    if (value == null || !mounted) {
      return;
    }
    final bool copied = await vm.applyFields(value);
    if (mounted) {
      SoundEffectService.instance.playUnawaited(
        copied ? UiSoundEffect.copySentence : UiSoundEffect.scanOk,
      );
      TopToast.show(
        context,
        copied ? '签单信息已保存，短句已更新并复制' : '签单信息已保存',
      );
    }
  }

  Future<void> _retryRecognition() async {
    final Task? task = vm.task;
    final RecognitionMergeMode? mergeMode = task == null
        ? null
        : await _chooseRecognitionMergeMode(task);
    if (mergeMode == null) {
      return;
    }
    try {
      SoundEffectService.instance.playUnawaited(UiSoundEffect.scanStart);
      await vm.retryRecognition(mergeMode: mergeMode);
      SoundEffectService.instance.playUnawaited(
        vm.task?.recognitionStatus == RecognitionStatus.recognized
            ? UiSoundEffect.scanOk
            : UiSoundEffect.scanFail,
      );
      if (mounted) {
        TopToast.show(
          context,
          vm.task?.recognitionStatus == RecognitionStatus.recognized
              ? '签单重新识别完成'
              : '识别仍未成功，照片与待识别状态已保留',
        );
      }
    } on TaskOperationException catch (error) {
      if (mounted) {
        TopToast.show(context, error.message, error: true);
      }
    }
  }

  Future<RecognitionMergeMode?> _chooseRecognitionMergeMode(
    Task task,
  ) async {
    final Set<String> manualFields = task.manualRecognizedFields;
    if (manualFields.isEmpty) {
      return RecognitionMergeMode.overwriteManual;
    }
    final String fieldLabels = manualFields.map(_manualFieldLabel).toSet().join('、');
    return showDialog<RecognitionMergeMode>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('识别结果如何处理人工修改？'),
          content: Text(
            '你已人工修改：$fieldLabels\n\n'
            '保留人工修改：只更新未手改的字段。\n'
            '覆盖人工修改：使用本次识别结果替换全部签单字段。',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              key: const Key('preserve-manual-recognition'),
              onPressed: () => Navigator.of(
                context,
              ).pop(RecognitionMergeMode.preserveManual),
              child: const Text('保留人工修改'),
            ),
            FilledButton(
              key: const Key('overwrite-manual-recognition'),
              onPressed: () => Navigator.of(
                context,
              ).pop(RecognitionMergeMode.overwriteManual),
              child: const Text('覆盖人工修改'),
            ),
          ],
        );
      },
    );
  }

  String _manualFieldLabel(String key) {
    return switch (key) {
      'airline' => '航空公司',
      'flightDate' => '航班日期',
      'flightNo' => '航班号',
      'aircraftNo' => '机号',
      'gate' => '登机口',
      'baggageCount' => '开箱件数',
      'staffCount' => '保障人数',
      'securityStaff' => '检查人',
      'groundStaff' => '服务方',
      'carrierRep' => '承运方',
      'remark' => '备注',
      _ => key,
    };
  }

  Future<void> _editGate(Task task) async {
    final TextEditingController controller = TextEditingController(
      text: task.fields.gate,
    );
    final String? result = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('手动输入机位'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: '500–599，后缀仅无 / A / B',
              border: OutlineInputBorder(),
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                if (GateSelection.tryParse(controller.text) != null) {
                  Navigator.of(dialogContext).pop(controller.text.trim());
                }
              },
              child: const Text('确定'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (result != null) {
      await _run(() => vm.setGate(result));
    }
  }

  Future<void> _editTaskType(Task task) async {
    final TextEditingController controller = TextEditingController(
      text: task.fields.taskType,
    );
    final String? result = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('自定义任务类型'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(border: OutlineInputBorder()),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(controller.text.trim()),
              child: const Text('确定'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (result != null && result.isNotEmpty) {
      await _run(() => vm.setTaskType(result));
    }
  }

  Future<void> _editBoxNote(Task task) async {
    final TextEditingController controller = TextEditingController(
      text: task.boxNote,
    );
    final String? result = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('自定义箱数备注'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: '例如：其中一件乐器',
              border: OutlineInputBorder(),
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                final String value = controller.text.trim();
                Navigator.of(dialogContext).pop(
                  value.isEmpty
                      ? ''
                      : value.startsWith('（')
                      ? value
                      : '（$value）',
                );
              },
              child: const Text('保存'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (result != null) {
      await vm.setBoxNote(result);
    }
  }

  Future<void> _addBatteryItem() async {
    final TextEditingController name = TextEditingController();
    final TextEditingController quantity = TextEditingController(text: '1');
    final TextEditingController unit = TextEditingController(text: '个');
    final BatteryItem? result = await showDialog<BatteryItem>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('新增锂电池/违禁物品'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(
                controller: name,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: '物品名称',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: quantity,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: '数量',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: unit,
                      decoration: const InputDecoration(
                        labelText: '单位',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                final String itemName = name.text.trim();
                if (itemName.isNotEmpty) {
                  Navigator.of(dialogContext).pop(
                    BatteryItem(
                      name: itemName,
                      quantity: int.tryParse(quantity.text.trim()) ?? 1,
                      unit: unit.text.trim().isEmpty ? '个' : unit.text.trim(),
                    ),
                  );
                }
              },
              child: const Text('添加'),
            ),
          ],
        );
      },
    );
    name.dispose();
    quantity.dispose();
    unit.dispose();
    if (result != null) {
      await vm.addBatteryItem(result);
    }
  }

  Future<void> _choosePhoto(
    Future<bool> Function(ImageSource source) picker, {
    bool sign = false,
    bool battery = false,
  }) async {
    final ImageSource? source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (BuildContext context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.camera_alt_outlined),
                  title: const Text('拍照'),
                  onTap: () => Navigator.of(context).pop(ImageSource.camera),
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library_outlined),
                  title: const Text('从相册选择'),
                  onTap: () => Navigator.of(context).pop(ImageSource.gallery),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (source == null) {
      return;
    }
    final RecognitionMergeMode mergeMode;
    if (sign) {
      final Task? task = vm.task;
      final RecognitionMergeMode? selected = task == null
          ? null
          : await _chooseRecognitionMergeMode(task);
      if (selected == null) {
        return;
      }
      mergeMode = selected;
    } else {
      mergeMode = RecognitionMergeMode.preserveManual;
    }
    try {
      SoundEffectService.instance.playUnawaited(UiSoundEffect.shutter);
      if (sign) {
        SoundEffectService.instance.playUnawaited(UiSoundEffect.scanStart);
      }
      final bool picked = sign
          ? await vm.pickSignPhoto(source, mergeMode: mergeMode)
          : await picker(source);
      if (!picked || !mounted) {
        return;
      }
      if (sign) {
        SoundEffectService.instance.playUnawaited(
          vm.task?.recognitionStatus == RecognitionStatus.recognized
              ? UiSoundEffect.scanOk
              : UiSoundEffect.scanFail,
        );
      } else if (battery) {
        SoundEffectService.instance.playUnawaited(UiSoundEffect.batteryOk);
      }
      TopToast.show(context, '照片已压缩并保存到本机');
    } on TaskOperationException catch (error) {
      if (mounted) {
        TopToast.show(context, error.message, error: true);
      }
    }
  }

  Future<void> _deletePhoto(TaskPhoto photo) async {
    final bool confirmed =
        await showDialog<bool>(
          context: context,
          builder: (BuildContext context) {
            return AlertDialog(
              title: const Text('永久删除照片'),
              content: const Text('该操作会删除本地原图，无法恢复。确定继续吗？'),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('永久删除'),
                ),
              ],
            );
          },
        ) ??
        false;
    if (confirmed) {
      await vm.deletePhoto(photo.id);
      if (mounted) {
        TopToast.show(context, '照片已永久删除');
      }
    }
  }

  Future<void> _clearPhotos() async {
    final bool confirmed =
        await showDialog<bool>(
          context: context,
          builder: (BuildContext context) {
            return AlertDialog(
              title: const Text('清理全部照片'),
              content: const Text('会永久删除当前任务全部签单、行李和锂电池照片。'),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('确认清理'),
                ),
              ],
            );
          },
        ) ??
        false;
    if (confirmed) {
      await vm.clearPhotos();
      if (mounted) {
        TopToast.show(context, '照片已清理');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: vm,
          builder: (BuildContext context, Widget? child) {
            final Task? task = vm.task;
            if (task == null) {
              return const Center(child: Text('当前任务不存在'));
            }
            return Column(
              children: <Widget>[
                _topFixed(task),
                Expanded(child: _middleScroll(task)),
              ],
            );
          },
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: _bottomActions(),
      ),
    );
  }

  Widget _topFixed(Task task) {
    final AppThemeSpec spec = AppThemeScope.of(context);
    return Material(
      color: spec.surface.withValues(
        alpha: spec.id == AppThemeId.eldenRing ? 0.92 : 0.97,
      ),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        child: Column(
          children: <Widget>[
            Row(
              children: <Widget>[
                IconButton(
                  tooltip: '返回',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.arrow_back),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        task.displayGate,
                        key: const Key('execution-gate'),
                        style: TextStyle(
                          color: spec.text,
                          fontSize: 23,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        '${task.displayFlight} · ${task.fields.taskType}',
                        key: const Key('execution-flight'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: spec.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _editFields(task),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('字段'),
                ),
                TextButton(
                  key: const Key('reset-task-button'),
                  onPressed: () => _reset(task),
                  child: const Text('重置'),
                ),
              ],
            ),
            _timeline(task),
            const SizedBox(height: 6),
            Row(
              children: <Widget>[
                Expanded(
                  child: FilledButton.tonal(
                    key: const Key('record-notification'),
                    onPressed: task.notifyTime == null ? () => _record(task, '通知') : null,
                    child: const Text('通知'),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: FilledButton.tonal(
                    key: const Key('record-arrival'),
                    onPressed: task.notifyTime != null && task.arriveTime == null
                        ? () => _record(task, '到场')
                        : null,
                    child: const Text('到场'),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: FilledButton.tonal(
                    key: const Key('record-withdrawal'),
                    onPressed: task.startCheckTime != null && !task.isWithdrawn
                        ? () => _record(task, '撤岗')
                        : null,
                    child: const Text('撤岗'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('capture-sign-photo'),
                onPressed: (vm.pickingPhoto || vm.recognizing)
                    ? null
                    : () => _choosePhoto(vm.pickSignPhoto, sign: true),
                icon: vm.recognizing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.document_scanner_outlined),
                label: Text(
                  vm.pickingPhoto
                      ? '正在获取照片…'
                      : vm.recognizing
                      ? 'PP-OCRv5 离线识别中…'
                      : '拍签单识别',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _timeline(Task task) {
    final AppThemeSpec spec = AppThemeScope.of(context);
    final List<(String, int?, Future<String> Function(DateTime))> items =
        <(String, int?, Future<String> Function(DateTime))>[
          ('通知', task.notifyTime, vm.setNotificationTime),
          ('到场', task.arriveTime, vm.setArrivalTime),
          if (!task.fields.hasNoLuggage) ...<(String, int?, Future<String> Function(DateTime))>[
            ('开始', task.startCheckTime, vm.setStartCheckTime),
            ('完毕', task.checkCompleteTime, vm.setCheckCompleteTime),
          ],
          ('撤岗', task.leaveTime, vm.setWithdrawalTime),
        ];
    return Row(
      children: items
          .map(((String, int?, Future<String> Function(DateTime)) item) {
            return Expanded(
              child: InkWell(
                key: Key('timeline-${item.$1}'),
                onTap: () => _pickTime(
                  label: '${item.$1}时间',
                  currentMillis: item.$2,
                  onSelected: item.$3,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: <Widget>[
                      Text(
                        item.$1,
                        style: const TextStyle(fontSize: 11),
                      ),
                      Text(
                        item.$2 == null ? '--' : formatHHmm(item.$2!),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: spec.primary,
                        ),
                      ),
                      if (item.$2 != null)
                        Text(
                          formatSmallDate(item.$2!),
                          style: TextStyle(
                            fontSize: 9,
                            color: spec.muted,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          })
          .toList(growable: false),
    );
  }

  Widget _middleScroll(Task task) {
    final AppThemeSpec spec = AppThemeScope.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 30),
      children: <Widget>[
        if (task.notifyTime != null && task.arriveTime != null) ...<Widget>[
          _arrivalSentenceCard(task),
          const SizedBox(height: 10),
        ],
        _card(
          title: '机位选择',
          trailing: TextButton(
            onPressed: () => _editGate(task),
            child: const Text('手动输入'),
          ),
          child: _gateSelector(task),
        ),
        const SizedBox(height: 10),
        _card(
          title: '任务类型',
          trailing: TextButton(
            onPressed: () => _editTaskType(task),
            child: const Text('自定义'),
          ),
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            children:
                <String>[
                      TaskFields.defaultTaskType,
                      '登机口行李延伸服务',
                    ]
                    .map((String value) {
                      final bool selected = task.fields.taskType == value;
                      return ChoiceChip(
                        label: Text(value),
                        selected: selected,
                        onSelected: (_) => _run(() => vm.setTaskType(value)),
                      );
                    })
                    .toList(growable: false),
          ),
        ),
        const SizedBox(height: 10),
        _card(
          title: '签单字段',
          trailing: TextButton(
            onPressed: () => _editFields(task),
            child: const Text('编辑全部'),
          ),
          child: _fieldSummary(task),
        ),
        const SizedBox(height: 10),
        _card(
          title: '服务方输出判断',
          child: DropdownButtonFormField<ServiceStaffMode>(
            key: ValueKey<String>('service-mode-${task.serviceStaffMode.name}'),
            initialValue: task.serviceStaffMode,
            decoration: const InputDecoration(border: OutlineInputBorder()),
            items: const <DropdownMenuItem<ServiceStaffMode>>[
              DropdownMenuItem(
                value: ServiceStaffMode.automatic,
                child: Text('自动（深航/南航隐藏）'),
              ),
              DropdownMenuItem(
                value: ServiceStaffMode.include,
                child: Text('始终输出'),
              ),
              DropdownMenuItem(
                value: ServiceStaffMode.exclude,
                child: Text('始终隐藏'),
              ),
            ],
            onChanged: (ServiceStaffMode? value) {
              if (value != null) {
                vm.setServiceStaffMode(value);
              }
            },
          ),
        ),
        const SizedBox(height: 10),
        if (task.fields.hasNoLuggage)
          _card(
            title: '无行李分支',
            child: Text(
              '签单明确为 0 件，按“未开包检查”生成台账，不记录开始/完毕时间、箱数备注和锂电池结果。',
              style: TextStyle(color: spec.muted, height: 1.5),
            ),
          )
        else ...<Widget>[
          _card(
            title: '箱数备注',
            trailing: TextButton(
              onPressed: () => _editBoxNote(task),
              child: const Text('自定义'),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              children:
                  <String>[
                        '',
                        '（其中一件婴儿车）',
                        '（其中一件轮椅）',
                      ]
                      .map((String note) {
                        return ChoiceChip(
                          label: Text(note.isEmpty ? '无备注' : note),
                          selected: task.boxNote == note,
                          onSelected: (_) => vm.setBoxNote(note),
                        );
                      })
                      .toList(growable: false),
            ),
          ),
          const SizedBox(height: 10),
          _batteryCard(task),
        ],
        const SizedBox(height: 10),
        _photosCard(task),
      ],
    );
  }

  Widget _card({
    required String title,
    required Widget child,
    Widget? trailing,
  }) {
    return ThemePanel(
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 5),
          child,
        ],
      ),
    );
  }

  Widget _arrivalSentenceCard(Task task) {
    final String sentence = vm.arrivalSentence();
    return _card(
      title: '到场短句',
      trailing: TextButton.icon(
        key: const Key('copy-arrival-sentence'),
        onPressed: () async {
          final bool copied = await _run(vm.copyArrivalSentence);
          if (copied) {
            SoundEffectService.instance.playUnawaited(
              UiSoundEffect.copySentence,
            );
          }
        },
        icon: const Icon(Icons.copy, size: 18),
        label: Text(vm.clipboardAutoCopyFailed ? '点击复制' : '复制短句'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ManualCopySentenceField(
            key: const Key('arrival-sentence-text'),
            text: sentence,
            selectForManualCopy: vm.clipboardAutoCopyFailed,
          ),
          if (vm.clipboardAutoCopyFailed)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                '剪贴板受限，文字已自动选中，请点击复制。',
                style: TextStyle(
                  fontSize: 12,
                  color: Color(0xFFEF6C00),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _gateSelector(Task task) {
    final AppThemeSpec spec = AppThemeScope.of(context);
    final GateSelection current =
        GateSelection.tryParse(task.fields.gate) ?? const GateSelection(number: 500);
    final bool hasGate = GateSelection.tryParse(task.fields.gate) != null;
    return Column(
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              '当前：',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            Text(
              hasGate ? current.value : '未选',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w900,
                color: spec.primary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: <Widget>[
            for (final int step in <int>[-10, -1, 1, 10]) ...<Widget>[
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _run(() => vm.setGate(current.step(step).value)),
                  child: Text(step > 0 ? '+$step' : '$step'),
                ),
              ),
              if (step != 10) const SizedBox(width: 6),
            ],
          ],
        ),
        const SizedBox(height: 7),
        Row(
          children: <Widget>[
            for (final String suffix in <String>['', 'A', 'B']) ...<Widget>[
              Expanded(
                child: ChoiceChip(
                  label: Text(suffix.isEmpty ? '无后缀' : suffix),
                  selected: hasGate && current.suffix == suffix,
                  onSelected: (_) => _run(
                    () => vm.setGate(current.withSuffix(suffix).value),
                  ),
                ),
              ),
              if (suffix != 'B') const SizedBox(width: 6),
            ],
          ],
        ),
      ],
    );
  }

  Widget _fieldSummary(Task task) {
    final AppThemeSpec spec = AppThemeScope.of(context);
    final TaskFields fields = task.fields;
    final List<(String, String)> values = <(String, String)>[
      ('航空公司', fields.airline),
      ('航班日期', fields.flightDate),
      ('航班号', fields.flightNo),
      ('机号', fields.aircraftNo),
      (
        '开箱件数',
        fields.baggageCount == null
            ? TaskFields.pendingBaggageLabel
            : fields.baggageCount == 0
            ? '0（未开包检查）'
            : fields.baggageCount!.toString(),
      ),
      ('保障人数', fields.staffCount?.toString() ?? ''),
      ('检查人', fields.securityStaff.join('、')),
      ('承运方', fields.carrierRep),
      ('服务方', fields.groundStaff),
      (
        '检查结果',
        fields.hasNoLuggage ? TaskFields.noLuggageCheckResult : fields.batteryInspectionSentence,
      ),
      ('备注', fields.remark),
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: values
          .map(((String, String) item) {
            final bool warning =
                item.$2.isEmpty ||
                (item.$1 == '开箱件数' && fields.baggageCountPending) ||
                (item.$1 == '航班号' && item.$2.isNotEmpty && !TaskFields.isValidFlightNo(item.$2)) ||
                (item.$1 == '服务方' &&
                    fields.securityStaff.join('、') == fields.groundStaff &&
                    fields.groundStaff.isNotEmpty);
            return Container(
              width: 145,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: warning ? spec.surfaceAlt : spec.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: warning ? spec.warning : spec.border,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    item.$1,
                    style: TextStyle(
                      fontSize: 11,
                      color: spec.muted,
                    ),
                  ),
                  Text(
                    item.$2.isEmpty ? '待确认' : item.$2,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: item.$2.isEmpty ? spec.warning : spec.text,
                    ),
                  ),
                ],
              ),
            );
          })
          .toList(growable: false),
    );
  }

  Widget _batteryCard(Task task) {
    final AppThemeSpec spec = AppThemeScope.of(context);
    final List<BatteryItem> candidates = vm.batteryCandidates;
    final List<BatteryItem> items = task.batteryItems;
    return _card(
      title: '锂电池与违禁物品',
      trailing: TextButton.icon(
        onPressed: _addBatteryItem,
        icon: const Icon(Icons.add, size: 18),
        label: const Text('手动新增'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (candidates.isNotEmpty) ...<Widget>[
            Text(
              '识别候选（勾选确认后才写入检查结果）',
              style: TextStyle(
                color: spec.warning,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 5,
              children: candidates
                  .asMap()
                  .entries
                  .map((entry) {
                    return FilterChip(
                      label: Text(
                        '${entry.value.quantity}${entry.value.unit}${entry.value.name}',
                      ),
                      selected: _selectedBatteryCandidates.contains(entry.key),
                      onSelected: (bool selected) {
                        setState(() {
                          if (selected) {
                            _selectedBatteryCandidates.add(entry.key);
                          } else {
                            _selectedBatteryCandidates.remove(entry.key);
                          }
                        });
                      },
                    );
                  })
                  .toList(growable: false),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () {
                  final List<BatteryItem> selected = <BatteryItem>[
                    ...items,
                    for (final int index in _selectedBatteryCandidates)
                      if (index >= 0 && index < candidates.length) candidates[index],
                  ];
                  setState(_selectedBatteryCandidates.clear);
                  SoundEffectService.instance.playUnawaited(
                    UiSoundEffect.batteryOk,
                  );
                  vm.confirmBatteryCandidates(selected);
                },
                child: const Text('确认勾选候选'),
              ),
            ),
          ],
          if (items.isEmpty)
            const Text(
              '当前按“未检查出锂电池设备（含锂电池设备）”生成。',
            )
          else
            for (int i = 0; i < items.length; i += 1)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.battery_alert_outlined),
                title: Text(items[i].toLedgerText()),
                trailing: IconButton(
                  tooltip: '移除',
                  onPressed: () => vm.removeBatteryItem(i),
                  icon: const Icon(Icons.close),
                ),
              ),
          if (items.isNotEmpty)
            TextFormField(
              key: ValueKey<String>(
                'battery-disposition-${task.batteryDisposition}',
              ),
              initialValue: task.batteryDisposition,
              decoration: const InputDecoration(
                labelText: '处置说明',
                border: OutlineInputBorder(),
              ),
              onFieldSubmitted: vm.setBatteryDisposition,
            ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: spec.surfaceAlt,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '检查结果：${task.checkResult}',
              key: const Key('battery-check-result'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _photosCard(Task task) {
    final AppThemeSpec spec = AppThemeScope.of(context);
    return _card(
      title: '照片与修改记录',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (vm.taskPhotos.any(
            (TaskPhoto photo) => photo.kind == PhotoKind.sign,
          ))
            TextButton(
              onPressed: _retryRecognition,
              child: const Text('重新识别'),
            ),
          TextButton(
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (BuildContext context) {
                  return AuditLogPage(viewModel: vm);
                },
              ),
            ),
            child: const Text('修改记录'),
          ),
          if (vm.taskPhotos.isNotEmpty)
            TextButton(
              onPressed: _clearPhotos,
              child: const Text('清理照片'),
            ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (task.photosCleared && vm.taskPhotos.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                '签单照片已清理',
                style: TextStyle(
                  color: spec.warning,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          if (vm.taskPhotos.isEmpty)
            const Text('暂无照片')
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: vm.taskPhotos
                  .map((TaskPhoto photo) {
                    return SizedBox(
                      width: 96,
                      child: Column(
                        children: <Widget>[
                          Stack(
                            children: <Widget>[
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: StoredPhotoImage(
                                  path: photo.path,
                                  width: 96,
                                  height: 76,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              Positioned(
                                right: 0,
                                top: 0,
                                child: InkWell(
                                  onTap: () => _deletePhoto(photo),
                                  child: Container(
                                    decoration: const BoxDecoration(
                                      color: Colors.black54,
                                      shape: BoxShape.circle,
                                    ),
                                    padding: const EdgeInsets.all(3),
                                    child: const Icon(
                                      Icons.close,
                                      size: 15,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Text(
                            switch (photo.kind) {
                              PhotoKind.sign => '签单',
                              PhotoKind.luggage => '行李',
                              PhotoKind.battery => '锂电池',
                            },
                            style: const TextStyle(fontSize: 11),
                          ),
                        ],
                      ),
                    );
                  })
                  .toList(growable: false),
            ),
        ],
      ),
    );
  }

  Widget _bottomActions() {
    final AppThemeSpec spec = AppThemeScope.of(context);
    final bool noLuggage = vm.task?.fields.hasNoLuggage ?? false;
    return Material(
      elevation: 4,
      color: spec.surface,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        child: Row(
          children: <Widget>[
            if (!noLuggage)
              Expanded(
                child: _BottomAction(
                  label: '行李拍照',
                  icon: Icons.luggage_outlined,
                  onTap: (vm.pickingPhoto || vm.recognizing)
                      ? null
                      : () => _choosePhoto(vm.pickLuggagePhoto),
                ),
              ),
            if (!noLuggage)
              Expanded(
                child: _BottomAction(
                  label: '锂电池拍照',
                  icon: Icons.battery_charging_full,
                  onTap: (vm.pickingPhoto || vm.recognizing)
                      ? null
                      : () => _choosePhoto(vm.pickBatteryPhoto, battery: true),
                ),
              ),
            Expanded(
              child: _BottomAction(
                label: '查看台账',
                icon: Icons.article_outlined,
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (BuildContext context) {
                      return LedgerPreviewPage(viewModel: vm);
                    },
                  ),
                ),
              ),
            ),
            Expanded(
              child: _BottomAction(
                label: '发微信群',
                icon: Icons.send_outlined,
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (BuildContext context) {
                      return GroupSharePage(viewModel: vm);
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BottomAction extends StatelessWidget {
  const _BottomAction({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final AppThemeSpec spec = AppThemeScope.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              icon,
              size: 22,
              color: onTap == null ? Theme.of(context).disabledColor : spec.primary,
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              style: const TextStyle(fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}
