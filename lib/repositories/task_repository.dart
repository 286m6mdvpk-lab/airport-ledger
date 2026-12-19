import '../db/task_dao.dart';
import '../models/task.dart';

/// Single local source of truth for task, photo, audit and diagnostic data.
class TaskRepository {
  const TaskRepository(this.dao);

  final TaskDao dao;

  Future<List<Task>> loadTasks({
    String? query,
    String? status,
    int? limit,
    int? offset,
  }) {
    return dao.listTasks(
      query: query,
      status: status,
      limit: limit,
      offset: offset,
    );
  }

  Future<Task?> getTask(String id) => dao.getById(id);

  Future<void> saveTask(Task task) => dao.upsert(task);

  Future<Task> createTask() => dao.createDefaultTask();

  Future<void> addAuditLogs(List<AuditLog> logs) => dao.insertAuditLogs(logs);

  Future<List<AuditLog>> loadAuditLogs(String taskId) {
    return dao.getAuditLogs(taskId);
  }

  Future<TaskPhoto> addPhoto({
    required String taskId,
    required String path,
    required PhotoKind kind,
  }) async {
    final int now = DateTime.now().millisecondsSinceEpoch;
    final int id = await dao.insertPhoto(
      taskId: taskId,
      path: path,
      kind: kind,
      createdAt: now,
    );
    return TaskPhoto(
      id: id,
      taskId: taskId,
      path: path,
      kind: kind,
      createdAt: now,
    );
  }

  Future<List<TaskPhoto>> loadPhotos(String taskId) {
    return dao.getPhotosByTaskId(taskId);
  }

  Future<List<TaskPhoto>> loadPhotosForTasks(List<String> taskIds) {
    return dao.getPhotosForTaskIds(taskIds);
  }

  Future<void> removePhoto(int id) => dao.deletePhoto(id);

  Future<void> clearPhotoRows(String taskId) => dao.clearPhotosForTask(taskId);

  Future<void> addDiagnosticLog({
    String? taskId,
    required String category,
    required String message,
  }) {
    return dao.insertDiagnosticLog(
      taskId: taskId,
      category: category,
      message: message,
    );
  }

  Future<List<DiagnosticLog>> loadDiagnosticLogs() {
    return dao.getDiagnosticLogs();
  }

  Future<String?> loadSetting(String key) => dao.getSetting(key);

  Future<void> saveSetting(String key, String value) {
    return dao.setSetting(key, value);
  }

  Future<void> deleteTask(String id) => dao.deleteById(id);
}
