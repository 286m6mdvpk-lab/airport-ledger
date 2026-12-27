import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

sqflite.DatabaseFactory defaultDatabaseFactory() => databaseFactoryFfiWeb;

Future<String> resolveDatabasePath({
  required String databaseName,
  String? explicitPath,
}) async {
  if (explicitPath != null && explicitPath.trim().isNotEmpty) {
    return explicitPath;
  }
  // sqflite_common_ffi_web maps this name to persistent IndexedDB storage.
  return databaseName;
}
