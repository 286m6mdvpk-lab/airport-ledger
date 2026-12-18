import 'package:flutter/services.dart';

abstract class ClipboardWriter {
  Future<void> writeText(String text);
}

class SystemClipboardWriter implements ClipboardWriter {
  const SystemClipboardWriter();

  @override
  Future<void> writeText(String text) {
    return Clipboard.setData(ClipboardData(text: text));
  }
}
