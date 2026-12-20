import 'dart:io';
import 'dart:typed_data';

import 'package:airport_ledger/services/sound_effect_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final List<String> themes = <String>[
    'rose',
    'sanrio',
    'spiderverse',
    'elden',
    'minecraft',
    'apple',
  ];
  final List<UiSoundEffect> effects = UiSoundEffect.values
      .where((UiSoundEffect effect) => !effect.isLegacy)
      .toList(growable: false);

  test('all sound packs contain all 17 original WAV files', () {
    expect(effects.length, 17);
    for (final String theme in themes) {
      for (final UiSoundEffect effect in effects) {
        final File file = File(
          'assets/audio/$theme/${effect.fileName}.wav',
        );
        expect(file.existsSync(), isTrue, reason: file.path);
        expect(file.lengthSync(), lessThan(300000), reason: file.path);
      }
    }
  });

  test('WAV files are mono 44.1kHz 16-bit, short and free of clipping', () {
    for (final String theme in themes) {
      for (final UiSoundEffect effect in effects) {
        final File file = File('assets/audio/$theme/${effect.fileName}.wav');
        final Uint8List bytes = file.readAsBytesSync();
        final ByteData data = ByteData.sublistView(bytes);
        expect(String.fromCharCodes(bytes.take(4)), 'RIFF');
        expect(String.fromCharCodes(bytes.skip(8).take(4)), 'WAVE');
        expect(data.getUint16(22, Endian.little), 1);
        expect(data.getUint32(24, Endian.little), 44100);
        expect(data.getUint16(34, Endian.little), 16);

        int peak = 0;
        for (int offset = 44; offset + 1 < bytes.length; offset += 2) {
          final int value = data.getInt16(offset, Endian.little).abs();
          if (value > peak) {
            peak = value;
          }
        }
        expect(peak, lessThan(32000), reason: file.path);
        expect(peak, greaterThan(500), reason: file.path);
      }
    }
  });

  test('restrained UI sounds keep audible per-theme differentiation', () {
    for (final UiSoundEffect effect in effects) {
      final List<int> reference = File(
        'assets/audio/rose/${effect.fileName}.wav',
      ).readAsBytesSync();
      for (final String theme in themes.skip(1)) {
        final List<int> current = File(
          'assets/audio/$theme/${effect.fileName}.wav',
        ).readAsBytesSync();
        expect(
          current,
          isNot(orderedEquals(reference)),
          reason: '$theme/${effect.fileName}.wav needs a subtle theme tint',
        );
      }
    }
  });
}
