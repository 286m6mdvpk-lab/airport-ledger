import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/task.dart';
import '../friday/friday_scope.dart';
import '../friday/friday_status_capsule.dart';
import '../services/account_service.dart';
import '../services/ledger_builder.dart';
import '../services/sound_effect_service.dart';
import '../theme/app_themes.dart';
import '../view_models/task_view_model.dart';
import '../widgets/manual_copy_sentence_field.dart';
import '../widgets/top_toast.dart';
import 'group_share_page.dart';
import 'account_page.dart';
import 'pdf_export_page.dart';
import 'settings_page.dart';
import 'task_execution_page.dart';
import 'teaching_mode_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.viewModel,
    this.offlineModelAvailable,
    this.accountService,
  });

  final TaskViewModel viewModel;
  final Future<bool> Function()? offlineModelAvailable;
  final AccountService? accountService;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final TextEditingController _searchController;
  late final ScrollController _scrollController;
  Timer? _searchDebounce;
  String? _statusFilter;
  int _storageBytes = 0;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.viewModel.query);
    _scrollController = ScrollController()..addListener(_onScroll);
    widget.viewModel.addListener(_showInPageReminder);
    unawaited(_loadStorageUsage());
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    widget.viewModel.removeListener(_showInPageReminder);
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _showInPageReminder() {
    if (!mounted || widget.viewModel.inPageReminderNotice == null) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.viewModel.inPageReminderNotice == null) {
        return;
      }
      TopToast.show(
        context,
        widget.viewModel.inPageReminderNotice!,
      );
      widget.viewModel.dismissInPageReminder();
    });
  }

  void _onScroll() {
    if (_scrollController.position.extentAfter < 240) {
      widget.viewModel.loadMore();
    }
  }

  Future<void> _loadStorageUsage() async {
    final int bytes = await widget.viewModel.localPhotoBytes();
    if (mounted) {
      setState(() => _storageBytes = bytes);
    }
  }

  void _searchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      widget.viewModel.search(value, status: _statusFilter);
    });
  }

  Future<void> _setFilter(String? value) async {
    setState(() => _statusFilter = value);
    await widget.viewModel.search(
      _searchController.text,
      status: value,
    );
  }

  Future<void> _createTask() async {
    SoundEffectService.instance.playUnawaited(UiSoundEffect.newTask);
    await widget.viewModel.createTask();
    if (!mounted) {
      return;
    }
    TopToast.show(context, '已新建任务');
  }

  Future<void> _openTask(Task task) async {
    await widget.viewModel.selectTask(task.id);
    if (!mounted) {
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) {
          return TaskExecutionPage(viewModel: widget.viewModel);
        },
      ),
    );
    await _loadStorageUsage();
  }

  Future<bool> _confirmAction(Task task, String action) async {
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

  Future<void> _recordQuick(Task task, String kind) async {
    final bool confirmed = await _confirmAction(task, kind);
    if (!confirmed || !mounted) {
      return;
    }
    try {
      final String message = switch (kind) {
        '通知' => await widget.viewModel.recordNotification(taskId: task.id),
        '到场' => await widget.viewModel.recordArrival(taskId: task.id),
        _ => await widget.viewModel.recordWithdrawal(taskId: task.id),
      };
      SoundEffectService.instance.playUnawaited(
        switch (kind) {
          '通知' => UiSoundEffect.notify,
          '到场' => UiSoundEffect.arrive,
          _ => UiSoundEffect.leave,
        },
      );
      if (mounted) {
        TopToast.show(context, message);
      }
      if (kind == '到场' && widget.viewModel.clipboardAutoCopyFailed) {
        await widget.viewModel.selectTask(task.id);
        if (mounted) {
          await _showManualCopyFallback();
        }
      }
    } on TaskOperationException catch (error) {
      if (mounted) {
        TopToast.show(context, error.message, error: true);
      }
    }
  }

  Future<void> _showManualCopyFallback() async {
    final String sentence = widget.viewModel.arrivalSentence();
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('剪贴板受限，点击复制'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ManualCopySentenceField(
                text: sentence,
                selectForManualCopy: true,
              ),
              const SizedBox(height: 8),
              const Text(
                '到场短句已自动选中，请点击“点击复制”。',
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('关闭'),
            ),
            FilledButton.icon(
              onPressed: () async {
                try {
                  await widget.viewModel.copyArrivalSentence();
                  if (!mounted) {
                    return;
                  }
                  if (dialogContext.mounted) {
                    Navigator.of(dialogContext).pop();
                    TopToast.show(context, '短句已复制到剪贴板');
                  }
                } on TaskOperationException catch (error) {
                  if (mounted && dialogContext.mounted) {
                    TopToast.show(context, error.message, error: true);
                  }
                }
              },
              icon: const Icon(Icons.copy),
              label: const Text('点击复制'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _shareQuick(Task task) async {
    await widget.viewModel.selectTask(task.id);
    if (!mounted) {
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) {
          return GroupSharePage(viewModel: widget.viewModel);
        },
      ),
    );
    await _loadStorageUsage();
  }

  Future<void> _deleteTask(Task task) async {
    SoundEffectService.instance.playUnawaited(
      UiSoundEffect.warnResetDelete,
    );
    final bool confirmed =
        await showDialog<bool>(
          context: context,
          builder: (BuildContext context) {
            return AlertDialog(
              title: const Text('删除任务'),
              content: Text(
                '确认删除 ${task.displayGate} / ${task.displayFlight}？\n'
                '本地照片、修改记录和诊断日志会一并清除。',
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('取消'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.error,
                  ),
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('删除'),
                ),
              ],
            );
          },
        ) ??
        false;
    if (!confirmed) {
      return;
    }
    await widget.viewModel.deleteTask(task.id);
    if (mounted) {
      TopToast.show(context, '任务及本地资料已删除');
    }
  }

  Future<void> _openPdf() {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) {
          return PdfExportPage(viewModel: widget.viewModel);
        },
      ),
    );
  }

  Future<void> _cleanupArchivedPhotos() async {
    final List<Task> targets = widget.viewModel.allTasks
        .where((Task task) => task.isWithdrawn || task.sentToGroup)
        .toList(growable: false);
    if (targets.isEmpty) {
      TopToast.show(context, '没有已撤岗或已发群任务可清理');
      return;
    }
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('一键清理归档照片'),
          content: Text(
            '将永久删除 ${targets.length} 个已撤岗/已发群任务的本地照片，'
            '台账文字和修改日志保留。',
          ),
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
    );
    if (confirmed != true) {
      return;
    }
    for (final Task task in targets) {
      await widget.viewModel.clearPhotosForTask(task.id);
    }
    await _loadStorageUsage();
    if (mounted) {
      TopToast.show(context, '归档任务照片已清理');
    }
  }

  Future<void> _openTeaching() {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => const TeachingModePage(),
      ),
    );
  }

  Future<void> _openSettings() {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) {
          return SettingsPage(
            viewModel: widget.viewModel,
            offlineModelAvailable: widget.offlineModelAvailable,
          );
        },
      ),
    );
  }

  Future<void> _openAccount() async {
    final AccountService? service = widget.accountService;
    if (service == null) {
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) {
          return AccountPage(accountService: service);
        },
      ),
    );
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _toggleSound() async {
    final ThemeController? controller = AppThemeScope.controllerOf(context);
    if (controller == null) {
      return;
    }
    final bool next = !SoundEffectService.instance.enabled;
    await controller.setSoundEnabled(next);
    await SoundEffectService.instance.setEnabled(next);
    if (next) {
      SoundEffectService.instance.playUnawaited(UiSoundEffect.copySentence);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeSpec spec = AppThemeScope.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: widget.viewModel,
          builder: (BuildContext context, Widget? child) {
            if (widget.viewModel.initializing) {
              return const Center(child: CircularProgressIndicator());
            }
            return LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 880),
                    child: Column(
                      children: <Widget>[
                        _header(spec),
                        _statsAndSearch(),
                        Expanded(child: _taskList()),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Row(
            children: <Widget>[
              Expanded(
                child: FilledButton.icon(
                  onPressed: _openPdf,
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  label: const Text('合并导出PDF'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _openTeaching,
                  icon: const Icon(Icons.school_outlined),
                  label: const Text('教学模式'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(AppThemeSpec spec) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool compact = constraints.maxWidth < 430;
        final bool fridayEnabled = FridayScope.maybeOf(context) != null;
        return DecoratedBox(
          decoration: const BoxDecoration(color: Colors.transparent),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 8, 5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      width: 39,
                      height: 39,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: <Color>[Color(0xFF64B9FF), Color(0xFF007AFF)],
                        ),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: const Color(0xFF007AFF).withValues(alpha: 0.24),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.fact_check_rounded,
                        color: Colors.white,
                        size: 21,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            '机场现场安检台账',
                            style: TextStyle(
                              color: spec.text,
                              fontSize: compact ? 22 : 26,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.7,
                            ),
                          ),
                          Text(
                            '${spec.label} · 离线优先 · 自动深色',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11, color: spec.muted),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      key: const Key('global-sound-toggle'),
                      tooltip: SoundEffectService.instance.enabled ? '全局静音' : '开启音效',
                      onPressed: _toggleSound,
                      icon: Icon(
                        SoundEffectService.instance.enabled
                            ? Icons.volume_up_outlined
                            : Icons.volume_off_outlined,
                      ),
                    ),
                    if (widget.accountService != null)
                      IconButton(
                        key: const Key('account-button'),
                        tooltip: widget.accountService!.isLoggedIn ? '我的账号' : '账号登录',
                        onPressed: _openAccount,
                        icon: Icon(
                          widget.accountService!.isLoggedIn
                              ? Icons.account_circle
                              : Icons.account_circle_outlined,
                        ),
                      ),
                    IconButton(
                      tooltip: '设置与诊断',
                      onPressed: _openSettings,
                      icon: const Icon(Icons.settings_outlined),
                    ),
                    if (compact)
                      IconButton.filled(
                        key: const Key('new-task-button'),
                        tooltip: '新建任务',
                        onPressed: _createTask,
                        icon: const Icon(Icons.add),
                      )
                    else
                      FilledButton.icon(
                        key: const Key('new-task-button'),
                        onPressed: _createTask,
                        icon: const Icon(Icons.add),
                        label: const Text('新建任务'),
                      ),
                  ],
                ),
                if (fridayEnabled)
                  const Padding(
                    padding: EdgeInsets.only(top: 5, right: 5),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FridayStatusCapsule(),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _statsAndSearch() {
    final TodayStats stats = widget.viewModel.todayStats;
    final AppThemeSpec spec = AppThemeScope.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: _StatCard(label: '今日总单', value: stats.total),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _StatCard(label: '进行中', value: stats.inProgress),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _StatCard(label: '已完成', value: stats.completed),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (widget.viewModel.shouldPromptStorageCleanup(_storageBytes))
            Container(
              key: const Key('storage-cleanup-banner'),
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.fromLTRB(12, 7, 6, 7),
              decoration: BoxDecoration(
                color: spec.surfaceAlt,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: spec.warning),
              ),
              child: Row(
                children: <Widget>[
                  Icon(Icons.storage, color: spec.warning),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '本地照片占用 ${(_storageBytes / 1024 / 1024).toStringAsFixed(0)} MB',
                      style: TextStyle(color: spec.text),
                    ),
                  ),
                  TextButton(
                    onPressed: _cleanupArchivedPhotos,
                    child: const Text('一键清理'),
                  ),
                ],
              ),
            ),
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  key: const Key('task-search-field'),
                  controller: _searchController,
                  onChanged: _searchChanged,
                  decoration: InputDecoration(
                    hintText: '搜索日期、机位、航班号',
                    prefixIcon: const Icon(Icons.search),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              DropdownButton<String?>(
                value: _statusFilter,
                onChanged: _setFilter,
                items: const <DropdownMenuItem<String?>>[
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text('全部'),
                  ),
                  DropdownMenuItem<String?>(
                    value: 'active',
                    child: Text('进行中'),
                  ),
                  DropdownMenuItem<String?>(
                    value: 'completed',
                    child: Text('已完成'),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _taskList() {
    final List<Task> tasks = widget.viewModel.tasks;
    if (tasks.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.inbox_outlined, size: 56, color: Color(0xFF90A4AE)),
            const SizedBox(height: 10),
            const Text('暂无符合条件的任务'),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _createTask,
              icon: const Icon(Icons.add),
              label: const Text('新建任务'),
            ),
          ],
        ),
      );
    }
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 24),
      itemCount: tasks.length + (widget.viewModel.hasMore ? 1 : 0),
      itemBuilder: (BuildContext context, int index) {
        if (index >= tasks.length) {
          return const Padding(
            padding: EdgeInsets.all(18),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final Task task = tasks[index];
        return _TaskCard(
          task: task,
          onOpen: () => _openTask(task),
          onDelete: () => _deleteTask(task),
          onNotify: task.notifyTime == null ? () => _recordQuick(task, '通知') : null,
          onArrive: task.notifyTime != null && task.arriveTime == null
              ? () => _recordQuick(task, '到场')
              : null,
          onWithdraw:
              task.arriveTime != null && task.leaveTime == null && task.startCheckTime != null
              ? () => _recordQuick(task, '撤岗')
              : null,
          onShare: () => _shareQuick(task),
        );
      },
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final AppThemeSpec spec = AppThemeScope.of(context);
    return ThemePanel(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Column(
        children: <Widget>[
          Text(
            '$value',
            style: TextStyle(
              color: spec.primary,
              fontSize: 22,
              fontWeight: FontWeight.w900,
            ),
          ),
          Text(label, style: TextStyle(fontSize: 11, color: spec.muted)),
        ],
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.task,
    required this.onOpen,
    required this.onDelete,
    required this.onNotify,
    required this.onArrive,
    required this.onWithdraw,
    required this.onShare,
  });

  final Task task;
  final VoidCallback onOpen;
  final VoidCallback onDelete;
  final VoidCallback? onNotify;
  final VoidCallback? onArrive;
  final VoidCallback? onWithdraw;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final AppThemeSpec spec = AppThemeScope.of(context);
    return Padding(
      key: ValueKey<String>('task-card-${task.id}'),
      padding: const EdgeInsets.only(bottom: 10),
      child: ThemePanel(
        padding: EdgeInsets.zero,
        child: InkWell(
          borderRadius: BorderRadius.circular(spec.cardRadius),
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 11, 8, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    ThemeTaskAvatar(
                      seed: task.decorationSeed,
                      level: 1,
                      size: 50,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            '${task.displayGate}  ·  ${task.displayFlight}',
                            style: TextStyle(
                              color: spec.text,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: <Widget>[
                              _FlagBadge(
                                key: ValueKey<String>(
                                  'task-${task.isWithdrawn ? 'withdrawn' : 'unwithdrawn'}-${task.id}',
                                ),
                                label: task.isWithdrawn ? '已撤岗' : '未撤岗',
                                color: task.isWithdrawn ? spec.success : spec.danger,
                              ),
                              _FlagBadge(
                                key: ValueKey<String>(
                                  'task-${task.sentToGroup ? 'grouped' : 'ungrouped'}-${task.id}',
                                ),
                                label: task.sentToGroup ? '已发群' : '未发群',
                                color: task.sentToGroup ? spec.success : spec.danger,
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${task.fields.taskType} · ${task.statusLabel}',
                            style: TextStyle(
                              fontSize: 12,
                              color: spec.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: '删除任务',
                      onPressed: onDelete,
                      icon: const Icon(Icons.delete_outline, size: 21),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: <Widget>[
                    _TimeText(label: '通知', value: task.notifyTime),
                    _TimeText(label: '到场', value: task.arriveTime),
                    _TimeText(label: '撤岗', value: task.leaveTime),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: onNotify,
                        child: const Text('通知'),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: onArrive,
                        child: const Text('到场'),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: onWithdraw,
                        child: const Text('撤岗'),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: FilledButton.tonal(
                        onPressed: onShare,
                        child: const Text('发群'),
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

class _FlagBadge extends StatelessWidget {
  const _FlagBadge({
    super.key,
    required this.label,
    required this.color,
  });

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.65)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _TimeText extends StatelessWidget {
  const _TimeText({required this.label, required this.value});

  final String label;
  final int? value;

  @override
  Widget build(BuildContext context) {
    final AppThemeSpec spec = AppThemeScope.of(context);
    return Text(
      '$label ${value == null ? '--' : formatHHmm(value!)}',
      style: TextStyle(
        color: spec.text,
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}
