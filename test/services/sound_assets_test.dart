import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('bundled block sound assets are small valid WAV files', () {
    const Map<String, int> expectedSizes = <String, int>{
      'assets/audio/ui_tap.wav': 4500,
      'assets/audio/stone_dig.wav': 12000,
      'assets/audio/wood_dig.wav': 14000,
      'assets/audio/chest_open.wav': 30000,
    };

    for (final MapEntry<String, int> entry in expectedSizes.entries) {
      final File file = File(entry.key);
      expect(file.existsSync(), isTrue, reason: entry.key);
      final List<int> bytes = file.readAsBytesSync();
      expect(String.fromCharCodes(bytes.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(bytes.sublist(8, 12)), 'WAVE');
      expect(bytes.length, greaterThan(entry.value));
      expect(bytes.length, lessThan(50000));
    }
  });
}
