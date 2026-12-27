import 'dart:convert';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

import '../models/task.dart';
import 'photo_storage_common.dart';

export 'photo_storage_common.dart';

/// Web photos are compressed to JPEG and stored as data URLs in the task
/// database. sqflite_common_ffi_web persists that database in IndexedDB.
class PhotoStorage {
  PhotoStorage({ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  Future<String?> pickAndPersist(
    ImageSource source, {
    required String taskId,
    PhotoKind kind = PhotoKind.sign,
  }) async {
    final XFile? picked = await _picker.pickImage(
      source: source,
      imageQuality: 92,
      maxWidth: 2400,
    );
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
    // Keeping the bytes with the persisted task record makes backup, reset,
    // deletion and offline reopening atomic across browser storage layers.
    return 'data:image/jpeg;base64,${base64Encode(bytes)}';
  }

  static Uint8List compressBytes(
    Uint8List sourceBytes, {
    required PhotoCompressionProfile profile,
  }) {
    return compressPhotoBytes(sourceBytes, profile: profile);
  }

  static Future<Uint8List?> readBytes(String path) async {
    if (!path.startsWith('data:image/')) {
      return null;
    }
    final int comma = path.indexOf(',');
    if (comma < 0 || comma == path.length - 1) {
      return null;
    }
    try {
      return base64Decode(path.substring(comma + 1));
    } catch (_) {
      return null;
    }
  }

  static Future<int> byteLength(String path) async {
    final Uint8List? bytes = await readBytes(path);
    return bytes?.lengthInBytes ?? 0;
  }

  Future<void> deletePaths(Iterable<String> paths) async {
    // Web photos live inside the persisted SQLite/IndexedDB records. Clearing
    // the photo rows and task JSON is the durable delete operation.
  }
}
