import 'dart:convert';
import 'package:uuid/uuid.dart';
import '../database/app_database.dart';
import '../database/entities/todo_item.dart';
import '../database/entities/sync_metadata.dart';
import '../database/entities/operation_log.dart';
import '../utils/preferences.dart';

class TodoService {
  final AppDatabase _database;
  final Preferences _preferences;
  final _uuid = const Uuid();

  TodoService(this._database, this._preferences);

  String get _deviceId => _preferences.deviceId ?? 'unknown';

  Stream<List<TodoItem>> watchActiveTodos() {
    return _database.todoItemDao.watchAllActive();
  }

  Stream<List<TodoItem>> watchAllTodos() {
    return _database.todoItemDao.watchAll();
  }

  Future<TodoItem> createTodo({required String title, int? dueDate}) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final todoId = _uuid.v4();

    final todo = TodoItem(
      id: todoId,
      title: title,
      dueDate: dueDate,
      isCompleted: false,
      createdAt: now,
      updatedAt: now,
    );

    await _database.todoItemDao.insertTodoItem(todo);

    final vectorClock = _createVectorClock();
    await _createSyncMetadata(
      tableName: 'todo_items',
      recordId: todoId,
      vectorClock: vectorClock,
    );

    await _logOperation(
      operationType: 'insert',
      tableName: 'todo_items',
      recordId: todoId,
      newData: todo.toJson(),
      vectorClock: vectorClock,
    );

    return todo;
  }

  Future<void> updateTodo(TodoItem todo) async {
    final now = DateTime.now().millisecondsSinceEpoch;

    final oldTodo = await _database.todoItemDao.findById(todo.id);

    final updatedTodo = todo.copyWith(updatedAt: now);
    await _database.todoItemDao.updateTodoItem(updatedTodo);

    final vectorClock = await _incrementVectorClock('todo_items', todo.id);
    await _updateSyncMetadata(
      tableName: 'todo_items',
      recordId: todo.id,
      vectorClock: vectorClock,
    );

    await _logOperation(
      operationType: 'update',
      tableName: 'todo_items',
      recordId: todo.id,
      oldData: oldTodo?.toJson(),
      newData: updatedTodo.toJson(),
      vectorClock: vectorClock,
    );
  }

  Future<void> toggleTodoComplete(String todoId) async {
    final todo = await _database.todoItemDao.findById(todoId);
    if (todo == null) return;

    await updateTodo(todo.copyWith(isCompleted: !todo.isCompleted));
  }

  Future<void> deleteTodo(String todoId) async {
    final todo = await _database.todoItemDao.findById(todoId);
    if (todo == null) return;

    await _database.todoItemDao.deleteById(todoId);

    final vectorClock = await _incrementVectorClock('todo_items', todoId);
    final metadata = await _database.syncMetadataDao.findByKey(
      'todo_items',
      todoId,
    );
    if (metadata != null) {
      await _database.syncMetadataDao.updateMetadata(
        metadata.copyWith(
          isDeleted: true,
          vectorClock: vectorClock,
          lastModified: DateTime.now().millisecondsSinceEpoch,
        ),
      );
    }

    await _logOperation(
      operationType: 'delete',
      tableName: 'todo_items',
      recordId: todoId,
      oldData: todo.toJson(),
      vectorClock: vectorClock,
    );
  }

  String _createVectorClock() {
    return jsonEncode({_deviceId: 1});
  }

  Future<String> _incrementVectorClock(
    String tableName,
    String recordId,
  ) async {
    final metadata = await _database.syncMetadataDao.findByKey(
      tableName,
      recordId,
    );
    if (metadata == null) {
      return _createVectorClock();
    }

    final Map<String, dynamic> clock = jsonDecode(metadata.vectorClock);
    final currentValue = clock[_deviceId] ?? 0;
    clock[_deviceId] = currentValue + 1;

    return jsonEncode(clock);
  }

  Future<void> _createSyncMetadata({
    required String tableName,
    required String recordId,
    required String vectorClock,
  }) async {
    final metadata = SyncMetadata(
      tableName: tableName,
      recordId: recordId,
      deviceId: _deviceId,
      version: 1,
      lastModified: DateTime.now().millisecondsSinceEpoch,
      vectorClock: vectorClock,
      isDeleted: false,
    );

    await _database.syncMetadataDao.insertMetadata(metadata);
  }

  Future<void> _updateSyncMetadata({
    required String tableName,
    required String recordId,
    required String vectorClock,
  }) async {
    final metadata = await _database.syncMetadataDao.findByKey(
      tableName,
      recordId,
    );
    if (metadata == null) {
      await _createSyncMetadata(
        tableName: tableName,
        recordId: recordId,
        vectorClock: vectorClock,
      );
      return;
    }

    final updated = metadata.copyWith(
      deviceId: _deviceId,
      version: metadata.version + 1,
      lastModified: DateTime.now().millisecondsSinceEpoch,
      vectorClock: vectorClock,
    );

    await _database.syncMetadataDao.updateMetadata(updated);
  }

  Future<void> _logOperation({
    required String operationType,
    required String tableName,
    required String recordId,
    Map<String, dynamic>? oldData,
    Map<String, dynamic>? newData,
    required String vectorClock,
  }) async {
    final log = OperationLog(
      operationType: operationType,
      tableName: tableName,
      recordId: recordId,
      oldData: oldData != null ? jsonEncode(oldData) : null,
      newData: newData != null ? jsonEncode(newData) : null,
      vectorClock: vectorClock,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      deviceId: _deviceId,
      syncedDevices: '[]',
    );

    await _database.operationLogDao.insertLog(log);
  }

  Future<void> cleanOldLogs() async {
    final thirtyDaysAgo = DateTime.now()
        .subtract(const Duration(days: 30))
        .millisecondsSinceEpoch;

    await _database.operationLogDao.deleteOlderThan(thirtyDaysAgo);
  }
}
