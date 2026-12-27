import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:web/web.dart' as web;

Future<void> deliverPdfBytes(
  Uint8List bytes, {
  required String fileName,
  String subject = '安检签单合并PDF',
  Rect? sharePositionOrigin,
}) async {
  final String dataUrl = 'data:application/pdf;base64,${base64Encode(bytes)}';
  final web.HTMLAnchorElement anchor = web.HTMLAnchorElement()
    ..href = dataUrl
    ..download = fileName
    ..style.display = 'none';
  web.document.body?.appendChild(anchor);
  anchor.click();
  anchor.remove();
}
