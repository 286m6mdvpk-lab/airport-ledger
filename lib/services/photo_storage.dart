import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/task.dart';

class PhotoCompressionProfile {
  const PhotoCompressionProfile({
    required this.maxSide,
    required this.quality,
  });

  static const PhotoCompressionProfile sign = PhotoCompressionProfile(
    maxSide: 2000,
    quality: 85,
  );

  static const PhotoCompressionProfile luggage = PhotoCompressionProfile(
    maxSide: 1600,
    quality: 78,
  );

  static const PhotoCompressionProfile battery = PhotoCompressionProfile(
    maxSide: 1600,
    quality: 78,
  );

  factory PhotoCompressionProfile.forKind(PhotoKind kind) {
    return switch (kind) {
      PhotoKind.sign => sign,
      PhotoKind.luggage => luggage,
      PhotoKind.battery => battery,
    };
  }

  final int maxSide;
  final int quality;
}

class PhotoStorage {
  PhotoStorage({
    ImagePicker? picker,
    Future<Directory> Function()? documentsDirectoryProvider,
  }) : _picker = picker ?? ImagePicker(),
       _documentsDirectoryProvider = documentsDirectoryProvider ?? getApplicationDocumentsDirectory;

  final ImagePicker _picker;
  final Future<Directory> Function() _documentsDirectoryProvider;

  Future<String?> pickAndPersist(
    ImageSource source, {
    required String taskId,
    PhotoKind kind = PhotoKind.sign,
  }) async {
    final XFile? picked = await _picker.pickImage(source: source);
    if (picked == null) {
      return null;
    }
    return persistPickedFile(picked, taskId: taskId, kind: kind);
  }

  Future<String> persistPickedFile(
    XFile picked, {
    required String taskId,
    PhotoKind kind = PhotoKind.sign,
  }) async {
    final Uint8List sourceBytes = await File(picked.path).readAsBytes();
    final Uint8List compressed = compressBytes(
      sourceBytes,
      profile: PhotoCompressionProfile.forKind(kind),
    );
    return persistBytes(compressed, taskId: taskId, kind: kind);
  }

  Future<String> persistBytes(
    Uint8List bytes, {
    required String taskId,
    PhotoKind kind = PhotoKind.sign,
  }) async {
    final Directory documents = await _documentsDirectoryProvider();
    final Directory photosDirectory = Directory(
      p.join(documents.path, 'ledger_photos'),
    );
    await photosDirectory.create(recursive: true);
    final String safeTaskId = taskId.replaceAll(
      RegExp(r'[^a-zA-Z0-9_-]'),
      '_',
    );
    final String fileName =
        '${safeTaskId}_${kind.name}_${DateTime.now().microsecondsSinceEpoch}.jpg';
    final String targetPath = p.join(photosDirectory.path, fileName);
    final String partialPath = '$targetPath.part';
    final File partialFile = File(partialPath);
    try {
      await partialFile.writeAsBytes(bytes, flush: true);
      await partialFile.rename(targetPath);
      return targetPath;
    } catch (_) {
      if (await partialFile.exists()) {
        await partialFile.delete();
      }
      rethrow;
    }
  }

  static Uint8List compressBytes(
    Uint8List sourceBytes, {
    required PhotoCompressionProfile profile,
  }) {
    final img.Image? decoded = img.decodeImage(sourceBytes);
    if (decoded == null) {
      throw const FormatException('照片无法解码，请重新拍摄或选择');
    }
    img.Image image = img.bakeOrientation(decoded);
    final int longestSide = image.width > image.height ? image.width : image.height;
    if (longestSide > profile.maxSide) {
      final double scale = profile.maxSide / longestSide;
      image = img.copyResize(
        image,
        width: (image.width * scale).round().clamp(1, profile.maxSide),
        height: (image.height * scale).round().clamp(1, profile.maxSide),
        interpolation: img.Interpolation.average,
      );
    }
    return Uint8List.fromList(img.encodeJpg(image, quality: profile.quality));
  }

  Future<void> deletePaths(Iterable<String> paths) async {
    for (final String path in paths) {
      final File file = File(path);
      try {
        if (await file.exists()) {
          await file.delete();
        }
      } catch (_) {
        // A missing or locked file must not prevent task cleanup.
      }
    }
  }
}
