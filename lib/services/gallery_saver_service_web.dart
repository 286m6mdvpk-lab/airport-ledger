import 'dart:convert';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'photo_storage.dart';

abstract interface class GallerySaver {
  Future<void> saveImages(List<String> paths);
}

/// On the web "save" means downloading the selected compressed photos.
/// We keep this behind the existing interface so group-share business logic
/// and the native gallery implementation remain unchanged.
class GalGallerySaver implements GallerySaver {
  const GalGallerySaver();

  @override
  Future<void> saveImages(List<String> paths) async {
    for (int index = 0; index < paths.length; index += 1) {
      final Uint8List? bytes = await PhotoStorage.readBytes(paths[index]);
      if (bytes == null || bytes.isEmpty) {
        continue;
      }
      final String dataUrl = 'data:image/jpeg;base64,${base64Encode(bytes)}';
      final web.HTMLAnchorElement anchor = web.HTMLAnchorElement()
        ..href = dataUrl
        ..download = '安检照片_${DateTime.now().millisecondsSinceEpoch}_${index + 1}.jpg'
        ..style.display = 'none';
      web.document.body?.appendChild(anchor);
      anchor.click();
      anchor.remove();
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
  }
}
