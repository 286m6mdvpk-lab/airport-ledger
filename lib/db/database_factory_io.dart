import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart' as sqflite;

sqflite.DatabaseFactory defaultDatabaseFactory() => sqflite.databaseFactory;

Future<String> resolveDatabasePath({
  required String databaseName,
  String? explicitPath,
}) async {
  if (explicitPath != null && explicitPath.trim().isNotEmpty) {
    return explicitPath;
  }
  return p.join(await sqflite.getDatabasesPath(), databaseName);
}
