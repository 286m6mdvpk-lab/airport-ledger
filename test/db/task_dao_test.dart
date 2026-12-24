import 'dart:io';

import 'package:airport_ledger/db/task_dao.dart';
import 'package:airport_ledger/models/task.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

void main() {
  late TaskDao dao;

  setUp(() {
    ffi.sqfliteFfiInit();
    dao = TaskDao(
      databaseFactory: ffi.databaseFactoryFfi,
      databasePath: ffi.inMemoryDatabasePath,
    );
  });

  tearDown(() async => dao.close());

  test('persists nullable counts, battery items, service mode and audit data', () async {
    final Task task = Task.create().copyWith(
      fields: const TaskFields(
        gate: '568A',
        baggageCount: null,
        staffCount: 2,
        batteryItems: <BatteryItem>[
          BatteryItem(name: '充电宝', quantity: 1),
          BatteryItem(name: '卷发棒', quantity: 1),
        ],
        serviceStaffMode: ServiceStaffMode.include,
      ),
      sentToGroup: true,
      growthLevel: 3,
      manualRecognizedFields: const <String>{'gate', 'flightNo'},
    );
    await dao.upsert(task);
    await dao.insertAuditLogs(<AuditLog>[
      AuditLog(
        id: 0,
        taskId: task.id,
        fieldName: '机位',
        oldValue: '',
        newValue: '568A',
        changedAt: 1000,
      ),
    ]);

    final Task? restored = await dao.getById(task.id);
    expect(restored!.baggageCount, isNull);
    expect(restored.staffCount, 2);
    expect(restored.batteryItems.length, 2);
    expect(restored.serviceStaffMode, ServiceStaffMode.include);
    expect(restored.sentToGroup, isTrue);
    expect(restored.growthLevel, 3);
    expect(restored.manualRecognizedFields, <String>{'gate', 'flightNo'});
    expect((await dao.getAuditLogs(task.id)).single.newValue, '568A');
  });

  test('explicit zero baggage survives database round-trip', () async {
    final Task task = Task(
      id: 'zero-baggage',
      status: '已撤岗',
      notifyTime: DateTime(2026, 12, 15, 16, 26).millisecondsSinceEpoch,
      arriveTime: DateTime(2026, 12, 15, 16, 30).millisecondsSinceEpoch,
      leaveTime: DateTime(2026, 12, 15, 17, 3).millisecondsSinceEpoch,
      fields: const TaskFields(baggageCount: 0),
    );
    await dao.upsert(task);
    final Task? restored = await dao.getById(task.id);
    expect(restored, isNotNull);
    expect(restored!.baggageCount, 0);
    expect(restored.fields.hasNoLuggage, isTrue);
  });

  test('photos preserve kind and order', () async {
    final Task task = Task.create();
    await dao.upsert(task);
    await dao.insertPhoto(
      taskId: task.id,
      path: '/s.jpg',
      kind: PhotoKind.sign,
      createdAt: 1,
    );
    await dao.insertPhoto(
      taskId: task.id,
      path: '/l.jpg',
      kind: PhotoKind.luggage,
      createdAt: 2,
    );
    await dao.insertPhoto(
      taskId: task.id,
      path: '/b.jpg',
      kind: PhotoKind.battery,
      createdAt: 3,
    );

    final List<TaskPhoto> photos = await dao.getPhotosByTaskId(task.id);
    expect(photos.map((TaskPhoto p) => p.kind), <PhotoKind>[
      PhotoKind.sign,
      PhotoKind.luggage,
      PhotoKind.battery,
    ]);
  });

  test('active tasks sort before completed and search is lazy pageable', () async {
    final Task active = Task(
      id: 'active',
      notifyTime: 1000,
      updatedAt: 10,
      fields: const TaskFields(gate: '562', flightNo: 'ZH9521'),
    );
    final Task completed = Task(
      id: 'done',
      notifyTime: 2000,
      leaveTime: 9000,
      checkCompleteTime: 8000,
      updatedAt: 99,
      fields: const TaskFields(gate: '544', flightNo: 'CZ8985'),
    );
    await dao.upsert(completed);
    await dao.upsert(active);

    final List<Task> all = await dao.listTasks();
    expect(all.first.id, 'active');
    expect((await dao.listTasks(query: 'ZH95')).single.id, 'active');
    expect((await dao.listTasks(limit: 1)).length, 1);
  });

  test('search accepts notification date, gate and flight number', () async {
    final Task task = Task(
      id: 'dated',
      notifyTime: DateTime(2026, 12, 19, 12, 13).millisecondsSinceEpoch,
      fields: const TaskFields(gate: '568A', flightNo: 'CZ3561'),
    );
    await dao.upsert(task);

    expect((await dao.listTasks(query: '2026-12-19')).single.id, 'dated');
    expect((await dao.listTasks(query: '568A')).single.id, 'dated');
    expect((await dao.listTasks(query: 'CZ3561')).single.id, 'dated');
  });

  test('delete removes task, photos, audit and diagnostics', () async {
    final Task task = Task.create();
    await dao.upsert(task);
    await dao.insertPhoto(taskId: task.id, path: '/x.jpg');
    await dao.insertAuditLogs(<AuditLog>[
      AuditLog(
        id: 0,
        taskId: task.id,
        fieldName: '件数',
        oldValue: '',
        newValue: '2',
        changedAt: 1,
      ),
    ]);
    await dao.insertDiagnosticLog(
      taskId: task.id,
      category: 'save',
      message: 'test',
    );

    await dao.deleteById(task.id);

    expect(await dao.getById(task.id), isNull);
    expect(await dao.getPhotosByTaskId(task.id), isEmpty);
    expect(await dao.getAuditLogs(task.id), isEmpty);
    expect(
      (await dao.getDiagnosticLogs()).where(
        (DiagnosticLog log) => log.taskId == task.id,
      ),
      isEmpty,
    );
  });

  test('runtime data survives closing and reopening the database', () async {
    final Directory directory = await Directory.systemTemp.createTemp(
      'airport_phase1_db_',
    );
    final String databasePath = p.join(directory.path, 'restart.db');
    final TaskDao first = TaskDao(
      databaseFactory: ffi.databaseFactoryFfi,
      databasePath: databasePath,
    );
    final Task task = Task.create().copyWith(
      notifyTime: 1000,
      fields: const TaskFields(gate: '562', baggageCount: 4),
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

    final Task? restored = await reopened.getById(task.id);
    expect(restored!.gate, '562');
    expect(restored.baggageCount, 4);
  });
}
