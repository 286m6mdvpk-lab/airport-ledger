import 'dart:io';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/task.dart';
import 'photo_storage_common.dart';

export 'photo_storage_common.dart';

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
    // XFile.readAsBytes also supports Android content URIs.
    final Uint8List sourceBytes = await picked.readAsBytes();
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
    return compressPhotoBytes(sourceBytes, profile: profile);
  }

  static Future<Uint8List?> readBytes(String path) async {
    try {
      final File file = File(path);
      if (!await file.exists()) {
        return null;
      }
      return await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  static Future<int> byteLength(String path) async {
    try {
      final File file = File(path);
      return await file.exists() ? await file.length() : 0;
    } catch (_) {
      return 0;
    }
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
