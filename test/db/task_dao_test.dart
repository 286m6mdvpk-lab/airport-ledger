import 'dart:io';

import 'package:airport_ledger/db/task_dao.dart';
import 'package:airport_ledger/models/task.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

void main() {
  late TaskDao dao;

  setUp(() async {
    ffi.sqfliteFfiInit();
    dao = TaskDao(
      databaseFactory: ffi.databaseFactoryFfi,
      databasePath: ffi.inMemoryDatabasePath,
    );
  });

  tearDown(() async {
    await dao.close();
  });

  test('persists active task and returns it after reopen within same DAO', () async {
    final LedgerTask task = LedgerTask.create().copyWith(
      notifiedAtMillis: 1000,
      fields: const TaskFields(gate: 'A12'),
      photoPath: '/local/a.jpg',
      recognitionStatus: RecognitionStatus.pending,
    );

    await dao.upsert(task);
    final LedgerTask? restored = await dao.getLatestActiveTask();

    expect(restored, isNotNull);
    expect(restored!.id, task.id);
    expect(restored.fields.gate, 'A12');
    expect(restored.photoPath, '/local/a.jpg');
    expect(restored.recognitionStatus, RecognitionStatus.pending);
  });

  test('completed task is excluded from latest active task', () async {
    final LedgerTask active = LedgerTask.create();
    final LedgerTask completed = LedgerTask.create().copyWith(
      withdrawAtMillis: DateTime(2026, 12, 17, 20, 30).millisecondsSinceEpoch,
    );

    await dao.upsert(completed);
    await dao.upsert(active);

    final LedgerTask? restored = await dao.getLatestActiveTask();
    expect(restored?.id, active.id);
    expect((await dao.getAllTasks()).length, 2);
  });

  test('latest task keeps a completed task visible after restart', () async {
    final LedgerTask completed = LedgerTask.create().copyWith(
      notifiedAtMillis: 1000,
      withdrawAtMillis: 5000,
      photoPath: '/local/last.jpg',
      fields: const TaskFields(gate: 'B08', flightNo: 'CZ1234'),
    );
    await dao.upsert(completed);

    final LedgerTask? restored = await dao.getLatestTask();

    expect(restored?.id, completed.id);
    expect(restored?.isWithdrawn, isTrue);
    expect(restored?.photoPath, '/local/last.jpg');
    expect(restored?.fields.gate, 'B08');
  });

  test('times, photos and fields survive closing and reopening the database', () async {
    final Directory directory = await Directory.systemTemp.createTemp(
      'airport_ledger_db_',
    );
    final String databasePath = p.join(directory.path, 'restart.db');
    final TaskDao first = TaskDao(
      databaseFactory: ffi.databaseFactoryFfi,
      databasePath: databasePath,
    );
    final LedgerTask task = LedgerTask.create().copyWith(
      notifiedAtMillis: 1000,
      arrivedAtMillis: 2000,
      startCheckAtMillis: 3000,
      photoPath: '/local/offline.jpg',
      fields: const TaskFields(
        gate: 'A12',
        baggageCount: 4,
        securityStaff: <String>['张三', '李四'],
        flightNo: 'CZ1234',
        aircraftNo: 'B-1234',
        carrierRep: '南方航空',
      ),
      recognitionStatus: RecognitionStatus.pending,
    );
    await first.upsert(task);
    await first.close();

    final TaskDao reopened = TaskDao(
      databaseFactory: ffi.databaseFactoryFfi,
      databasePath: databasePath,
    );
    addTearDown(() async {
      await reopened.close();
      await directory.delete(recursive: true);
    });

    final LedgerTask? restored = await reopened.getById(task.id);

    expect(restored, isNotNull);
    expect(restored!.notifiedAtMillis, 1000);
    expect(restored.arrivedAtMillis, 2000);
    expect(restored.startCheckAtMillis, 3000);
    expect(restored.photoPath, '/local/offline.jpg');
    expect(restored.recognitionStatus, RecognitionStatus.pending);
    expect(restored.fields.gate, 'A12');
    expect(restored.fields.baggageCount, 4);
    expect(restored.fields.securityStaff, <String>['张三', '李四']);
  });

  test('photos table persists paths and survives database reopen', () async {
    final Directory directory = await Directory.systemTemp.createTemp(
      'airport_ledger_photos_',
    );
    final String databasePath = p.join(directory.path, 'photos.db');
    final TaskDao first = TaskDao(
      databaseFactory: ffi.databaseFactoryFfi,
      databasePath: databasePath,
    );
    final Task task = Task.create().copyWith(
      photoPath: '/local/first.jpg',
      recognitionStatus: RecognitionStatus.pending,
    );
    await first.upsert(task);
    await first.insertPhoto(
      taskId: task.id,
      path: '/local/first.jpg',
      createdAt: 1000,
    );
    await first.insertPhoto(
      taskId: task.id,
      path: '/local/second.jpg',
      createdAt: 2000,
    );
    await first.close();

    final TaskDao reopened = TaskDao(
      databaseFactory: ffi.databaseFactoryFfi,
      databasePath: databasePath,
    );
    addTearDown(() async {
      await reopened.close();
      await directory.delete(recursive: true);
    });

    final List<TaskPhoto> photos = await reopened.getPhotosByTaskId(task.id);
    final Task? restored = await reopened.getById(task.id);

    expect(
      photos.map((TaskPhoto photo) => photo.path),
      <String>['/local/first.jpg', '/local/second.jpg'],
    );
    expect(restored?.photoPath, '/local/first.jpg');
    expect(restored?.recognitionStatus, RecognitionStatus.pending);
  });
}
