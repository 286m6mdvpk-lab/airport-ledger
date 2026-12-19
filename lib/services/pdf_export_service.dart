import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../models/task.dart';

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
