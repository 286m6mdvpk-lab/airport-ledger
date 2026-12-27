import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

Future<void> deliverPdfBytes(
  Uint8List bytes, {
  required String fileName,
  String subject = '安检签单合并PDF',
  Rect? sharePositionOrigin,
}) async {
  final Directory temp = await getTemporaryDirectory();
  final File file = File('${temp.path}/$fileName');
  await file.writeAsBytes(bytes, flush: true);
  await SharePlus.instance.share(
    ShareParams(
      files: <XFile>[XFile(file.path, mimeType: 'application/pdf')],
      subject: subject,
      sharePositionOrigin: sharePositionOrigin,
    ),
  );
}
