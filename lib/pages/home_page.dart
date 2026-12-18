import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../models/gate_selection.dart';
import '../models/task.dart';
import '../services/ledger_builder.dart';
import '../services/recognition_preferences.dart';
import '../services/settings_service.dart';
import '../services/sound_effect_service.dart';
import '../theme/minecraft_theme.dart';
import '../view_models/task_view_model.dart';
import 'field_edit_sheet.dart';
import 'ledger_preview_page.dart';
import 'settings_page.dart';

class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    required this.viewModel,
    this.settingsService,
    this.recognitionPreferences,
    this.offlineModelAvailable,
  });

  final TaskViewModel viewModel;
  final VisionSettingsStore? settingsService;
  final RecognitionPreferenceStore? recognitionPreferences;
  final Future<bool> Function()? offlineModelAvailable;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (BuildContext context, Widget? child) {
        final LedgerTask? task = viewModel.task;
        return Scaffold(
          body: Stack(
            children: <Widget>[
              const Positioned.fill(
                child: CustomPaint(
                  painter: MinecraftBackdropPainter(),
                ),
              ),
              if (viewModel.initializing)
                const _LoadingView()
              else if (task == null)
                _LoadFailureView(onRetry: viewModel.initialize)
              else
                _HomeWorkbench(
                  viewModel: viewModel,
                  task: task,
                  onPreview: () => _openPreview(context),
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: _GroundDock(
                  onPreview: () => _openPreview(context),
                  onSettings: () => _openSettings(context),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _openPreview(BuildContext context) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) {
          return LedgerPreviewPage(viewModel: viewModel);
        },
      ),
    );
  }

  Future<void> _openSettings(BuildContext context) {
    final VisionSettingsStore store = settingsService ?? SettingsService();
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) {
          return SettingsPage(
            settingsService: store,
            recognitionPreferences: recognitionPreferences,
            offlineModelAvailable: offlineModelAvailable,
          );
        },
      ),
    );
  }
}

class _LoadingView extends StatelessWidget {
  const _LoadingView();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: PixelPanel(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 3),
              ),
              const SizedBox(width: 12),
              Text('正在读取本地台账...', style: pixelText(size: 14)),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoadFailureView extends StatelessWidget {
  const _LoadFailureView({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: PixelPanel(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text('本地台账暂未加载', style: pixelText(size: 18)),
                  const SizedBox(height: 8),
                  Text(
                    '数据不会上传。请重试读取本机数据库。',
                    style: pixelText(
                      size: 12,
                      color: MinecraftColors.textSoft,
                      weight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 14),
                  MinecraftButton(
                    title: '重试加载',
                    icon: Icons.refresh_rounded,
                    height: 64,
                    onPressed: onRetry,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeWorkbench extends StatelessWidget {
  const _HomeWorkbench({
    required this.viewModel,
    required this.task,
    required this.onPreview,
  });

  final TaskViewModel viewModel;
  final LedgerTask task;
  final VoidCallback onPreview;

  @override
  Widget build(BuildContext context) {
    final EdgeInsets viewPadding = MediaQuery.paddingOf(context);
    return SafeArea(
      bottom: false,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final double horizontalPadding = constraints.maxWidth >= 700 ? 22 : 12;
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              8,
              horizontalPadding,
              116 + viewPadding.bottom,
            ),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _TopHeader(task: task),
                    const SizedBox(height: 10),
                    _TimelinePanel(task: task),
                    const SizedBox(height: 10),
                    _CurrentStepPanel(
                      task: task,
                      pickingPhoto: viewModel.pickingPhoto,
                      recognizing: viewModel.recognizing,
                      onNotification: () => _recordNow(
                        context,
                        title: '通知',
                        action: (DateTime at) => viewModel.recordNotification(at: at),
                      ),
                      onArrival: () => _recordNow(
                        context,
                        title: '到岗',
                        action: (DateTime at) => viewModel.recordArrival(at: at),
                      ),
                      onPhoto: () => _showPhotoSourceSheet(context),
                      onRetry: () => _retryRecognition(context),
                      onEditFields: () => _editFields(context),
                      onWithdrawal: () => _recordNow(
                        context,
                        title: '撤岗',
                        action: (DateTime at) => viewModel.recordWithdrawal(at: at),
                      ),
                      onPreview: onPreview,
                    ),
                    const SizedBox(height: 10),
                    _GateSelectorPanel(
                      task: task,
                      onSelect: (GateSelection selection) => _applyGate(context, selection),
                      onCustomInput: () => _editGate(context),
                    ),
                    const SizedBox(height: 10),
                    _TaskTypePanel(
                      current: task.fields.taskType,
                      onSelect: (String value) => _applyTaskType(context, value),
                      onCustomInput: () => _editTaskType(context),
                    ),
                    const SizedBox(height: 10),
                    _PrimaryActions(
                      task: task,
                      pickingPhoto: viewModel.pickingPhoto,
                      recognizing: viewModel.recognizing,
                      onNotification: () => _recordNow(
                        context,
                        title: '通知',
                        action: (DateTime at) => viewModel.recordNotification(at: at),
                      ),
                      onArrival: () => _recordNow(
                        context,
                        title: '到岗',
                        action: (DateTime at) => viewModel.recordArrival(at: at),
                      ),
                      onPhoto: () => _showPhotoSourceSheet(context),
                      onWithdrawal: () => _recordNow(
                        context,
                        title: '撤岗',
                        action: (DateTime at) => viewModel.recordWithdrawal(at: at),
                      ),
                    ),
                    if (task.arrivedAtMillis != null) ...<Widget>[
                      const SizedBox(height: 10),
                      _ArrivalSentencePanel(
                        sentence: viewModel.arrivalSentence(),
                        onCopy: () => _copyArrivalSentence(context),
                      ),
                    ],
                    const SizedBox(height: 10),
                    _StartCheckPanel(
                      task: task,
                      onEdit: task.arrivedAtMillis != null && !task.isWithdrawn
                          ? () => _pickStartCheck(context)
                          : null,
                    ),
                    const SizedBox(height: 12),
                    _PhotoAndFields(
                      task: task,
                      pickingPhoto: viewModel.pickingPhoto,
                      recognizing: viewModel.recognizing,
                      onRetry: () => _retryRecognition(context),
                      onEditFields: () => _editFields(context),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _recordNow(
    BuildContext context, {
    required String title,
    required Future<String> Function(DateTime at) action,
  }) async {
    final int now = DateTime.now().millisecondsSinceEpoch;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return _PixelConfirmDialog(
          title: '确认记录$title时间',
          message:
              '将取手机当前时间 ${formatHHmm(now)}（${formatHm(now)}）'
              '记录为$title时间。确定继续吗？',
        );
      },
    );
    if (confirmed != true || !context.mounted) {
      return;
    }
    await _runAction(
      context,
      () => action(DateTime.fromMillisecondsSinceEpoch(now)),
    );
  }

  Future<void> _pickStartCheck(BuildContext context) async {
    final int? arrived = task.arrivedAtMillis;
    if (arrived == null) {
      return;
    }
    final int initialMillis =
        task.startCheckAtMillis ?? arrived + const Duration(minutes: 2).inMilliseconds;
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(
        DateTime.fromMillisecondsSinceEpoch(initialMillis),
      ),
      helpText: '选择开始检查时间',
      confirmText: '确认',
      cancelText: '取消',
    );
    if (picked == null || !context.mounted) {
      return;
    }
    await _runAction(
      context,
      () => viewModel.setStartCheck(
        DateTime(2000, 1, 1, picked.hour, picked.minute),
      ),
    );
  }

  Future<void> _editGate(BuildContext context) async {
    final GateSelection initial =
        GateSelection.tryParse(task.fields.gate) ??
        const GateSelection(number: GateSelection.defaultNumber);
    final TextEditingController controller = TextEditingController(
      text: initial.value,
    );
    String? error;
    final String? result = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) {
        return _PixelInputDialog(
          title: '手动输入机位',
          hint: '500–599，可加 A 或 B',
          controller: controller,
          errorText: error,
          inputFormatters: const <TextInputFormatter>[],
          onChanged: (String value) {
            if (error != null) {
              error = null;
              (dialogContext as Element).markNeedsBuild();
            }
          },
          onCancel: () => Navigator.of(dialogContext).pop(),
          onConfirm: () {
            final GateSelection? parsed = GateSelection.tryParse(
              controller.text,
            );
            if (parsed == null) {
              error = '请输入 500–599，后缀仅支持无、A、B';
              (dialogContext as Element).markNeedsBuild();
              return;
            }
            Navigator.of(dialogContext).pop(parsed.value);
          },
        );
      },
    );
    controller.dispose();
    if (result == null || !context.mounted) {
      return;
    }
    await _applyGate(
      context,
      GateSelection.tryParse(result)!,
    );
  }

  Future<void> _editTaskType(BuildContext context) async {
    final TextEditingController controller = TextEditingController(
      text: task.fields.taskType,
    );
    String? error;
    final String? result = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) {
        return _PixelInputDialog(
          title: '自定义任务类型',
          hint: '例如：登机口行李延伸服务',
          controller: controller,
          errorText: error,
          inputFormatters: const <TextInputFormatter>[],
          onChanged: (String value) {
            if (error != null) {
              error = null;
              (dialogContext as Element).markNeedsBuild();
            }
          },
          onCancel: () => Navigator.of(dialogContext).pop(),
          onConfirm: () {
            final String value = controller.text.trim();
            if (value.isEmpty) {
              error = '任务类型不能为空';
              (dialogContext as Element).markNeedsBuild();
              return;
            }
            Navigator.of(dialogContext).pop(value);
          },
        );
      },
    );
    controller.dispose();
    if (result == null || !context.mounted) {
      return;
    }
    await _applyTaskType(context, result);
  }

  Future<void> _applyGate(
    BuildContext context,
    GateSelection selection,
  ) async {
    if (task.fields.gate == selection.value) {
      return;
    }
    await _runAction(
      context,
      () => viewModel.setGate(selection.value),
    );
  }

  Future<void> _applyTaskType(BuildContext context, String value) async {
    if (task.fields.taskType == value) {
      return;
    }
    await _runAction(
      context,
      () => viewModel.setTaskType(value),
    );
  }

  Future<void> _copyArrivalSentence(BuildContext context) {
    return _runAction(context, viewModel.copyArrivalSentence);
  }

  Future<void> _showPhotoSourceSheet(BuildContext context) async {
    final ImageSource? source = await showModalBottomSheet<ImageSource>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(14, 18, 14, 14),
          child: PixelPanel(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text('选择签单照片', style: pixelText(size: 18)),
                    ),
                    IconButton(
                      tooltip: '关闭',
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                MinecraftButton(
                  title: '拍照',
                  subtitle: '调用手机相机拍摄签单',
                  icon: Icons.camera_alt_rounded,
                  height: 88,
                  color: MinecraftColors.grass,
                  onPressed: () => Navigator.of(sheetContext).pop(ImageSource.camera),
                ),
                const SizedBox(height: 10),
                MinecraftButton(
                  title: '从相册选择',
                  subtitle: '选择已经拍好的签单照片',
                  icon: Icons.photo_library_rounded,
                  height: 88,
                  color: MinecraftColors.stoneDark,
                  onPressed: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (source == null || !context.mounted) {
      return;
    }
    await _runAction(
      context,
      () async {
        final bool picked = await viewModel.pickPhotoAndRecognize(source);
        if (!picked) {
          return '';
        }
        return viewModel.task?.recognitionStatus == RecognitionStatus.recognized
            ? '照片已保存本地，签单信息已识别并回填'
            : '照片已保存本地，识别待重试，不影响撤岗和台账';
      },
      showEmptyAsSnack: false,
    );
  }

  Future<void> _retryRecognition(BuildContext context) {
    return _runAction(
      context,
      () async {
        await viewModel.retryRecognition();
        return viewModel.task?.recognitionStatus == RecognitionStatus.recognized
            ? '签单识别完成，已回填到可编辑表单'
            : '识别仍未成功，照片与待识别状态已保留';
      },
    );
  }

  Future<void> _editFields(BuildContext context) async {
    final TaskFields? updated = await FieldEditSheet.show(
      context,
      initial: task.fields,
    );
    if (updated == null || !context.mounted) {
      return;
    }
    await _runAction(
      context,
      () async {
        final bool gateOrTypeChanged =
            updated.gate != task.fields.gate || updated.taskType != task.fields.taskType;
        final bool copied = await viewModel.applyFields(updated);
        if (gateOrTypeChanged && task.arrivedAtMillis != null) {
          return copied ? '短句已更新并复制' : '签单信息已保存；自动复制失败，请手动复制';
        }
        return updated.gate == task.fields.gate ? '签单信息已保存' : '签单信息已保存；机位字段已同步到台账';
      },
    );
  }

  Future<void> _runAction(
    BuildContext context,
    Future<String> Function() action, {
    bool showEmptyAsSnack = false,
  }) async {
    try {
      final String message = await action();
      if (!context.mounted || (message.isEmpty && !showEmptyAsSnack)) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message.isEmpty ? '操作已取消' : message)),
      );
    } on TaskOperationException catch (error) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: MinecraftColors.dangerDark,
          content: Text(error.message),
        ),
      );
    } catch (error) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: MinecraftColors.dangerDark,
          content: Text('操作失败：$error'),
        ),
      );
    }
  }
}

class _TopHeader extends StatelessWidget {
  const _TopHeader({required this.task});

  final LedgerTask task;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                '机场安检台账',
                style:
                    pixelText(
                      size: 23,
                      color: MinecraftColors.white,
                    ).copyWith(
                      shadows: const <Shadow>[
                        Shadow(color: Color(0xB0000000), offset: Offset(2, 2)),
                      ],
                    ),
              ),
              const SizedBox(height: 2),
              Text(
                '现场单手快录 · 数据仅存本机',
                style:
                    pixelText(
                      size: 11,
                      color: MinecraftColors.white,
                      weight: FontWeight.w700,
                    ).copyWith(
                      shadows: const <Shadow>[
                        Shadow(color: Color(0x99000000), offset: Offset(1, 1)),
                      ],
                    ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: task.isWithdrawn ? MinecraftColors.grass : MinecraftColors.panel,
            border: Border.all(color: MinecraftColors.border, width: 3),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                color: Color(0x66000000),
                offset: Offset(0, 3),
                blurRadius: 0,
              ),
            ],
          ),
          child: Text(
            task.statusLabel,
            style: pixelText(
              size: 12,
              color: task.isWithdrawn ? MinecraftColors.white : MinecraftColors.text,
            ),
          ),
        ),
      ],
    );
  }
}

class _PixelTimelineEntry {
  const _PixelTimelineEntry({
    required this.label,
    required this.time,
    required this.completed,
    required this.active,
  });

  final String label;
  final String time;
  final bool completed;
  final bool active;
}

class _TimelinePanel extends StatelessWidget {
  const _TimelinePanel({required this.task});

  final LedgerTask task;

  String _time(int? value) => value == null ? '--' : formatHHmm(value);

  @override
  Widget build(BuildContext context) {
    final bool notified = task.notifiedAtMillis != null;
    final bool arrived = task.arrivedAtMillis != null;
    final bool started = task.startCheckAtMillis != null;
    final bool withdrawn = task.withdrawAtMillis != null;
    final List<_PixelTimelineEntry> entries = <_PixelTimelineEntry>[
      _PixelTimelineEntry(
        label: '通知',
        time: _time(task.notifiedAtMillis),
        completed: notified,
        active: !notified,
      ),
      _PixelTimelineEntry(
        label: '到岗',
        time: _time(task.arrivedAtMillis),
        completed: arrived,
        active: notified && !arrived,
      ),
      _PixelTimelineEntry(
        label: '开始',
        time: _time(task.startCheckAtMillis),
        completed: started,
        active: arrived && !started,
      ),
      _PixelTimelineEntry(
        label: '完毕',
        time: _time(task.checkCompleteAtMillis),
        completed: withdrawn,
        active: false,
      ),
      _PixelTimelineEntry(
        label: '撤岗',
        time: _time(task.withdrawAtMillis),
        completed: withdrawn,
        active: started && !withdrawn && arrived,
      ),
    ];

    return PixelPanel(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '任务进度 · ${task.fields.taskType}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: pixelText(size: 14),
                ),
              ),
              Text(
                '自动保存',
                style: pixelText(
                  size: 10,
                  color: MinecraftColors.grassDark,
                  weight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _PixelTimeline(entries: entries),
        ],
      ),
    );
  }
}

class _PixelTimeline extends StatelessWidget {
  const _PixelTimeline({required this.entries});

  final List<_PixelTimelineEntry> entries;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 64,
      child: CustomPaint(
        painter: _TimelineConnectorPainter(entries),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: entries
              .map((_PixelTimelineEntry entry) {
                final Color fill = entry.completed
                    ? MinecraftColors.grassLight
                    : entry.active
                    ? MinecraftColors.cyan
                    : MinecraftColors.stone;
                return Expanded(
                  child: Column(
                    children: <Widget>[
                      const SizedBox(height: 1),
                      Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: fill,
                          border: Border.all(
                            color: MinecraftColors.border,
                            width: 3,
                          ),
                          boxShadow: const <BoxShadow>[
                            BoxShadow(
                              color: Color(0x55000000),
                              offset: Offset(2, 2),
                              blurRadius: 0,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(entry.label, style: pixelText(size: 11)),
                      const SizedBox(height: 1),
                      Text(
                        entry.time,
                        style: pixelText(
                          size: 11,
                          color: entry.completed || entry.active
                              ? MinecraftColors.text
                              : MinecraftColors.textSoft,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                );
              })
              .toList(growable: false),
        ),
      ),
    );
  }
}

class _TimelineConnectorPainter extends CustomPainter {
  const _TimelineConnectorPainter(this.entries);

  final List<_PixelTimelineEntry> entries;

  @override
  void paint(Canvas canvas, Size size) {
    if (entries.length < 2) {
      return;
    }
    final double segmentWidth = size.width / entries.length;
    const double y = 10;
    for (int index = 0; index < entries.length - 1; index += 1) {
      final double start = segmentWidth * index + segmentWidth / 2;
      final double end = segmentWidth * (index + 1) + segmentWidth / 2;
      final bool reached = entries[index + 1].completed;
      final Color color = reached ? MinecraftColors.grassDark : MinecraftColors.stoneDark;
      canvas.drawRect(
        Rect.fromLTRB(start, y - 3, end, y + 3),
        Paint()..color = MinecraftColors.border,
      );
      canvas.drawRect(
        Rect.fromLTRB(start, y - 1.5, end, y + 1.5),
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TimelineConnectorPainter oldDelegate) {
    for (int index = 0; index < entries.length; index += 1) {
      if (oldDelegate.entries[index].completed != entries[index].completed ||
          oldDelegate.entries[index].active != entries[index].active) {
        return true;
      }
    }
    return false;
  }
}

class _CurrentStepPanel extends StatelessWidget {
  const _CurrentStepPanel({
    required this.task,
    required this.pickingPhoto,
    required this.recognizing,
    required this.onNotification,
    required this.onArrival,
    required this.onPhoto,
    required this.onRetry,
    required this.onEditFields,
    required this.onWithdrawal,
    required this.onPreview,
  });

  final LedgerTask task;
  final bool pickingPhoto;
  final bool recognizing;
  final VoidCallback onNotification;
  final VoidCallback onArrival;
  final VoidCallback onPhoto;
  final VoidCallback onRetry;
  final VoidCallback onEditFields;
  final VoidCallback onWithdrawal;
  final VoidCallback onPreview;

  _CurrentAction _currentAction() {
    if (task.isWithdrawn) {
      return _CurrentAction(
        step: '完成',
        title: '本班台账已完成',
        detail: '到台账预览核对内容，再复制或分享。',
        icon: Icons.task_alt_rounded,
        color: MinecraftColors.grass,
        primaryLabel: '打开台账预览',
        onPrimary: onPreview,
      );
    }
    if (pickingPhoto) {
      return const _CurrentAction(
        step: '03',
        title: '正在获取签单照片',
        detail: '照片会先保存到手机；不会阻塞后续撤岗。',
        icon: Icons.photo_camera_rounded,
        color: Color(0xFFA66D27),
        primaryLabel: '正在获取照片...',
        primaryEnabled: false,
      );
    }
    if (recognizing || task.recognitionStatus == RecognitionStatus.recognizing) {
      return const _CurrentAction(
        step: '03',
        title: 'PP-OCRv5 离线识别中',
        detail: '无需联网。现在可以继续记录时间，最多等待 8 秒。',
        icon: Icons.document_scanner_rounded,
        color: MinecraftColors.cyan,
        primaryLabel: '正在离线识别...',
        primaryEnabled: false,
      );
    }
    if (task.notifiedAtMillis == null) {
      return _CurrentAction(
        step: '01',
        title: '记录通知时间',
        detail: '接到调度通知后点一下，系统取手机当前时间。',
        icon: Icons.notifications_active_rounded,
        color: MinecraftColors.cyan,
        primaryLabel: '确认通知时间',
        onPrimary: onNotification,
      );
    }
    if (task.arrivedAtMillis == null) {
      return _CurrentAction(
        step: '02',
        title: '记录到岗时间',
        detail: '确认后自动复制到岗短句，并预填开始检查时间。',
        icon: Icons.location_on_rounded,
        color: MinecraftColors.grass,
        primaryLabel: '确认到岗时间',
        onPrimary: onArrival,
      );
    }
    if (!task.hasPhoto) {
      return _CurrentAction(
        step: '03',
        title: '拍摄或选择签单',
        detail: '照片先存本机，再使用内置 PP-OCRv5 完全离线识别。',
        icon: Icons.document_scanner_rounded,
        color: const Color(0xFFA66D27),
        primaryLabel: '打开拍照 / 相册',
        onPrimary: onPhoto,
      );
    }
    if (task.recognitionStatus == RecognitionStatus.pending) {
      return _CurrentAction(
        step: '03',
        title: '核对签单信息',
        detail: '自动识别未完成，可重试，也可直接进入表单人工修正。',
        icon: Icons.fact_check_rounded,
        color: MinecraftColors.danger,
        primaryLabel: '重试识别',
        onPrimary: onRetry,
        secondaryLabel: '人工修正',
        onSecondary: onEditFields,
      );
    }
    return _CurrentAction(
      step: '04',
      title: '核对信息并记录撤岗',
      detail: '检查完毕后确认撤岗，系统自动按提前 2 分钟计算完毕时间。',
      icon: Icons.logout_rounded,
      color: MinecraftColors.danger,
      primaryLabel: '确认撤岗时间',
      onPrimary: onWithdrawal,
      secondaryLabel: '修正签单',
      onSecondary: onEditFields,
    );
  }

  @override
  Widget build(BuildContext context) {
    final _CurrentAction action = _currentAction();
    return PixelPanel(
      fill: const Color(0xFFFFF8DF),
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: action.color,
                  border: Border.all(
                    color: MinecraftColors.border,
                    width: 3,
                  ),
                ),
                alignment: Alignment.center,
                child: Icon(
                  action.icon,
                  size: 25,
                  color: MinecraftColors.white,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '下一步 · ${action.step}',
                      key: const Key('current-step-label'),
                      style: pixelText(
                        size: 10,
                        color: action.color,
                        weight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      action.title,
                      key: const Key('current-step-title'),
                      style: pixelText(size: 15),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      action.detail,
                      key: const Key('current-step-detail'),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: pixelText(
                        size: 10,
                        color: MinecraftColors.textSoft,
                        weight: FontWeight.w600,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (action.secondaryLabel != null) ...<Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: MinecraftButton(
                    key: const Key('current-step-primary'),
                    title: action.primaryLabel,
                    icon: Icons.arrow_forward_rounded,
                    height: 54,
                    compact: true,
                    color: action.color,
                    enabled: action.primaryEnabled,
                    onPressed: action.onPrimary,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: MinecraftButton(
                    key: const Key('current-step-secondary'),
                    title: action.secondaryLabel!,
                    icon: Icons.edit_rounded,
                    height: 54,
                    compact: true,
                    color: MinecraftColors.stoneDark,
                    onPressed: action.onSecondary,
                  ),
                ),
              ],
            ),
          ] else
            MinecraftButton(
              key: const Key('current-step-primary'),
              title: action.primaryLabel,
              icon: action.primaryEnabled
                  ? Icons.arrow_forward_rounded
                  : Icons.hourglass_top_rounded,
              height: 54,
              compact: true,
              color: action.color,
              enabled: action.primaryEnabled,
              onPressed: action.onPrimary,
            ),
        ],
      ),
    );
  }
}

class _CurrentAction {
  const _CurrentAction({
    required this.step,
    required this.title,
    required this.detail,
    required this.icon,
    required this.color,
    required this.primaryLabel,
    this.onPrimary,
    this.primaryEnabled = true,
    this.secondaryLabel,
    this.onSecondary,
  });

  final String step;
  final String title;
  final String detail;
  final IconData icon;
  final Color color;
  final String primaryLabel;
  final VoidCallback? onPrimary;
  final bool primaryEnabled;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;
}

class _GateSelectorPanel extends StatelessWidget {
  const _GateSelectorPanel({
    required this.task,
    required this.onSelect,
    required this.onCustomInput,
  });

  final LedgerTask task;
  final ValueChanged<GateSelection> onSelect;
  final VoidCallback onCustomInput;

  @override
  Widget build(BuildContext context) {
    final GateSelection selection =
        GateSelection.tryParse(task.fields.gate) ??
        const GateSelection(number: GateSelection.defaultNumber);
    return PixelPanel(
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text('机位快捷选择', style: pixelText(size: 15)),
              ),
              Text(
                '点击数字手动输入',
                style: pixelText(
                  size: 9.5,
                  color: MinecraftColors.textSoft,
                  weight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Semantics(
            button: true,
            label: '当前机位 ${selection.value}，点击手动输入',
            child: GestureDetector(
              key: const Key('gate-display'),
              behavior: HitTestBehavior.opaque,
              onTap: onCustomInput,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 7),
                decoration: BoxDecoration(
                  color: const Color(0xFFDDF5FF),
                  border: Border.all(
                    color: MinecraftColors.border,
                    width: 3,
                  ),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(
                      color: Color(0x44000000),
                      offset: Offset(0, 3),
                      blurRadius: 0,
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: Column(
                  children: <Widget>[
                    Text(
                      '当前机位',
                      style: pixelText(
                        size: 10,
                        color: MinecraftColors.textSoft,
                        weight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      selection.value,
                      style: pixelText(
                        size: 40,
                        color: MinecraftColors.grassDark,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 9),
          Row(
            children: <Widget>[
              Expanded(
                child: MinecraftButton(
                  key: const Key('gate-step-minus10'),
                  title: '-10',
                  height: 50,
                  compact: true,
                  color: MinecraftColors.stoneDark,
                  soundEffect: UiSoundEffect.woodDig,
                  onPressed: () => onSelect(selection.step(-10)),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: MinecraftButton(
                  key: const Key('gate-step-minus1'),
                  title: '-1',
                  height: 50,
                  compact: true,
                  color: MinecraftColors.stoneDark,
                  soundEffect: UiSoundEffect.woodDig,
                  onPressed: () => onSelect(selection.step(-1)),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: MinecraftButton(
                  key: const Key('gate-step-plus1'),
                  title: '+1',
                  height: 50,
                  compact: true,
                  color: MinecraftColors.stoneDark,
                  soundEffect: UiSoundEffect.woodDig,
                  onPressed: () => onSelect(selection.step(1)),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: MinecraftButton(
                  key: const Key('gate-step-plus10'),
                  title: '+10',
                  height: 50,
                  compact: true,
                  color: MinecraftColors.stoneDark,
                  soundEffect: UiSoundEffect.woodDig,
                  onPressed: () => onSelect(selection.step(10)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: _GateSuffixButton(
                  key: const Key('gate-suffix-none'),
                  label: '无',
                  selected: selection.suffix.isEmpty,
                  onPressed: () => onSelect(selection.withSuffix('')),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _GateSuffixButton(
                  key: const Key('gate-suffix-a'),
                  label: 'A',
                  selected: selection.suffix == 'A',
                  onPressed: () => onSelect(selection.withSuffix('A')),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _GateSuffixButton(
                  key: const Key('gate-suffix-b'),
                  label: 'B',
                  selected: selection.suffix == 'B',
                  onPressed: () => onSelect(selection.withSuffix('B')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GateSuffixButton extends StatelessWidget {
  const _GateSuffixButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return MinecraftButton(
      title: label,
      height: 49,
      compact: true,
      color: selected ? MinecraftColors.grass : MinecraftColors.stone,
      onPressed: onPressed,
    );
  }
}

class _TaskTypePanel extends StatelessWidget {
  const _TaskTypePanel({
    required this.current,
    required this.onSelect,
    required this.onCustomInput,
  });

  static const String extensionType = '登机口行李延伸服务';

  final String current;
  final ValueChanged<String> onSelect;
  final VoidCallback onCustomInput;

  @override
  Widget build(BuildContext context) {
    return PixelPanel(
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('任务类型', style: pixelText(size: 15)),
          const SizedBox(height: 3),
          Text(
            '当前：$current',
            style: pixelText(
              size: 11,
              color: MinecraftColors.textSoft,
              weight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 9),
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final bool twoColumns = constraints.maxWidth >= 340;
              final double width = twoColumns
                  ? (constraints.maxWidth - 8) / 2
                  : constraints.maxWidth;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  SizedBox(
                    width: width,
                    child: MinecraftButton(
                      key: const Key('task-type-overflow'),
                      title: TaskFields.defaultTaskType,
                      height: 56,
                      compact: true,
                      color: current == TaskFields.defaultTaskType
                          ? MinecraftColors.grass
                          : MinecraftColors.stone,
                      onPressed: () => onSelect(TaskFields.defaultTaskType),
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: MinecraftButton(
                      key: const Key('task-type-extension'),
                      title: extensionType,
                      height: 56,
                      compact: true,
                      color: current == extensionType
                          ? MinecraftColors.grass
                          : MinecraftColors.stone,
                      onPressed: () => onSelect(extensionType),
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: MinecraftButton(
                      key: const Key('task-type-custom'),
                      title: '自定义...',
                      height: 56,
                      compact: true,
                      color: MinecraftColors.stoneDark,
                      onPressed: onCustomInput,
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _PrimaryActions extends StatelessWidget {
  const _PrimaryActions({
    required this.task,
    required this.pickingPhoto,
    required this.recognizing,
    required this.onNotification,
    required this.onArrival,
    required this.onPhoto,
    required this.onWithdrawal,
  });

  final LedgerTask task;
  final bool pickingPhoto;
  final bool recognizing;
  final VoidCallback onNotification;
  final VoidCallback onArrival;
  final VoidCallback onPhoto;
  final VoidCallback onWithdrawal;

  String _timeText(
    int? millis, {
    required String pendingText,
    required String donePrefix,
  }) {
    return millis == null ? pendingText : '$donePrefix ${formatHHmm(millis)}';
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final int columns;
        if (constraints.maxWidth >= 850) {
          columns = 4;
        } else if (constraints.maxWidth >= 300) {
          columns = 2;
        } else {
          columns = 1;
        }
        const double spacing = 10;
        final double width = (constraints.maxWidth - spacing * (columns - 1)) / columns;
        final bool photoBusy = pickingPhoto || recognizing;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: <Widget>[
            SizedBox(
              width: width,
              child: MinecraftButton(
                key: const Key('action-notification'),
                title: '通知时间',
                subtitle: _timeText(
                  task.notifiedAtMillis,
                  pendingText: '① 点击记录当前时间',
                  donePrefix: '① 已记录',
                ),
                icon: Icons.notifications_active_rounded,
                height: 98,
                color: MinecraftColors.cyan,
                enabled: task.notifiedAtMillis == null,
                soundEffect: UiSoundEffect.stoneDig,
                onPressed: onNotification,
              ),
            ),
            SizedBox(
              width: width,
              child: MinecraftButton(
                key: const Key('action-arrival'),
                title: '到岗时间',
                subtitle: _timeText(
                  task.arrivedAtMillis,
                  pendingText: task.notifiedAtMillis == null ? '② 等待记录通知' : '② 确认后自动复制短句',
                  donePrefix: '② 已记录',
                ),
                icon: Icons.location_on_rounded,
                height: 98,
                color: MinecraftColors.grass,
                enabled: task.notifiedAtMillis != null && task.arrivedAtMillis == null,
                soundEffect: UiSoundEffect.woodDig,
                onPressed: onArrival,
              ),
            ),
            SizedBox(
              width: width,
              child: MinecraftButton(
                key: const Key('action-photo'),
                title: '拍签单识别',
                subtitle: pickingPhoto
                    ? '③ 正在获取照片'
                    : recognizing
                    ? '③ 正在离线识别'
                    : '③ 相机 / 相册 · 离线识别',
                icon: Icons.document_scanner_rounded,
                height: 98,
                color: const Color(0xFFA66D27),
                enabled: !photoBusy,
                soundEffect: UiSoundEffect.chestOpen,
                onPressed: onPhoto,
              ),
            ),
            SizedBox(
              width: width,
              child: MinecraftButton(
                key: const Key('action-withdrawal'),
                title: '撤岗时间',
                subtitle: task.isWithdrawn
                    ? '④ 已记录 ${formatHHmm(task.withdrawAtMillis!)}'
                    : task.startCheckAtMillis == null
                    ? '④ 等待记录到岗'
                    : '④ 撤岗后自动减 2 分钟',
                icon: Icons.logout_rounded,
                height: 98,
                color: MinecraftColors.danger,
                enabled: task.startCheckAtMillis != null && !task.isWithdrawn,
                soundEffect: UiSoundEffect.stoneDig,
                onPressed: onWithdrawal,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ArrivalSentencePanel extends StatelessWidget {
  const _ArrivalSentencePanel({
    required this.sentence,
    required this.onCopy,
  });

  final String sentence;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    return PixelPanel(
      fill: const Color(0xFFDDF5FF),
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(
                Icons.content_copy_rounded,
                size: 17,
                color: MinecraftColors.grassDark,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '到岗短句',
                  style: pixelText(
                    size: 14,
                    color: MinecraftColors.grassDark,
                  ),
                ),
              ),
              Text(
                '确认后已自动复制',
                style: pixelText(
                  size: 9.5,
                  color: MinecraftColors.textSoft,
                  weight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: MinecraftColors.white,
              border: Border.all(
                color: MinecraftColors.border,
                width: 2,
              ),
            ),
            child: SelectableText(
              sentence,
              key: const Key('arrival-sentence-text'),
              style: pixelText(
                size: 13,
                height: 1.55,
                weight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 9),
          Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              width: 104,
              child: MinecraftButton(
                key: const Key('copy-arrival-sentence'),
                title: '复制',
                icon: Icons.copy_rounded,
                height: 48,
                compact: true,
                color: MinecraftColors.stoneDark,
                onPressed: onCopy,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StartCheckPanel extends StatelessWidget {
  const _StartCheckPanel({
    required this.task,
    required this.onEdit,
  });

  final LedgerTask task;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final int? start = task.startCheckAtMillis;
    return PixelPanel(
      fill: MinecraftColors.panelAlt,
      padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
      child: Row(
        children: <Widget>[
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: MinecraftColors.gold,
              border: Border.all(
                color: MinecraftColors.border,
                width: 2.5,
              ),
            ),
            child: const Icon(
              Icons.play_arrow_rounded,
              color: MinecraftColors.white,
              size: 23,
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('开始检查时间', style: pixelText(size: 13)),
                const SizedBox(height: 1),
                Text(
                  '到岗 +2 分钟预填，可手动修改',
                  maxLines: 2,
                  style: pixelText(
                    size: 9.5,
                    color: MinecraftColors.textSoft,
                    weight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          Text(
            start == null ? '--' : formatHHmm(start),
            style: pixelText(
              size: 24,
              color: MinecraftColors.grassDark,
            ),
          ),
          IconButton(
            tooltip: '修改开始检查时间',
            onPressed: onEdit,
            icon: const Icon(Icons.edit_rounded),
            color: MinecraftColors.grassDark,
          ),
        ],
      ),
    );
  }
}

class _PhotoAndFields extends StatelessWidget {
  const _PhotoAndFields({
    required this.task,
    required this.pickingPhoto,
    required this.recognizing,
    required this.onRetry,
    required this.onEditFields,
  });

  final LedgerTask task;
  final bool pickingPhoto;
  final bool recognizing;
  final VoidCallback onRetry;
  final VoidCallback onEditFields;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final Widget photo = _RecognitionPanel(
          task: task,
          pickingPhoto: pickingPhoto,
          recognizing: recognizing,
          onRetry: onRetry,
        );
        final Widget fields = _FieldsPanel(
          task: task,
          onEdit: onEditFields,
        );
        if (constraints.maxWidth >= 820) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(child: photo),
              const SizedBox(width: 12),
              Expanded(child: fields),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            photo,
            const SizedBox(height: 12),
            fields,
          ],
        );
      },
    );
  }
}

class _RecognitionPanel extends StatelessWidget {
  const _RecognitionPanel({
    required this.task,
    required this.pickingPhoto,
    required this.recognizing,
    required this.onRetry,
  });

  final LedgerTask task;
  final bool pickingPhoto;
  final bool recognizing;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final bool busy =
        pickingPhoto || recognizing || task.recognitionStatus == RecognitionStatus.recognizing;
    final String? photoPath = task.photoPath;
    final bool canPreview = photoPath != null && File(photoPath).existsSync();
    return PixelPanel(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text('签单照片与识别', style: pixelText(size: 15)),
              ),
              _RecognitionStatusBadge(status: task.recognitionStatus),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            '先保存本地，再发起 8 秒限时识别',
            style: pixelText(
              size: 9.5,
              color: MinecraftColors.textSoft,
              weight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 9),
          AspectRatio(
            aspectRatio: 16 / 8,
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFFE7E2D4),
                border: Border.all(
                  color: MinecraftColors.border,
                  width: 3,
                ),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  if (canPreview)
                    Image.file(
                      File(photoPath),
                      fit: BoxFit.cover,
                      errorBuilder:
                          (
                            BuildContext context,
                            Object error,
                            StackTrace? stackTrace,
                          ) {
                            return const _PhotoPlaceholder();
                          },
                    )
                  else
                    _PhotoPlaceholder(
                      hasMissingFile: task.hasPhoto && photoPath != null,
                    ),
                  if (task.hasPhoto && !busy)
                    Positioned(
                      left: 7,
                      bottom: 7,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: MinecraftColors.grassDark,
                          border: Border.all(
                            color: MinecraftColors.border,
                            width: 2,
                          ),
                        ),
                        child: Text(
                          '已保存本地',
                          style: pixelText(
                            size: 9.5,
                            color: MinecraftColors.white,
                          ),
                        ),
                      ),
                    ),
                  if (busy)
                    ColoredBox(
                      color: const Color(0xB8000000),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                strokeWidth: 3,
                                color: MinecraftColors.white,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              pickingPhoto ? '正在获取照片...' : '正在识别，可继续记录时间',
                              textAlign: TextAlign.center,
                              style: pixelText(
                                size: 11,
                                color: MinecraftColors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (task.recognitionStatus == RecognitionStatus.pending) ...<Widget>[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: const Color(0xFFFFDDD4),
                border: Border.all(
                  color: MinecraftColors.danger,
                  width: 2,
                ),
              ),
              child: Text(
                task.recognitionError ?? '识别待重试，不影响撤岗和台账保存',
                style: pixelText(
                  size: 10.5,
                  color: MinecraftColors.dangerDark,
                  weight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: SizedBox(
                width: 110,
                child: MinecraftButton(
                  title: '重试识别',
                  height: 48,
                  compact: true,
                  color: MinecraftColors.stoneDark,
                  enabled: task.hasPhoto && !busy,
                  onPressed: onRetry,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PhotoPlaceholder extends StatelessWidget {
  const _PhotoPlaceholder({this.hasMissingFile = false});

  final bool hasMissingFile;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        const Icon(
          Icons.document_scanner_outlined,
          size: 38,
          color: MinecraftColors.stoneDark,
        ),
        const SizedBox(height: 7),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            hasMissingFile ? '照片路径已保留，本地文件暂不可预览' : '拍摄或选择签单照片',
            textAlign: TextAlign.center,
            style: pixelText(
              size: 10.5,
              color: MinecraftColors.textSoft,
              weight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _RecognitionStatusBadge extends StatelessWidget {
  const _RecognitionStatusBadge({required this.status});

  final RecognitionStatus status;

  @override
  Widget build(BuildContext context) {
    final (String label, Color color) = switch (status) {
      RecognitionStatus.recognizing => ('识别中', MinecraftColors.cyan),
      RecognitionStatus.recognized => ('已回填', MinecraftColors.grass),
      RecognitionStatus.pending => ('待识别', MinecraftColors.danger),
      RecognitionStatus.idle => ('未识别', MinecraftColors.stone),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        border: Border.all(color: MinecraftColors.border, width: 2),
      ),
      child: Text(
        label,
        style: pixelText(size: 9.5, color: MinecraftColors.white),
      ),
    );
  }
}

class _FieldsPanel extends StatelessWidget {
  const _FieldsPanel({
    required this.task,
    required this.onEdit,
  });

  final LedgerTask task;
  final VoidCallback onEdit;

  String _value(String input) => input.trim().isEmpty ? '待识别' : input.trim();

  @override
  Widget build(BuildContext context) {
    final TaskFields fields = task.fields;
    final List<(String, String)> values = <(String, String)>[
      ('登机口', _value(fields.gate)),
      ('航班号', _value(fields.flightNo)),
      ('机号', _value(fields.aircraftNo)),
      ('航空公司', _value(fields.airline)),
      ('承运方', _value(fields.carrierRep)),
      ('开箱件数', '${fields.baggageCount} 件'),
      (
        '检查人',
        fields.securityStaff.isEmpty ? '待识别' : fields.securityStaff.join('、'),
      ),
      ('保障人数', '${fields.staffCount} 人'),
    ];
    return PixelPanel(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('签单信息', style: pixelText(size: 15)),
          const SizedBox(height: 3),
          Text(
            '识别结果进入可编辑表单，件数允许人工覆盖',
            style: pixelText(
              size: 9.5,
              color: MinecraftColors.textSoft,
              weight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final int columns = constraints.maxWidth >= 620 ? 3 : 2;
              const double spacing = 7;
              final double width = (constraints.maxWidth - spacing * (columns - 1)) / columns;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: values
                    .map(((String, String) item) {
                      return SizedBox(
                        width: width,
                        child: _FieldTile(label: item.$1, value: item.$2),
                      );
                    })
                    .toList(growable: false),
              );
            },
          ),
          const SizedBox(height: 10),
          MinecraftButton(
            key: const Key('edit-sign-fields'),
            title: '修正签单信息',
            icon: Icons.edit_note_rounded,
            height: 54,
            compact: true,
            color: MinecraftColors.stoneDark,
            onPressed: onEdit,
          ),
        ],
      ),
    );
  }
}

class _FieldTile extends StatelessWidget {
  const _FieldTile({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFFEEE4C9),
        border: Border.all(
          color: MinecraftColors.border.withValues(alpha: 0.55),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Text(
            label,
            style: pixelText(
              size: 9,
              color: MinecraftColors.textSoft,
              weight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: pixelText(size: 11),
          ),
        ],
      ),
    );
  }
}

class _GroundDock extends StatelessWidget {
  const _GroundDock({
    required this.onPreview,
    required this.onSettings,
  });

  final VoidCallback onPreview;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: const MinecraftGroundPainter(),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(12, 20, 12, 8),
        child: SizedBox(
          height: 58,
          child: Row(
            children: <Widget>[
              Expanded(
                child: MinecraftButton(
                  key: const Key('open-ledger-preview'),
                  title: '台账预览',
                  icon: Icons.article_rounded,
                  height: 58,
                  compact: true,
                  color: MinecraftColors.stoneDark,
                  soundEffect: UiSoundEffect.chestOpen,
                  onPressed: onPreview,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: MinecraftButton(
                  key: const Key('open-settings'),
                  title: '设置',
                  icon: Icons.settings_rounded,
                  height: 58,
                  compact: true,
                  color: MinecraftColors.dirtDark,
                  soundEffect: UiSoundEffect.woodDig,
                  onPressed: onSettings,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PixelConfirmDialog extends StatelessWidget {
  const _PixelConfirmDialog({
    required this.title,
    required this.message,
  });

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 22),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: PixelPanel(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const Icon(
                    Icons.touch_app_rounded,
                    color: MinecraftColors.grassDark,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(title, style: pixelText(size: 17)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(message, style: pixelText(size: 12, height: 1.45)),
              const SizedBox(height: 16),
              Row(
                children: <Widget>[
                  Expanded(
                    child: MinecraftButton(
                      title: '取消',
                      height: 54,
                      compact: true,
                      color: MinecraftColors.stone,
                      onPressed: () => Navigator.of(context).pop(false),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: MinecraftButton(
                      title: '确认记录',
                      height: 54,
                      compact: true,
                      color: MinecraftColors.grass,
                      onPressed: () => Navigator.of(context).pop(true),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PixelInputDialog extends StatelessWidget {
  const _PixelInputDialog({
    required this.title,
    required this.hint,
    required this.controller,
    required this.errorText,
    required this.inputFormatters,
    required this.onChanged,
    required this.onCancel,
    required this.onConfirm,
  });

  final String title;
  final String hint;
  final TextEditingController controller;
  final String? errorText;
  final List<TextInputFormatter> inputFormatters;
  final ValueChanged<String> onChanged;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: PixelPanel(
          padding: const EdgeInsets.all(16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(title, style: pixelText(size: 17)),
                const SizedBox(height: 12),
                TextField(
                  controller: controller,
                  autofocus: true,
                  inputFormatters: inputFormatters,
                  textCapitalization: TextCapitalization.characters,
                  onChanged: onChanged,
                  onSubmitted: (_) => onConfirm(),
                  style: pixelText(size: 16),
                  decoration: InputDecoration(
                    hintText: hint,
                    errorText: errorText,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: MinecraftButton(
                        title: '取消',
                        height: 54,
                        compact: true,
                        color: MinecraftColors.stone,
                        onPressed: onCancel,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: MinecraftButton(
                        title: '确定',
                        height: 54,
                        compact: true,
                        color: MinecraftColors.grass,
                        onPressed: onConfirm,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
