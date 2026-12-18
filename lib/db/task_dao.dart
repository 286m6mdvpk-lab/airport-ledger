import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart' as sqflite;

import '../models/task.dart';

class TaskDao {
  TaskDao({this.databaseFactory, this.databasePath});

  static const String _databaseName = 'airport_ledger.db';
  static const String _tableName = 'tasks';
  static const int _databaseVersion = 3;

  static const List<String> columns = <String>[
    'id',
    'status',
    'notify_time',
    'arrive_time',
    'start_check_time',
    'leave_time',
    'end_check_time',
    'airline',
    'flight_date',
    'flight_no',
    'aircraft_no',
    'gate',
    'baggage_count',
    'staff_count',
    'inspector',
    'carrier_rep',
    'ground_staff',
    'remark',
    'check_result',
    'task_type',
    'photos_json',
    'recognition_status',
    'created_at',
    'updated_at',
  ];

  static const Set<String> _updatableColumns = <String>{
    'status',
    'notify_time',
    'arrive_time',
    'start_check_time',
    'leave_time',
    'end_check_time',
    'airline',
    'flight_date',
    'flight_no',
    'aircraft_no',
    'gate',
    'baggage_count',
    'staff_count',
    'inspector',
    'carrier_rep',
    'ground_staff',
    'remark',
    'check_result',
    'task_type',
    'photos_json',
    'recognition_status',
    'updated_at',
  };

  final sqflite.DatabaseFactory? databaseFactory;
  final String? databasePath;
  Future<sqflite.Database>? _databaseFuture;

  Future<sqflite.Database> get _database {
    return _databaseFuture ??= _openDatabase();
  }

  Future<sqflite.Database> _openDatabase() async {
    final sqflite.DatabaseFactory factory = databaseFactory ?? sqflite.databaseFactory;
    final String path = databasePath ?? p.join(await sqflite.getDatabasesPath(), _databaseName);
    return factory.openDatabase(
      path,
      options: sqflite.OpenDatabaseOptions(
        version: _databaseVersion,
        onCreate: (sqflite.Database db, int version) async {
          await _createTasksTable(db);
          await _createPhotosTable(db);
        },
        onUpgrade:
            (
              sqflite.Database db,
              int oldVersion,
              int newVersion,
            ) async {
              if (oldVersion < 2) {
                // Version 1 stored a JSON payload and is incompatible with the
                // explicit-column task schema.
                await db.execute('DROP TABLE IF EXISTS $_tableName');
                await _createTasksTable(db);
                await _createPhotosTable(db);
              } else if (oldVersion < 3) {
                await db.execute(
                  'ALTER TABLE $_tableName ADD COLUMN task_type '
                  "TEXT NOT NULL DEFAULT '溢出行李安检'",
                );
                await _createPhotosTable(db);
              }
            },
      ),
    );
  }

  Future<void> _createTasksTable(sqflite.Database db) async {
    await db.execute('''
      CREATE TABLE $_tableName (
        id TEXT PRIMARY KEY,
        status TEXT NOT NULL DEFAULT '待通知',
        notify_time INTEGER,
        arrive_time INTEGER,
        start_check_time INTEGER,
        leave_time INTEGER,
        end_check_time INTEGER,
        airline TEXT NOT NULL DEFAULT '',
        flight_date TEXT NOT NULL DEFAULT '',
        flight_no TEXT NOT NULL DEFAULT '',
        aircraft_no TEXT NOT NULL DEFAULT '',
        gate TEXT NOT NULL DEFAULT '',
        baggage_count INTEGER NOT NULL DEFAULT 0,
        staff_count INTEGER NOT NULL DEFAULT 0,
        inspector TEXT NOT NULL DEFAULT '',
        carrier_rep TEXT NOT NULL DEFAULT '',
        ground_staff TEXT NOT NULL DEFAULT '',
        remark TEXT NOT NULL DEFAULT '',
        check_result TEXT NOT NULL DEFAULT '未检查出锂电池设备（含锂电池设备）',
        task_type TEXT NOT NULL DEFAULT '溢出行李安检',
        photos_json TEXT NOT NULL DEFAULT '[]',
        recognition_status TEXT NOT NULL DEFAULT 'idle',
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_tasks_status_updated '
      'ON $_tableName(status, updated_at DESC)',
    );
    await db.execute(
      'CREATE INDEX idx_tasks_updated_at '
      'ON $_tableName(updated_at DESC)',
    );
  }

  Future<void> _createPhotosTable(sqflite.Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS photos (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        task_id TEXT NOT NULL,
        path TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_photos_task_id '
      'ON photos(task_id, created_at)',
    );
  }

  /// Creates and persists a task with the aviation-ledger defaults.
  Future<Task> createDefaultTask() async {
    final Task task = Task.create();
    await upsert(task);
    return task;
  }

  Future<Task?> getById(String id) async {
    final sqflite.Database db = await _database;
    final List<Map<String, Object?>> rows = await db.query(
      _tableName,
      columns: columns,
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return Task.fromDatabaseMap(rows.first);
  }

  /// Inserts or replaces a complete task row.
  Future<void> upsert(Task task) async {
    final sqflite.Database db = await _database;
    await db.insert(
      _tableName,
      task.toDatabaseMap(),
      conflictAlgorithm: sqflite.ConflictAlgorithm.replace,
    );
  }

  Future<int> insertPhoto({
    required String taskId,
    required String path,
    int? createdAt,
  }) async {
    final sqflite.Database db = await _database;
    return db.insert('photos', <String, Object?>{
      'task_id': taskId,
      'path': path,
      'created_at': createdAt ?? DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<List<TaskPhoto>> getPhotosByTaskId(String taskId) async {
    final sqflite.Database db = await _database;
    final List<Map<String, Object?>> rows = await db.query(
      'photos',
      columns: <String>['id', 'task_id', 'path', 'created_at'],
      where: 'task_id = ?',
      whereArgs: <Object?>[taskId],
      orderBy: 'created_at ASC',
    );
    return rows.map(TaskPhoto.fromDatabaseMap).toList(growable: false);
  }

  /// Persists all editable fields of an existing task and refreshes updated_at.
  Future<int> update(Task task) async {
    final sqflite.Database db = await _database;
    final int now = DateTime.now().millisecondsSinceEpoch;
    final Map<String, Object?> values = task.toDatabaseMap()..['updated_at'] = now;
    return db.update(
      _tableName,
      values,
      where: 'id = ?',
      whereArgs: <Object?>[task.id],
    );
  }

  /// Updates a subset of columns. Unknown or immutable columns are rejected.
  Future<int> updateFields(
    String id,
    Map<String, Object?> changes,
  ) async {
    final Set<String> unknown = changes.keys
        .where((String key) => !_updatableColumns.contains(key))
        .toSet();
    if (unknown.isNotEmpty) {
      throw ArgumentError('Unsupported task columns: ${unknown.join(', ')}');
    }
    final sqflite.Database db = await _database;
    final Map<String, Object?> values = <String, Object?>{...changes};
    values['updated_at'] = DateTime.now().millisecondsSinceEpoch;
    return db.update(
      _tableName,
      values,
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<List<Task>> listTasks({
    String? status,
    int? limit,
    int? offset,
  }) async {
    final sqflite.Database db = await _database;
    final List<Map<String, Object?>> rows = await db.query(
      _tableName,
      columns: columns,
      where: status == null ? null : 'status = ?',
      whereArgs: status == null ? null : <Object?>[status],
      orderBy: 'updated_at DESC',
      limit: limit,
      offset: offset,
    );
    return rows.map(Task.fromDatabaseMap).toList(growable: false);
  }

  Future<Task?> getLatestActiveTask() async {
    final sqflite.Database db = await _database;
    final List<Map<String, Object?>> rows = await db.query(
      _tableName,
      columns: columns,
      where: 'leave_time IS NULL',
      orderBy: 'updated_at DESC',
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return Task.fromDatabaseMap(rows.first);
  }

  Future<Task?> getLatestTask() async {
    final sqflite.Database db = await _database;
    final List<Map<String, Object?>> rows = await db.query(
      _tableName,
      columns: columns,
      orderBy: 'updated_at DESC',
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return Task.fromDatabaseMap(rows.first);
  }

  Future<List<Task>> getAllTasks() {
    return listTasks();
  }

  Future<int> deleteById(String id) async {
    final sqflite.Database db = await _database;
    return db.delete(
      _tableName,
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> close() async {
    final Future<sqflite.Database>? future = _databaseFuture;
    _databaseFuture = null;
    if (future != null) {
      await (await future).close();
    }
  }
}
