import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../services/photo_storage.dart';

class StoredPhotoImage extends StatelessWidget {
  const StoredPhotoImage({
    super.key,
    required this.path,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.placeholder,
  });

  final String path;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Widget? placeholder;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: PhotoStorage.readBytes(path),
      builder: (BuildContext context, AsyncSnapshot<Uint8List?> snapshot) {
        final Uint8List? bytes = snapshot.data;
        if (bytes != null && bytes.isNotEmpty) {
          return Image.memory(
            bytes,
            width: width,
            height: height,
            fit: fit,
            gaplessPlayback: true,
          );
        }
        if (snapshot.connectionState != ConnectionState.done) {
          return SizedBox(
            width: width,
            height: height,
            child: const ColoredBox(
              color: Color(0xFFECEFF1),
              child: Icon(Icons.image_outlined, color: Color(0xFF78909C)),
            ),
          );
        }
        return placeholder ??
            SizedBox(
              width: width,
              height: height,
              child: const ColoredBox(
                color: Color(0xFFECEFF1),
                child: Icon(Icons.broken_image_outlined),
              ),
            );
      },
    );
  }
}
