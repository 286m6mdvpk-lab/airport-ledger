import 'package:sqflite/sqflite.dart' as sqflite;

import '../models/task.dart';
import 'database_factory.dart';

class TaskDao {
  TaskDao({this.databaseFactory, this.databasePath});

  static const String _databaseName = 'airport_ledger.db';
  static const String _tableName = 'tasks';
  static const int _databaseVersion = 5;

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
    'box_note',
    'battery_items_json',
    'battery_disposition',
    'service_staff_mode',
    'photos_json',
    'recognition_status',
    'sent_to_group',
    'photos_cleared',
    'growth_level',
    'start_check_manual',
    'check_complete_manual',
    'manual_ocr_fields_json',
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
    'box_note',
    'battery_items_json',
    'battery_disposition',
    'service_staff_mode',
    'photos_json',
    'recognition_status',
    'sent_to_group',
    'photos_cleared',
    'growth_level',
    'start_check_manual',
    'check_complete_manual',
    'manual_ocr_fields_json',
    'updated_at',
  };

  final sqflite.DatabaseFactory? databaseFactory;
  final String? databasePath;
  Future<sqflite.Database>? _databaseFuture;

  Future<sqflite.Database> get database {
    return _databaseFuture ??= _openDatabase();
  }

  Future<sqflite.Database> _openDatabase() async {
    final sqflite.DatabaseFactory factory = databaseFactory ?? defaultDatabaseFactory();
    final String path = await resolveDatabasePath(
      databaseName: _databaseName,
      explicitPath: databasePath,
    );
    return factory.openDatabase(
      path,
      options: sqflite.OpenDatabaseOptions(
        version: _databaseVersion,
        onCreate: (sqflite.Database db, int version) async {
          await _createSchema(db);
        },
        onUpgrade:
            (
              sqflite.Database db,
              int oldVersion,
              int newVersion,
            ) async {
              // First-stage test builds intentionally do not migrate older
              // experimental schemas. Runtime data written on v4 is preserved.
              if (oldVersion < 4) {
                await db.execute('DROP TABLE IF EXISTS photos');
                await db.execute('DROP TABLE IF EXISTS audit_logs');
                await db.execute('DROP TABLE IF EXISTS diagnostic_logs');
                await db.execute('DROP TABLE IF EXISTS app_settings');
                await db.execute('DROP TABLE IF EXISTS $_tableName');
                await _createSchema(db);
              } else if (oldVersion < 5) {
                await db.execute(
                  'ALTER TABLE $_tableName ADD COLUMN '
                  'manual_ocr_fields_json TEXT NOT NULL DEFAULT \'\'[]\'\'',
                );
              }
            },
      ),
    );
  }

  Future<void> _createSchema(sqflite.Database db) async {
    await _createTasksTable(db);
    await _createPhotosTable(db);
    await _createAuditLogsTable(db);
    await _createDiagnosticLogsTable(db);
    await _createSettingsTable(db);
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
        baggage_count INTEGER,
        staff_count INTEGER,
        inspector TEXT NOT NULL DEFAULT '',
        carrier_rep TEXT NOT NULL DEFAULT '',
        ground_staff TEXT NOT NULL DEFAULT '',
        remark TEXT NOT NULL DEFAULT '',
        check_result TEXT NOT NULL DEFAULT '未检查出锂电池设备（含锂电池设备）',
        task_type TEXT NOT NULL DEFAULT '溢出行李安检',
        box_note TEXT NOT NULL DEFAULT '',
        battery_items_json TEXT NOT NULL DEFAULT '[]',
        battery_disposition TEXT NOT NULL DEFAULT '已让旅客随身携带',
        service_staff_mode TEXT NOT NULL DEFAULT 'automatic',
        photos_json TEXT NOT NULL DEFAULT '[]',
        recognition_status TEXT NOT NULL DEFAULT 'idle',
        sent_to_group INTEGER NOT NULL DEFAULT 0,
        photos_cleared INTEGER NOT NULL DEFAULT 0,
        growth_level INTEGER NOT NULL DEFAULT 1,
        start_check_manual INTEGER NOT NULL DEFAULT 0,
        check_complete_manual INTEGER NOT NULL DEFAULT 0,
        manual_ocr_fields_json TEXT NOT NULL DEFAULT '[]',
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_tasks_priority '
      'ON $_tableName(leave_time, updated_at DESC)',
    );
    await db.execute(
      'CREATE INDEX idx_tasks_notify_time ON $_tableName(notify_time DESC)',
    );
    await db.execute(
      'CREATE INDEX idx_tasks_gate_flight ON $_tableName(gate, flight_no)',
    );
  }

  Future<void> _createPhotosTable(sqflite.Database db) async {
    await db.execute('''
      CREATE TABLE photos (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        task_id TEXT NOT NULL,
        path TEXT NOT NULL,
        kind TEXT NOT NULL DEFAULT 'sign',
        created_at INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_photos_task_kind '
      'ON photos(task_id, kind, created_at)',
    );
  }

  Future<void> _createAuditLogsTable(sqflite.Database db) async {
    await db.execute('''
      CREATE TABLE audit_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        task_id TEXT NOT NULL,
        field_name TEXT NOT NULL,
        old_value TEXT NOT NULL DEFAULT '',
        new_value TEXT NOT NULL DEFAULT '',
        changed_at INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_audit_task_time '
      'ON audit_logs(task_id, changed_at DESC)',
    );
  }

  Future<void> _createDiagnosticLogsTable(sqflite.Database db) async {
    await db.execute('''
      CREATE TABLE diagnostic_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        task_id TEXT,
        category TEXT NOT NULL,
        message TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_diagnostic_time '
      'ON diagnostic_logs(created_at DESC)',
    );
  }

  Future<void> _createSettingsTable(sqflite.Database db) async {
    await db.execute('''
      CREATE TABLE app_settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
  }

  Future<Task> createDefaultTask() async {
    final Task task = Task.create();
    await upsert(task);
    return task;
  }

  Future<Task?> getById(String id) async {
    final sqflite.Database db = await database;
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

  Future<void> upsert(Task task) async {
    final sqflite.Database db = await database;
    await db.insert(
      _tableName,
      task.toDatabaseMap(),
      conflictAlgorithm: sqflite.ConflictAlgorithm.replace,
    );
  }

  Future<int> insertPhoto({
    required String taskId,
    required String path,
    PhotoKind kind = PhotoKind.sign,
    int? createdAt,
  }) async {
    final sqflite.Database db = await database;
    return db.insert('photos', <String, Object?>{
      'task_id': taskId,
      'path': path,
      'kind': kind.name,
      'created_at': createdAt ?? DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<List<TaskPhoto>> getPhotosByTaskId(String taskId) async {
    final sqflite.Database db = await database;
    final List<Map<String, Object?>> rows = await db.query(
      'photos',
      columns: <String>['id', 'task_id', 'path', 'kind', 'created_at'],
      where: 'task_id = ?',
      whereArgs: <Object?>[taskId],
      orderBy: 'created_at ASC, id ASC',
    );
    return rows.map(TaskPhoto.fromDatabaseMap).toList(growable: false);
  }

  Future<List<TaskPhoto>> getPhotosForTaskIds(List<String> taskIds) async {
    if (taskIds.isEmpty) {
      return const <TaskPhoto>[];
    }
    final sqflite.Database db = await database;
    final String placeholders = List<String>.filled(taskIds.length, '?').join(',');
    final List<Map<String, Object?>> rows = await db.query(
      'photos',
      columns: <String>['id', 'task_id', 'path', 'kind', 'created_at'],
      where: 'task_id IN ($placeholders)',
      whereArgs: taskIds,
      orderBy: 'created_at ASC, id ASC',
    );
    return rows.map(TaskPhoto.fromDatabaseMap).toList(growable: false);
  }

  Future<int> deletePhoto(int id) async {
    final sqflite.Database db = await database;
    return db.delete('photos', where: 'id = ?', whereArgs: <Object?>[id]);
  }

  Future<int> clearPhotosForTask(String taskId) async {
    final sqflite.Database db = await database;
    return db.delete(
      'photos',
      where: 'task_id = ?',
      whereArgs: <Object?>[taskId],
    );
  }

  Future<int> update(Task task) async {
    final sqflite.Database db = await database;
    final int now = DateTime.now().millisecondsSinceEpoch;
    final Map<String, Object?> values = task.toDatabaseMap()..['updated_at'] = now;
    return db.update(
      _tableName,
      values,
      where: 'id = ?',
      whereArgs: <Object?>[task.id],
    );
  }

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
    final sqflite.Database db = await database;
    final Map<String, Object?> values = <String, Object?>{...changes}
      ..['updated_at'] = DateTime.now().millisecondsSinceEpoch;
    return db.update(
      _tableName,
      values,
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<List<Task>> listTasks({
    String? status,
    String? query,
    int? limit,
    int? offset,
  }) async {
    final sqflite.Database db = await database;
    final List<String> clauses = <String>[];
    final List<Object?> args = <Object?>[];
    if (status != null && status.trim().isNotEmpty) {
      if (status == 'active') {
        clauses.add('leave_time IS NULL');
      } else if (status == 'completed') {
        clauses.add('leave_time IS NOT NULL');
      } else {
        clauses.add('status = ?');
        args.add(status);
      }
    }
    final String keyword = (query ?? '').trim();
    if (keyword.isNotEmpty) {
      final String pattern = '%$keyword%';
      clauses.add(
        '(gate LIKE ? OR flight_no LIKE ? OR airline LIKE ? '
        'OR aircraft_no LIKE ? OR remark LIKE ? '
        "OR strftime('%Y-%m-%d', notify_time / 1000, 'unixepoch', 'localtime') LIKE ?)",
      );
      args.addAll(<Object?>[
        pattern,
        pattern,
        pattern,
        pattern,
        pattern,
        pattern,
      ]);
    }
    final List<Map<String, Object?>> rows = await db.query(
      _tableName,
      columns: columns,
      where: clauses.isEmpty ? null : clauses.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy:
          'CASE WHEN leave_time IS NULL THEN 0 ELSE 1 END, '
          'updated_at DESC, created_at DESC',
      limit: limit,
      offset: offset,
    );
    return rows.map(Task.fromDatabaseMap).toList(growable: false);
  }

  Future<Task?> getLatestActiveTask() async {
    final List<Task> tasks = await listTasks(status: 'active', limit: 1);
    return tasks.isEmpty ? null : tasks.first;
  }

  Future<Task?> getLatestTask() async {
    final List<Task> tasks = await listTasks(limit: 1);
    return tasks.isEmpty ? null : tasks.first;
  }

  Future<List<Task>> getAllTasks() => listTasks();

  Future<void> insertAuditLogs(List<AuditLog> logs) async {
    if (logs.isEmpty) {
      return;
    }
    final sqflite.Database db = await database;
    final sqflite.Batch batch = db.batch();
    for (final AuditLog log in logs) {
      batch.insert('audit_logs', <String, Object?>{
        'task_id': log.taskId,
        'field_name': log.fieldName,
        'old_value': log.oldValue,
        'new_value': log.newValue,
        'changed_at': log.changedAt,
      });
    }
    await batch.commit(noResult: true);
  }

  Future<List<AuditLog>> getAuditLogs(String taskId) async {
    final sqflite.Database db = await database;
    final List<Map<String, Object?>> rows = await db.query(
      'audit_logs',
      where: 'task_id = ?',
      whereArgs: <Object?>[taskId],
      orderBy: 'changed_at DESC, id DESC',
    );
    return rows.map(AuditLog.fromDatabaseMap).toList(growable: false);
  }

  Future<void> insertDiagnosticLog({
    String? taskId,
    required String category,
    required String message,
    int? createdAt,
  }) async {
    final sqflite.Database db = await database;
    await db.insert('diagnostic_logs', <String, Object?>{
      'task_id': taskId,
      'category': category,
      'message': message,
      'created_at': createdAt ?? DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<List<DiagnosticLog>> getDiagnosticLogs({int limit = 200}) async {
    final sqflite.Database db = await database;
    final List<Map<String, Object?>> rows = await db.query(
      'diagnostic_logs',
      orderBy: 'created_at DESC, id DESC',
      limit: limit,
    );
    return rows.map(DiagnosticLog.fromDatabaseMap).toList(growable: false);
  }

  Future<String?> getSetting(String key) async {
    final sqflite.Database db = await database;
    final List<Map<String, Object?>> rows = await db.query(
      'app_settings',
      columns: <String>['value'],
      where: 'key = ?',
      whereArgs: <Object?>[key],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['value']?.toString();
  }

  Future<void> setSetting(String key, String value) async {
    final sqflite.Database db = await database;
    await db.insert(
      'app_settings',
      <String, Object?>{
        'key': key,
        'value': value,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: sqflite.ConflictAlgorithm.replace,
    );
  }

  Future<int> deleteById(String id) async {
    final sqflite.Database db = await database;
    return db.transaction<int>((sqflite.Transaction txn) async {
      await txn.delete('photos', where: 'task_id = ?', whereArgs: <Object?>[id]);
      await txn.delete(
        'audit_logs',
        where: 'task_id = ?',
        whereArgs: <Object?>[id],
      );
      await txn.delete(
        'diagnostic_logs',
        where: 'task_id = ?',
        whereArgs: <Object?>[id],
      );
      return txn.delete(
        _tableName,
        where: 'id = ?',
        whereArgs: <Object?>[id],
      );
    });
  }

  Future<void> close() async {
    final Future<sqflite.Database>? future = _databaseFuture;
    _databaseFuture = null;
    if (future != null) {
      await (await future).close();
    }
  }
}
