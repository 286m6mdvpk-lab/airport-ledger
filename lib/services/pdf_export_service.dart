import 'dart:io';

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../models/task.dart';
import 'ledger_builder.dart';

class PdfPagePlanner {
  const PdfPagePlanner._();

  static List<TaskPhoto> selectSignPhotos({
    required List<Task> tasks,
    required List<TaskPhoto> photos,
    required Set<String> selectedTaskIds,
    Set<int> excludedPhotoIds = const <int>{},
  }) {
    final List<TaskPhoto> result = <TaskPhoto>[];
    for (final Task task in tasks) {
      if (!selectedTaskIds.contains(task.id)) {
        continue;
      }
      final List<TaskPhoto> signs = photos
          .where(
            (TaskPhoto photo) =>
                photo.taskId == task.id &&
                photo.kind == PhotoKind.sign &&
                !excludedPhotoIds.contains(photo.id),
          )
          .toList(growable: false);
      if (signs.isEmpty) {
        continue;
      }
      signs.sort(
        (TaskPhoto a, TaskPhoto b) => a.createdAt.compareTo(b.createdAt),
      );
      TaskPhoto chosen = signs.last;
      if (task.isWithdrawn) {
        final Iterable<TaskPhoto> afterWithdrawal = signs.where(
          (TaskPhoto photo) => photo.createdAt >= task.withdrawAtMillis!,
        );
        if (afterWithdrawal.isNotEmpty) {
          chosen = afterWithdrawal.last;
        }
      }
      result.add(chosen);
    }
    return result;
  }
}

class PdfExportService {
  const PdfExportService();

  /// Builds a structured text/table PDF from editable task fields.
  ///
  /// Sign photos are intentionally not embedded. They remain available in the
  /// task record and group-share flow, while this PDF is a reviewable report.
  Future<Uint8List> buildStructuredPdfBytes(List<Task> tasks) async {
    if (tasks.isEmpty) {
      throw StateError('没有可导出的任务');
    }
    final ByteData fontData = await rootBundle.load(
      'assets/fonts/NotoSansSC-VF.ttf',
    );
    final pw.Font font = pw.Font.ttf(fontData);
    final pw.Document document = pw.Document(
      theme: pw.ThemeData.withFont(base: font, bold: font),
    );
    for (final Task task in tasks) {
      final String ledgerText = LedgerBuilder.buildPreview(task);
      final List<String> paragraphs = ledgerText.split('\n\n');
      final String narrative = paragraphs.first;
      final String detailLines = paragraphs.length > 1 ? paragraphs.sublist(1).join('\n') : '';
      document.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.fromLTRB(34, 34, 34, 30),
          build: (pw.Context context) {
            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: <pw.Widget>[
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: <pw.Widget>[
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: <pw.Widget>[
                        pw.Text(
                          '现场安检台账',
                          style: pw.TextStyle(
                            fontSize: 22,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.blue800,
                          ),
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          '结构化文字与表格 · 不含签单照片',
                          style: const pw.TextStyle(
                            fontSize: 9,
                            color: PdfColors.grey700,
                          ),
                        ),
                      ],
                    ),
                    pw.Text(
                      '${task.displayGate}  ${task.displayFlight}',
                      style: pw.TextStyle(
                        fontSize: 14,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 18),
                pw.Container(
                  padding: const pw.EdgeInsets.all(13),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.grey100,
                    borderRadius: pw.BorderRadius.circular(8),
                    border: pw.Border.all(color: PdfColors.grey300, width: .6),
                  ),
                  child: pw.Text(
                    narrative,
                    style: const pw.TextStyle(fontSize: 11, lineSpacing: 5),
                  ),
                ),
                pw.SizedBox(height: 14),
                pw.Table(
                  border: pw.TableBorder.all(
                    color: PdfColors.grey400,
                    width: .5,
                  ),
                  columnWidths: const <int, pw.TableColumnWidth>{
                    0: pw.FixedColumnWidth(92),
                    1: pw.FlexColumnWidth(),
                    2: pw.FixedColumnWidth(86),
                    3: pw.FlexColumnWidth(),
                  },
                  children: _tableRows(task)
                      .map((List<String> row) {
                        return pw.TableRow(
                          decoration: pw.BoxDecoration(
                            color: row.first.startsWith('#') ? PdfColors.grey100 : PdfColors.white,
                          ),
                          children: row
                              .map((String value) {
                                final bool header = value.startsWith('#');
                                final String text = header ? value.substring(1) : value;
                                return pw.Container(
                                  constraints: const pw.BoxConstraints(minHeight: 30),
                                  padding: const pw.EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 7,
                                  ),
                                  alignment: pw.Alignment.centerLeft,
                                  child: pw.Text(
                                    text,
                                    style: pw.TextStyle(
                                      fontSize: header ? 9 : 10,
                                      fontWeight: header
                                          ? pw.FontWeight.bold
                                          : pw.FontWeight.normal,
                                      color: header ? PdfColors.grey800 : PdfColors.grey900,
                                    ),
                                  ),
                                );
                              })
                              .toList(growable: false),
                        );
                      })
                      .toList(growable: false),
                ),
                if (detailLines.isNotEmpty) ...<pw.Widget>[
                  pw.SizedBox(height: 12),
                  pw.Container(
                    padding: const pw.EdgeInsets.all(12),
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(
                        color: PdfColors.grey300,
                        width: .5,
                      ),
                      borderRadius: pw.BorderRadius.circular(6),
                    ),
                    child: pw.Text(
                      detailLines,
                      style: const pw.TextStyle(
                        fontSize: 10,
                        lineSpacing: 4,
                      ),
                    ),
                  ),
                ],
                pw.Spacer(),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: <pw.Widget>[
                    pw.Text(
                      '由现场安检台账 App 字段生成 · 请人工复核',
                      style: const pw.TextStyle(
                        fontSize: 8,
                        color: PdfColors.grey600,
                      ),
                    ),
                    pw.Text(
                      '第 ${context.pageNumber} 页',
                      style: const pw.TextStyle(
                        fontSize: 8,
                        color: PdfColors.grey600,
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      );
    }
    return document.save();
  }

  List<List<String>> _tableRows(Task task) {
    String value(String text, {String fallback = '—'}) {
      final String trimmed = text.trim();
      return trimmed.isEmpty ? fallback : trimmed;
    }

    final TaskFields fields = task.fields;
    final String count = fields.baggageCount == null
        ? TaskFields.pendingBaggageLabel
        : fields.baggageCount == 0
        ? '0 件（未开包检查）'
        : '${fields.baggageCount} 件';
    final String checkResult = fields.hasNoLuggage
        ? TaskFields.noLuggageCheckResult
        : value(fields.batteryInspectionSentence);
    final String times = <String>[
      '通知 ${task.notifyTime == null ? '--' : formatHHmm(task.notifyTime!)}',
      '到场 ${task.arriveTime == null ? '--' : formatHHmm(task.arriveTime!)}',
      if (!fields.hasNoLuggage)
        '开始 ${task.startCheckTime == null ? '--' : formatHHmm(task.startCheckTime!)}',
      if (!fields.hasNoLuggage)
        '完毕 ${task.checkCompleteTime == null ? '--' : formatHHmm(task.checkCompleteTime!)}',
      '撤岗 ${task.leaveTime == null ? '--' : formatHHmm(task.leaveTime!)}',
    ].join('  ·  ');
    return <List<String>>[
      <String>['#检查字段', '#内容', '#检查字段', '#内容'],
      <String>['航空公司', value(fields.airline), '航班日期', value(fields.flightDate)],
      <String>['航班号', value(fields.flightNo), '机号', value(fields.aircraftNo)],
      <String>['登机口 / 机位', value(fields.gate), '任务类型', value(fields.taskType)],
      <String>['开箱件数', count, '保障人数', fields.staffCount?.toString() ?? '—'],
      <String>['检查结果', checkResult, '箱数备注', value(fields.boxNote, fallback: '无')],
      <String>[
        '时间节点',
        times,
        '状态',
        value(task.statusLabel),
      ],
      <String>['检查人', value(fields.securityStaff.join('、')), '承运方', value(fields.carrierRep)],
      if (fields.includeServiceStaff)
        <String>['服务方', value(fields.groundStaff), '备注', value(fields.remark)],
    ];
  }

  Future<Uint8List> buildPdfBytes(List<String> signPhotoPaths) async {
    final pw.Document document = pw.Document();
    int addedPages = 0;
    for (final String path in signPhotoPaths) {
      final File file = File(path);
      if (!await file.exists()) {
        continue;
      }
      final pw.MemoryImage image = pw.MemoryImage(
        await file.readAsBytes(),
      );
      document.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: pw.EdgeInsets.zero,
          build: (pw.Context context) {
            return pw.Center(
              child: pw.Image(image, fit: pw.BoxFit.contain),
            );
          },
        ),
      );
      addedPages += 1;
    }
    if (signPhotoPaths.isNotEmpty && addedPages == 0) {
      throw StateError('没有可用的签单照片');
    }
    return document.save();
  }

  Future<File> writePdf(Uint8List bytes, {required String directory}) async {
    final Directory target = Directory(directory);
    await target.create(recursive: true);
    final File file = File(
      '${target.path}/安检签单_${DateTime.now().millisecondsSinceEpoch}.pdf',
    );
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  Future<void> sharePdf({
    required String path,
    Rect? sharePositionOrigin,
  }) async {
    await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[XFile(path, mimeType: 'application/pdf')],
        subject: '安检签单合并PDF',
        sharePositionOrigin: sharePositionOrigin,
      ),
    );
  }
}
