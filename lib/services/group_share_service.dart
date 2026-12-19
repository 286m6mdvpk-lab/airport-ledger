import 'dart:ui';

import 'package:share_plus/share_plus.dart';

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
    await SharePlus.instance.share(
      ShareParams(
        text: text,
        files: imagePaths
            .map((String path) => XFile(path, mimeType: 'image/jpeg'))
            .toList(growable: false),
        subject: '现场安检台账',
        sharePositionOrigin: sharePositionOrigin,
      ),
    );
  }
}
