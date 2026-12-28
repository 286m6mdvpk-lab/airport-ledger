import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/task.dart';
import 'pdf_delivery.dart';
import 'photo_storage.dart';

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
      final TaskFields fields = task.fields;
      final String baggage = fields.baggageCount == null
          ? TaskFields.pendingBaggageLabel
          : fields.baggageCount == 0
          ? '0'
          : '${fields.baggageCount}';
      final String staff = fields.staffCount?.toString() ?? '';
      final String inspectors = fields.securityStaff.join('、');
      final String signatureDate = fields.flightDate.trim();
      document.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4.landscape,
          margin: const pw.EdgeInsets.fromLTRB(42, 28, 42, 22),
          build: (pw.Context context) {
            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: <pw.Widget>[
                pw.Center(
                  child: pw.Text(
                    '深圳机场登机口行李差异化服务合同',
                    style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
                pw.SizedBox(height: 5),
                pw.Container(height: 1, color: PdfColors.black),
                pw.SizedBox(height: 8),
                pw.Center(
                  child: pw.Text(
                    '登机口行李延伸服务签单',
                    style: pw.TextStyle(
                      fontSize: 17,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
                pw.SizedBox(height: 10),
                pw.Table(
                  border: pw.TableBorder.all(color: PdfColors.black, width: .8),
                  columnWidths: const <int, pw.TableColumnWidth>{
                    0: pw.FlexColumnWidth(1.18),
                    1: pw.FlexColumnWidth(.82),
                    2: pw.FlexColumnWidth(.92),
                    3: pw.FlexColumnWidth(.88),
                    4: pw.FlexColumnWidth(.78),
                    5: pw.FlexColumnWidth(.92),
                    6: pw.FlexColumnWidth(.95),
                  },
                  children: <pw.TableRow>[
                    pw.TableRow(
                      children: <pw.Widget>[
                        _formCell('', header: true, height: 56),
                        _formCell('航班日期', header: true, height: 56),
                        _formCell('航班号', header: true, height: 56),
                        _formCell('机号', header: true, height: 56),
                        _formCell('登机口', header: true, height: 56),
                        _formCell('服务行李\n件数', header: true, height: 56),
                        _formCell('保障人员\n人数', header: true, height: 56),
                      ],
                    ),
                    pw.TableRow(
                      children: <pw.Widget>[
                        _formCell(fields.airline, height: 70, fontSize: 13),
                        _formCell(fields.flightDate, height: 70, fontSize: 13),
                        _formCell(fields.flightNo, height: 70, fontSize: 14),
                        _formCell(fields.aircraftNo, height: 70, fontSize: 14),
                        _formCell(fields.gate, height: 70, fontSize: 14),
                        _formCell(baggage, height: 70, fontSize: 16),
                        _formCell(staff, height: 70, fontSize: 16),
                      ],
                    ),
                  ],
                ),
                pw.Table(
                  border: pw.TableBorder(
                    left: pw.BorderSide(color: PdfColors.black, width: .8),
                    right: pw.BorderSide(color: PdfColors.black, width: .8),
                    bottom: pw.BorderSide(color: PdfColors.black, width: .8),
                  ),
                  columnWidths: const <int, pw.TableColumnWidth>{
                    0: pw.FlexColumnWidth(1.12),
                    1: pw.FlexColumnWidth(1.10),
                    2: pw.FlexColumnWidth(1.15),
                    3: pw.FlexColumnWidth(.63),
                  },
                  children: <pw.TableRow>[
                    pw.TableRow(
                      children: <pw.Widget>[
                        _formCell(
                          '服务方工作人员签字\n（安检）',
                          height: 82,
                          fontSize: 9,
                        ),
                        _signatureCell(
                          inspectors,
                          signatureDate,
                          height: 82,
                        ),
                        _formCell(
                          '服务方工作人员签字\n（仅限地服公司代理航班）',
                          height: 82,
                          fontSize: 9,
                        ),
                        _signatureCell(
                          fields.groundStaff,
                          '',
                          height: 82,
                        ),
                      ],
                    ),
                  ],
                ),
                pw.Table(
                  border: pw.TableBorder(
                    left: pw.BorderSide(color: PdfColors.black, width: .8),
                    right: pw.BorderSide(color: PdfColors.black, width: .8),
                    bottom: pw.BorderSide(color: PdfColors.black, width: .8),
                  ),
                  columnWidths: const <int, pw.TableColumnWidth>{
                    0: pw.FlexColumnWidth(.92),
                    1: pw.FlexColumnWidth(1.66),
                    2: pw.FlexColumnWidth(.48),
                    3: pw.FlexColumnWidth(.94),
                  },
                  children: <pw.TableRow>[
                    pw.TableRow(
                      children: <pw.Widget>[
                        _formCell(
                          '承运方代表签字',
                          height: 78,
                          fontSize: 9,
                        ),
                        _signatureCell(
                          fields.carrierRep,
                          signatureDate,
                          height: 78,
                        ),
                        _formCell('备注', height: 78, fontSize: 8),
                        _formCell(fields.remark, height: 78, fontSize: 9),
                      ],
                    ),
                  ],
                ),
                pw.Container(
                  decoration: const pw.BoxDecoration(
                    border: pw.Border(
                      left: pw.BorderSide(
                        color: PdfColors.black,
                        width: .8,
                      ),
                      right: pw.BorderSide(
                        color: PdfColors.black,
                        width: .8,
                      ),
                      bottom: pw.BorderSide(
                        color: PdfColors.black,
                        width: .8,
                      ),
                    ),
                  ),
                  padding: const pw.EdgeInsets.fromLTRB(6, 4, 6, 4),
                  child: pw.Text(
                    '说明：\n'
                    '1. 此表格一式两份；\n'
                    '2. 服务方需据实填写，承运方代表应核对后签字确认。',
                    style: const pw.TextStyle(
                      fontSize: 9,
                      lineSpacing: 2.5,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
                pw.Spacer(),
                pw.Center(
                  child: pw.Text(
                    '（航司留存联）',
                    style: pw.TextStyle(
                      fontSize: 11,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
                pw.SizedBox(height: 8),
              ],
            );
          },
        ),
      );
    }
    return document.save();
  }

  pw.Widget _formCell(
    String text, {
    bool header = false,
    double height = 46,
    double fontSize = 9,
  }) {
    return pw.Container(
      height: height,
      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 6),
      alignment: pw.Alignment.center,
      child: pw.Text(
        text,
        textAlign: pw.TextAlign.center,
        style: pw.TextStyle(
          fontSize: header ? 8 : fontSize,
          fontWeight: pw.FontWeight.bold,
          lineSpacing: 2.2,
        ),
      ),
    );
  }

  pw.Widget _signatureCell(
    String value,
    String date, {
    required double height,
  }) {
    return pw.Container(
      height: height,
      padding: const pw.EdgeInsets.fromLTRB(7, 5, 7, 5),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        mainAxisAlignment: pw.MainAxisAlignment.center,
        children: <pw.Widget>[
          pw.Text(
            value.trim().isEmpty ? '' : value.trim(),
            style: pw.TextStyle(
              fontSize: 11,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.SizedBox(height: 5),
          pw.Text(
            '签字日期：${date.trim()}',
            style: pw.TextStyle(
              fontSize: 8,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Future<Uint8List> buildPdfBytes(List<String> signPhotoPaths) async {
    final pw.Document document = pw.Document();
    int addedPages = 0;
    for (final String path in signPhotoPaths) {
      final Uint8List? bytes = await PhotoStorage.readBytes(path);
      if (bytes == null || bytes.isEmpty) {
        continue;
      }
      final pw.MemoryImage image = pw.MemoryImage(bytes);
      document.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4.landscape,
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

  Future<void> deliverPdf(
    Uint8List bytes, {
    Rect? sharePositionOrigin,
    String? fileName,
    String subject = '安检签单合并PDF',
  }) async {
    await deliverPdfBytes(
      bytes,
      fileName: fileName ?? '安检签单_${DateTime.now().millisecondsSinceEpoch}.pdf',
      subject: subject,
      sharePositionOrigin: sharePositionOrigin,
    );
  }
}
