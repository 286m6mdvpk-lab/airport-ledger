import 'dart:typed_data';
import 'dart:ui';

import 'package:share_plus/share_plus.dart';

import 'photo_storage.dart';

abstract interface class GroupShareGateway {
  Future<void> share({
    required String text,
    required List<String> imagePaths,
    Rect? sharePositionOrigin,
  });
}

class SystemGroupShareGateway implements GroupShareGateway {
  const SystemGroupShareGateway();

  @override
  Future<void> share({
    required String text,
    required List<String> imagePaths,
    Rect? sharePositionOrigin,
  }) async {
    final List<XFile> files = <XFile>[];
    for (int index = 0; index < imagePaths.length; index += 1) {
      final Uint8List? bytes = await PhotoStorage.readBytes(imagePaths[index]);
      if (bytes == null || bytes.isEmpty) {
        continue;
      }
      files.add(
        XFile.fromData(
          bytes,
          mimeType: 'image/jpeg',
          name: 'ledger_photo_${index + 1}.jpg',
        ),
      );
    }
    await SharePlus.instance.share(
      ShareParams(
        text: text,
        files: files,
        subject: '现场安检台账',
        sharePositionOrigin: sharePositionOrigin,
      ),
    );
  }
}
