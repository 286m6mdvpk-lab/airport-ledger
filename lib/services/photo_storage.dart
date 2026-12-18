import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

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
  }) async {
    final XFile? picked = await _picker.pickImage(
      source: source,
      imageQuality: 92,
      maxWidth: 2400,
    );
    if (picked == null) {
      return null;
    }
    return persistPickedFile(picked, taskId: taskId);
  }

  Future<String> persistPickedFile(
    XFile picked, {
    required String taskId,
  }) async {
    final Directory documents = await _documentsDirectoryProvider();
    final Directory photosDirectory = Directory(
      p.join(documents.path, 'ledger_photos'),
    );
    await photosDirectory.create(recursive: true);
    final String extension = p.extension(picked.path).isEmpty
        ? '.jpg'
        : p.extension(picked.path).toLowerCase();
    final String safeTaskId = taskId.replaceAll(
      RegExp(r'[^a-zA-Z0-9_-]'),
      '_',
    );
    final String fileName = '${safeTaskId}_${DateTime.now().microsecondsSinceEpoch}$extension';
    final String targetPath = p.join(photosDirectory.path, fileName);
    final File sourceFile = File(picked.path);
    final String partialPath = '$targetPath.part';
    final File partialFile = File(partialPath);
    try {
      await sourceFile.copy(partialPath);
      await partialFile.rename(targetPath);
      return targetPath;
    } catch (error) {
      if (await partialFile.exists()) {
        await partialFile.delete();
      }
      rethrow;
    }
  }
}
