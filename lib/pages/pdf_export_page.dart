import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../models/task.dart';
import '../services/pdf_export_service.dart';
import '../services/sound_effect_service.dart';
import '../theme/app_themes.dart';
import '../view_models/task_view_model.dart';
import '../widgets/top_toast.dart';
import '../widgets/stored_photo_image.dart';

class PdfExportPage extends StatefulWidget {
  const PdfExportPage({
    super.key,
    required this.viewModel,
    this.pdfService = const PdfExportService(),
  });

  final TaskViewModel viewModel;
  final PdfExportService pdfService;

  @override
  State<PdfExportPage> createState() => _PdfExportPageState();
}

class _PdfExportPageState extends State<PdfExportPage> {
  late DateTimeRange _range;
  late Set<String> _selectedTaskIds;
  final Set<int> _excludedPhotoIds = <int>{};
  Map<String, List<TaskPhoto>> _photos = <String, List<TaskPhoto>>{};
  bool _loading = true;
  bool _exporting = false;

  TaskViewModel get vm => widget.viewModel;

  @override
  void initState() {
    super.initState();
    final DateTime now = DateTime.now();
    _range = DateTimeRange(
      start: DateTime(now.year, now.month, now.day),
      end: DateTime(now.year, now.month, now.day),
    );
    _selectedTaskIds = <String>{};
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final List<Task> inRange = _tasksInRange();
    final List<TaskPhoto> photos = await vm.photosForTasks(
      inRange.map((Task task) => task.id).toList(growable: false),
    );
    if (!mounted) {
      return;
    }
    setState(() {
      _photos = <String, List<TaskPhoto>>{};
      for (final TaskPhoto photo in photos) {
        _photos.putIfAbsent(photo.taskId, () => <TaskPhoto>[]).add(photo);
      }
      _selectedTaskIds = inRange.map((Task task) => task.id).toSet();
      _loading = false;
    });
  }

  List<Task> _tasksInRange() {
    final DateTime start = DateTime(
      _range.start.year,
      _range.start.month,
      _range.start.day,
    );
    final DateTime end = DateTime(
      _range.end.year,
      _range.end.month,
      _range.end.day,
      23,
      59,
      59,
    );
    return vm.allTasks
        .where((Task task) {
          final DateTime date = task.businessDate;
          return !date.isBefore(start) && !date.isAfter(end);
        })
        .toList(growable: false);
  }

  Future<void> _pickRange() async {
    final DateTime now = DateTime.now();
    final DateTimeRange? picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 2),
      initialDateRange: _range,
    );
    if (picked == null) {
      return;
    }
    _range = picked;
    await _load();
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
              title: const Text('删除错误任务'),
              content: Text(
                '将永久删除 ${task.displayGate} / ${task.displayFlight}，'
                '包括本地照片与修改日志。',
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('删除任务'),
                ),
              ],
            );
          },
        ) ??
        false;
    if (!confirmed) {
      return;
    }
    await vm.deleteTask(task.id);
    await _load();
    if (mounted) {
      TopToast.show(context, '任务已删除');
    }
  }

  Future<void> _deletePhoto(Task task, TaskPhoto photo) async {
    SoundEffectService.instance.playUnawaited(
      UiSoundEffect.warnResetDelete,
    );
    final bool confirmed =
        await showDialog<bool>(
          context: context,
          builder: (BuildContext context) {
            return AlertDialog(
              title: const Text('永久删除签单照片'),
              content: Text(
                '${task.displayGate} / ${task.displayFlight} 的这张照片会从本地永久删除。',
              ),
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
    if (!confirmed) {
      return;
    }
    await vm.deletePhotoForTask(task.id, photo.id);
    await _load();
    if (mounted) {
      TopToast.show(context, '签单照片已永久删除');
    }
  }

  Future<void> _export() async {
    if (_exporting) {
      return;
    }
    final List<Task> tasks = _tasksInRange();
    final List<Task> selectedTasks = tasks
        .where((Task task) => _selectedTaskIds.contains(task.id))
        .toList(growable: false);
    if (selectedTasks.isEmpty) {
      TopToast.show(context, '请至少勾选一份任务', error: true);
      return;
    }
    final RenderBox? box = context.findRenderObject() as RenderBox?;
    final Rect? origin = box != null && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    setState(() => _exporting = true);
    try {
      late final Uint8List bytes;
      late final int pageCount;
      if (kIsWeb) {
        final List<TaskPhoto> selectedPhotos = PdfPagePlanner.selectSignPhotos(
          tasks: selectedTasks,
          photos: _photos.values.expand((List<TaskPhoto> items) => items).toList(growable: false),
          selectedTaskIds: selectedTasks.map((Task task) => task.id).toSet(),
          excludedPhotoIds: _excludedPhotoIds,
        );
        if (selectedPhotos.isEmpty) {
          throw StateError('所选任务没有可用签单照片');
        }
        bytes = await widget.pdfService.buildPdfBytes(
          selectedPhotos
              .map((TaskPhoto photo) => photo.path)
              .toList(
                growable: false,
              ),
        );
        pageCount = selectedPhotos.length;
      } else {
        bytes = await widget.pdfService.buildStructuredPdfBytes(
          selectedTasks,
        );
        pageCount = selectedTasks.length;
      }
      await widget.pdfService.deliverPdf(
        bytes,
        sharePositionOrigin: origin,
        fileName: kIsWeb ? '安检签单合并_${DateTime.now().millisecondsSinceEpoch}.pdf' : null,
        subject: kIsWeb ? '安检签单合并PDF' : '结构化现场安检台账PDF',
      );
      SoundEffectService.instance.playUnawaited(UiSoundEffect.pdfDone);
      if (mounted) {
        TopToast.show(
          context,
          kIsWeb ? '签单合并 PDF 已下载，共 $pageCount 页' : '结构化 PDF 已生成，共 $pageCount 页',
        );
      }
    } catch (error) {
      if (mounted) {
        TopToast.show(context, 'PDF 导出失败：$error', error: true);
      }
    } finally {
      if (mounted) {
        setState(() => _exporting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<Task> tasks = _tasksInRange();
    final AppThemeSpec spec = AppThemeScope.of(context);
    final bool darkPdf = spec.id == AppThemeId.spiderverse || spec.id == AppThemeId.eldenRing;
    final Color pdfSurface = darkPdf ? const Color(0xFF1D2433) : spec.surface;
    final Color pdfText = darkPdf ? Colors.white : spec.text;
    final Color pdfMuted = darkPdf ? const Color(0xFFD2D9E6) : spec.muted;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('合并导出 PDF')),
      body: ThemeBackdrop(
        spec: spec,
        scene: ThemeScene.pdf,
        child: Column(
          children: <Widget>[
            Material(
              color: pdfSurface,
              elevation: 1,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 9),
                child: Row(
                  children: <Widget>[
                    const Icon(Icons.date_range_outlined),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextButton(
                        key: const Key('pdf-date-range'),
                        onPressed: _pickRange,
                        child: Text(
                          '${_dateText(_range.start)} 至 ${_dateText(_range.end)}',
                        ),
                      ),
                    ),
                    Text(
                      '${_selectedTaskIds.length}/${tasks.length} 单 · 结构化表格',
                      style: TextStyle(
                        color: pdfText,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : tasks.isEmpty
                  ? const Center(child: Text('日期范围内没有任务'))
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
                      itemCount: tasks.length,
                      itemBuilder: (BuildContext context, int index) {
                        final Task task = tasks[index];
                        return _taskItem(
                          task,
                          surface: pdfSurface,
                          text: pdfText,
                          muted: pdfMuted,
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        child: FilledButton.icon(
          key: const Key('pdf-export-button'),
          onPressed: _exporting ? null : _export,
          icon: _exporting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.picture_as_pdf),
          label: Text(
            _exporting
                ? '正在生成 PDF…'
                : kIsWeb
                ? '生成并下载合并 PDF'
                : '生成并分享 PDF',
          ),
        ),
      ),
    );
  }

  Widget _taskItem(
    Task task, {
    required Color surface,
    required Color text,
    required Color muted,
  }) {
    final List<TaskPhoto> signPhotos = (_photos[task.id] ?? const <TaskPhoto>[])
        .where((TaskPhoto photo) => photo.kind == PhotoKind.sign)
        .toList(growable: false);
    final List<TaskPhoto> preferred = PdfPagePlanner.selectSignPhotos(
      tasks: <Task>[task],
      photos: signPhotos,
      selectedTaskIds: <String>{task.id},
    );
    final TaskPhoto? preferredPhoto = preferred.isEmpty ? null : preferred.first;
    final TaskPhoto? chosen =
        preferredPhoto != null && !_excludedPhotoIds.contains(preferredPhoto.id)
        ? preferredPhoto
        : null;
    final bool selected = _selectedTaskIds.contains(task.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: ThemePanel(
        color: surface,
        padding: const EdgeInsets.fromLTRB(4, 8, 8, 8),
        child: Row(
          children: <Widget>[
            Checkbox(
              value: selected,
              onChanged: (bool? value) {
                setState(() {
                  if (value ?? false) {
                    _selectedTaskIds.add(task.id);
                  } else {
                    _selectedTaskIds.remove(task.id);
                  }
                });
              },
            ),
            if (preferredPhoto != null)
              Tooltip(
                message: chosen != null ? '本次包含该签单照片' : '本次取消该签单照片',
                child: Checkbox(
                  key: Key('pdf-photo-include-${preferredPhoto.id}'),
                  value: chosen != null,
                  onChanged: (bool? value) {
                    setState(() {
                      if (value ?? false) {
                        _excludedPhotoIds.remove(preferredPhoto.id);
                      } else {
                        _excludedPhotoIds.add(preferredPhoto.id);
                      }
                    });
                  },
                ),
              ),
            if (chosen != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: StoredPhotoImage(
                  path: chosen.path,
                  width: 62,
                  height: 50,
                  fit: BoxFit.cover,
                ),
              )
            else
              Container(
                width: 62,
                height: 50,
                color: const Color(0xFFFFF8E1),
                alignment: Alignment.center,
                child: const Icon(Icons.image_not_supported_outlined),
              ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '${task.displayGate} · ${task.displayFlight}',
                    style: TextStyle(
                      color: text,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    '${task.businessDate.month}月${task.businessDate.day}日 · '
                    '${task.statusLabel}',
                    style: TextStyle(color: muted, fontSize: 12),
                  ),
                  if (task.photosCleared && signPhotos.isEmpty)
                    Text(
                      '签单照片已清理',
                      style: TextStyle(
                        color: muted,
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
            ),
            if (chosen != null)
              IconButton(
                tooltip: '查看 PDF 结构化预览',
                onPressed: () => _showStructuredPreview(task),
                icon: const Icon(Icons.table_chart_outlined),
              ),
            PopupMenuButton<String>(
              onSelected: (String action) {
                if (action == 'delete-task') {
                  _deleteTask(task);
                } else if (action == 'delete-photo' && chosen != null) {
                  _deletePhoto(task, chosen);
                }
              },
              itemBuilder: (BuildContext context) {
                return <PopupMenuEntry<String>>[
                  if (chosen != null)
                    const PopupMenuItem<String>(
                      value: 'delete-photo',
                      child: Text('永久删除签单照片'),
                    ),
                  const PopupMenuItem<String>(
                    value: 'delete-task',
                    child: Text('永久删除任务'),
                  ),
                ];
              },
            ),
          ],
        ),
      ),
    );
  }

  String _dateText(DateTime value) {
    return '${value.year}.${value.month.toString().padLeft(2, '0')}.'
        '${value.day.toString().padLeft(2, '0')}';
  }

  Future<void> _showStructuredPreview(Task task) async {
    final TaskFields fields = task.fields;
    final String count = fields.baggageCount == null
        ? TaskFields.pendingBaggageLabel
        : fields.baggageCount == 0
        ? '0（未开包检查）'
        : '${fields.baggageCount} 件';
    final List<(String, String)> rows = <(String, String)>[
      ('机位 / 登机口', task.displayGate),
      ('航班号', task.displayFlight),
      ('航空公司', fields.airline),
      ('机号', fields.aircraftNo),
      ('航班日期', fields.flightDate),
      ('任务类型', fields.taskType),
      ('开箱件数', count),
      (
        '检查结果',
        fields.hasNoLuggage ? TaskFields.noLuggageCheckResult : fields.batteryInspectionSentence,
      ),
      ('检查人', fields.securityStaff.join('、')),
      ('承运方', fields.carrierRep),
      if (fields.includeServiceStaff) ('服务方', fields.groundStaff),
    ];
    await showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text('PDF 结构化预览 · ${task.displayGate}'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Table(
                border: TableBorder.all(color: Theme.of(context).dividerColor),
                columnWidths: const <int, TableColumnWidth>{
                  0: FixedColumnWidth(110),
                  1: FlexColumnWidth(),
                },
                children: rows
                    .map(
                      ((String, String) row) => TableRow(
                        children: <Widget>[
                          Padding(
                            padding: const EdgeInsets.all(8),
                            child: Text(
                              row.$1,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(8),
                            child: Text(row.$2.trim().isEmpty ? '—' : row.$2),
                          ),
                        ],
                      ),
                    )
                    .toList(growable: false),
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('关闭'),
            ),
          ],
        );
      },
    );
  }
}
