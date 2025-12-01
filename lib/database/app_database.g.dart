// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// **************************************************************************
// FloorGenerator
// **************************************************************************

abstract class $AppDatabaseBuilderContract {
  /// Adds migrations to the builder.
  $AppDatabaseBuilderContract addMigrations(List<Migration> migrations);

  /// Adds a database [Callback] to the builder.
  $AppDatabaseBuilderContract addCallback(Callback callback);

  /// Creates the database and initializes it.
  Future<AppDatabase> build();
}

// ignore: avoid_classes_with_only_static_members
class $FloorAppDatabase {
  /// Creates a database builder for a persistent database.
  /// Once a database is built, you should keep a reference to it and re-use it.
  static $AppDatabaseBuilderContract databaseBuilder(String name) =>
      _$AppDatabaseBuilder(name);

  /// Creates a database builder for an in memory database.
  /// Information stored in an in memory database disappears when the process is killed.
  /// Once a database is built, you should keep a reference to it and re-use it.
  static $AppDatabaseBuilderContract inMemoryDatabaseBuilder() =>
      _$AppDatabaseBuilder(null);
}

class _$AppDatabaseBuilder implements $AppDatabaseBuilderContract {
  _$AppDatabaseBuilder(this.name);

  final String? name;

  final List<Migration> _migrations = [];

  Callback? _callback;

  @override
  $AppDatabaseBuilderContract addMigrations(List<Migration> migrations) {
    _migrations.addAll(migrations);
    return this;
  }

  @override
  $AppDatabaseBuilderContract addCallback(Callback callback) {
    _callback = callback;
    return this;
  }

  @override
  Future<AppDatabase> build() async {
    final path = name != null
        ? await sqfliteDatabaseFactory.getDatabasePath(name!)
        : ':memory:';
    final database = _$AppDatabase();
    database.database = await database.open(path, _migrations, _callback);
    return database;
  }
}

class _$AppDatabase extends AppDatabase {
  _$AppDatabase([StreamController<String>? listener]) {
    changeListener = listener ?? StreamController<String>.broadcast();
  }

  TodoItemDao? _todoItemDaoInstance;

  SyncMetadataDao? _syncMetadataDaoInstance;

  OperationLogDao? _operationLogDaoInstance;

  Future<sqflite.Database> open(
    String path,
    List<Migration> migrations, [
    Callback? callback,
  ]) async {
    final databaseOptions = sqflite.OpenDatabaseOptions(
      version: 1,
      onConfigure: (database) async {
        await database.execute('PRAGMA foreign_keys = ON');
        await callback?.onConfigure?.call(database);
      },
      onOpen: (database) async {
        await callback?.onOpen?.call(database);
      },
      onUpgrade: (database, startVersion, endVersion) async {
        await MigrationAdapter.runMigrations(
          database,
          startVersion,
          endVersion,
          migrations,
        );

        await callback?.onUpgrade?.call(database, startVersion, endVersion);
      },
      onCreate: (database, version) async {
        await database.execute(
          'CREATE TABLE IF NOT EXISTS `todo_items` (`id` TEXT NOT NULL, `title` TEXT NOT NULL, `due_date` INTEGER, `is_completed` INTEGER NOT NULL, `created_at` INTEGER NOT NULL, `updated_at` INTEGER NOT NULL, PRIMARY KEY (`id`))',
        );
        await database.execute(
          'CREATE TABLE IF NOT EXISTS `sync_metadata` (`table_name` TEXT NOT NULL, `record_id` TEXT NOT NULL, `device_id` TEXT NOT NULL, `version` INTEGER NOT NULL, `last_modified` INTEGER NOT NULL, `vector_clock` TEXT NOT NULL, `is_deleted` INTEGER NOT NULL, PRIMARY KEY (`table_name`, `record_id`))',
        );
        await database.execute(
          'CREATE TABLE IF NOT EXISTS `operation_log` (`id` INTEGER PRIMARY KEY AUTOINCREMENT, `operation_type` TEXT NOT NULL, `table_name` TEXT NOT NULL, `record_id` TEXT NOT NULL, `old_data` TEXT, `new_data` TEXT, `vector_clock` TEXT NOT NULL, `timestamp` INTEGER NOT NULL, `device_id` TEXT NOT NULL, `synced_devices` TEXT NOT NULL)',
        );

        await callback?.onCreate?.call(database, version);
      },
    );
    return sqfliteDatabaseFactory.openDatabase(path, options: databaseOptions);
  }

  @override
  TodoItemDao get todoItemDao {
    return _todoItemDaoInstance ??= _$TodoItemDao(database, changeListener);
  }

  @override
  SyncMetadataDao get syncMetadataDao {
    return _syncMetadataDaoInstance ??= _$SyncMetadataDao(
      database,
      changeListener,
    );
  }

  @override
  OperationLogDao get operationLogDao {
    return _operationLogDaoInstance ??= _$OperationLogDao(
      database,
      changeListener,
    );
  }
}

class _$TodoItemDao extends TodoItemDao {
  _$TodoItemDao(this.database, this.changeListener)
    : _queryAdapter = QueryAdapter(database, changeListener),
      _todoItemInsertionAdapter = InsertionAdapter(
        database,
        'todo_items',
        (TodoItem item) => <String, Object?>{
          'id': item.id,
          'title': item.title,
          'due_date': item.dueDate,
          'is_completed': item.isCompleted ? 1 : 0,
          'created_at': item.createdAt,
          'updated_at': item.updatedAt,
        },
        changeListener,
      ),
      _todoItemUpdateAdapter = UpdateAdapter(
        database,
        'todo_items',
        ['id'],
        (TodoItem item) => <String, Object?>{
          'id': item.id,
          'title': item.title,
          'due_date': item.dueDate,
          'is_completed': item.isCompleted ? 1 : 0,
          'created_at': item.createdAt,
          'updated_at': item.updatedAt,
        },
        changeListener,
      ),
      _todoItemDeletionAdapter = DeletionAdapter(
        database,
        'todo_items',
        ['id'],
        (TodoItem item) => <String, Object?>{
          'id': item.id,
          'title': item.title,
          'due_date': item.dueDate,
          'is_completed': item.isCompleted ? 1 : 0,
          'created_at': item.createdAt,
          'updated_at': item.updatedAt,
        },
        changeListener,
      );

  final sqflite.DatabaseExecutor database;

  final StreamController<String> changeListener;

  final QueryAdapter _queryAdapter;

  final InsertionAdapter<TodoItem> _todoItemInsertionAdapter;

  final UpdateAdapter<TodoItem> _todoItemUpdateAdapter;

  final DeletionAdapter<TodoItem> _todoItemDeletionAdapter;

  @override
  Future<List<TodoItem>> findAllActive() async {
    return _queryAdapter.queryList(
      'SELECT * FROM todo_items WHERE is_completed = 0 ORDER BY due_date ASC',
      mapper: (Map<String, Object?> row) => TodoItem(
        id: row['id'] as String,
        title: row['title'] as String,
        dueDate: row['due_date'] as int?,
        isCompleted: (row['is_completed'] as int) != 0,
        createdAt: row['created_at'] as int,
        updatedAt: row['updated_at'] as int,
      ),
    );
  }

  @override
  Future<List<TodoItem>> findAllCompleted() async {
    return _queryAdapter.queryList(
      'SELECT * FROM todo_items WHERE is_completed = 1 ORDER BY updated_at DESC',
      mapper: (Map<String, Object?> row) => TodoItem(
        id: row['id'] as String,
        title: row['title'] as String,
        dueDate: row['due_date'] as int?,
        isCompleted: (row['is_completed'] as int) != 0,
        createdAt: row['created_at'] as int,
        updatedAt: row['updated_at'] as int,
      ),
    );
  }

  @override
  Future<List<TodoItem>> findAll() async {
    return _queryAdapter.queryList(
      'SELECT * FROM todo_items ORDER BY created_at DESC',
      mapper: (Map<String, Object?> row) => TodoItem(
        id: row['id'] as String,
        title: row['title'] as String,
        dueDate: row['due_date'] as int?,
        isCompleted: (row['is_completed'] as int) != 0,
        createdAt: row['created_at'] as int,
        updatedAt: row['updated_at'] as int,
      ),
    );
  }

  @override
  Future<TodoItem?> findById(String id) async {
    return _queryAdapter.query(
      'SELECT * FROM todo_items WHERE id = ?1',
      mapper: (Map<String, Object?> row) => TodoItem(
        id: row['id'] as String,
        title: row['title'] as String,
        dueDate: row['due_date'] as int?,
        isCompleted: (row['is_completed'] as int) != 0,
        createdAt: row['created_at'] as int,
        updatedAt: row['updated_at'] as int,
      ),
      arguments: [id],
    );
  }

  @override
  Stream<List<TodoItem>> watchAllActive() {
    return _queryAdapter.queryListStream(
      'SELECT * FROM todo_items WHERE is_completed = 0 ORDER BY due_date ASC',
      mapper: (Map<String, Object?> row) => TodoItem(
        id: row['id'] as String,
        title: row['title'] as String,
        dueDate: row['due_date'] as int?,
        isCompleted: (row['is_completed'] as int) != 0,
        createdAt: row['created_at'] as int,
        updatedAt: row['updated_at'] as int,
      ),
      queryableName: 'todo_items',
      isView: false,
    );
  }

  @override
  Stream<List<TodoItem>> watchAll() {
    return _queryAdapter.queryListStream(
      'SELECT * FROM todo_items ORDER BY created_at DESC',
      mapper: (Map<String, Object?> row) => TodoItem(
        id: row['id'] as String,
        title: row['title'] as String,
        dueDate: row['due_date'] as int?,
        isCompleted: (row['is_completed'] as int) != 0,
        createdAt: row['created_at'] as int,
        updatedAt: row['updated_at'] as int,
      ),
      queryableName: 'todo_items',
      isView: false,
    );
  }

  @override
  Future<void> deleteById(String id) async {
    await _queryAdapter.queryNoReturn(
      'DELETE FROM todo_items WHERE id = ?1',
      arguments: [id],
    );
  }

  @override
  Future<void> insertTodoItem(TodoItem todoItem) async {
    await _todoItemInsertionAdapter.insert(todoItem, OnConflictStrategy.abort);
  }

  @override
  Future<void> updateTodoItem(TodoItem todoItem) async {
    await _todoItemUpdateAdapter.update(todoItem, OnConflictStrategy.abort);
  }

  @override
  Future<void> deleteTodoItem(TodoItem todoItem) async {
    await _todoItemDeletionAdapter.delete(todoItem);
  }
}

class _$SyncMetadataDao extends SyncMetadataDao {
  _$SyncMetadataDao(this.database, this.changeListener)
    : _queryAdapter = QueryAdapter(database),
      _syncMetadataInsertionAdapter = InsertionAdapter(
        database,
        'sync_metadata',
        (SyncMetadata item) => <String, Object?>{
          'table_name': item.tableName,
          'record_id': item.recordId,
          'device_id': item.deviceId,
          'version': item.version,
          'last_modified': item.lastModified,
          'vector_clock': item.vectorClock,
          'is_deleted': item.isDeleted ? 1 : 0,
        },
      ),
      _syncMetadataUpdateAdapter = UpdateAdapter(
        database,
        'sync_metadata',
        ['table_name', 'record_id'],
        (SyncMetadata item) => <String, Object?>{
          'table_name': item.tableName,
          'record_id': item.recordId,
          'device_id': item.deviceId,
          'version': item.version,
          'last_modified': item.lastModified,
          'vector_clock': item.vectorClock,
          'is_deleted': item.isDeleted ? 1 : 0,
        },
      ),
      _syncMetadataDeletionAdapter = DeletionAdapter(
        database,
        'sync_metadata',
        ['table_name', 'record_id'],
        (SyncMetadata item) => <String, Object?>{
          'table_name': item.tableName,
          'record_id': item.recordId,
          'device_id': item.deviceId,
          'version': item.version,
          'last_modified': item.lastModified,
          'vector_clock': item.vectorClock,
          'is_deleted': item.isDeleted ? 1 : 0,
        },
      );

  final sqflite.DatabaseExecutor database;

  final StreamController<String> changeListener;

  final QueryAdapter _queryAdapter;

  final InsertionAdapter<SyncMetadata> _syncMetadataInsertionAdapter;

  final UpdateAdapter<SyncMetadata> _syncMetadataUpdateAdapter;

  final DeletionAdapter<SyncMetadata> _syncMetadataDeletionAdapter;

  @override
  Future<SyncMetadata?> findByKey(String tableName, String recordId) async {
    return _queryAdapter.query(
      'SELECT * FROM sync_metadata WHERE table_name = ?1 AND record_id = ?2',
      mapper: (Map<String, Object?> row) => SyncMetadata(
        tableName: row['table_name'] as String,
        recordId: row['record_id'] as String,
        deviceId: row['device_id'] as String,
        version: row['version'] as int,
        lastModified: row['last_modified'] as int,
        vectorClock: row['vector_clock'] as String,
        isDeleted: (row['is_deleted'] as int) != 0,
      ),
      arguments: [tableName, recordId],
    );
  }

  @override
  Future<List<SyncMetadata>> findByTable(String tableName) async {
    return _queryAdapter.queryList(
      'SELECT * FROM sync_metadata WHERE table_name = ?1',
      mapper: (Map<String, Object?> row) => SyncMetadata(
        tableName: row['table_name'] as String,
        recordId: row['record_id'] as String,
        deviceId: row['device_id'] as String,
        version: row['version'] as int,
        lastModified: row['last_modified'] as int,
        vectorClock: row['vector_clock'] as String,
        isDeleted: (row['is_deleted'] as int) != 0,
      ),
      arguments: [tableName],
    );
  }

  @override
  Future<List<SyncMetadata>> findModifiedSince(int since) async {
    return _queryAdapter.queryList(
      'SELECT * FROM sync_metadata WHERE last_modified > ?1',
      mapper: (Map<String, Object?> row) => SyncMetadata(
        tableName: row['table_name'] as String,
        recordId: row['record_id'] as String,
        deviceId: row['device_id'] as String,
        version: row['version'] as int,
        lastModified: row['last_modified'] as int,
        vectorClock: row['vector_clock'] as String,
        isDeleted: (row['is_deleted'] as int) != 0,
      ),
      arguments: [since],
    );
  }

  @override
  Future<List<SyncMetadata>> findDeleted() async {
    return _queryAdapter.queryList(
      'SELECT * FROM sync_metadata WHERE is_deleted = 1',
      mapper: (Map<String, Object?> row) => SyncMetadata(
        tableName: row['table_name'] as String,
        recordId: row['record_id'] as String,
        deviceId: row['device_id'] as String,
        version: row['version'] as int,
        lastModified: row['last_modified'] as int,
        vectorClock: row['vector_clock'] as String,
        isDeleted: (row['is_deleted'] as int) != 0,
      ),
    );
  }

  @override
  Future<void> deleteByKey(String tableName, String recordId) async {
    await _queryAdapter.queryNoReturn(
      'DELETE FROM sync_metadata WHERE table_name = ?1 AND record_id = ?2',
      arguments: [tableName, recordId],
    );
  }

  @override
  Future<void> insertMetadata(SyncMetadata metadata) async {
    await _syncMetadataInsertionAdapter.insert(
      metadata,
      OnConflictStrategy.abort,
    );
  }

  @override
  Future<void> updateMetadata(SyncMetadata metadata) async {
    await _syncMetadataUpdateAdapter.update(metadata, OnConflictStrategy.abort);
  }

  @override
  Future<void> deleteMetadata(SyncMetadata metadata) async {
    await _syncMetadataDeletionAdapter.delete(metadata);
  }
}

class _$OperationLogDao extends OperationLogDao {
  _$OperationLogDao(this.database, this.changeListener)
    : _queryAdapter = QueryAdapter(database),
      _operationLogInsertionAdapter = InsertionAdapter(
        database,
        'operation_log',
        (OperationLog item) => <String, Object?>{
          'id': item.id,
          'operation_type': item.operationType,
          'table_name': item.tableName,
          'record_id': item.recordId,
          'old_data': item.oldData,
          'new_data': item.newData,
          'vector_clock': item.vectorClock,
          'timestamp': item.timestamp,
          'device_id': item.deviceId,
          'synced_devices': item.syncedDevices,
        },
      ),
      _operationLogUpdateAdapter = UpdateAdapter(
        database,
        'operation_log',
        ['id'],
        (OperationLog item) => <String, Object?>{
          'id': item.id,
          'operation_type': item.operationType,
          'table_name': item.tableName,
          'record_id': item.recordId,
          'old_data': item.oldData,
          'new_data': item.newData,
          'vector_clock': item.vectorClock,
          'timestamp': item.timestamp,
          'device_id': item.deviceId,
          'synced_devices': item.syncedDevices,
        },
      );

  final sqflite.DatabaseExecutor database;

  final StreamController<String> changeListener;

  final QueryAdapter _queryAdapter;

  final InsertionAdapter<OperationLog> _operationLogInsertionAdapter;

  final UpdateAdapter<OperationLog> _operationLogUpdateAdapter;

  @override
  Future<List<OperationLog>> findRecent(int limit) async {
    return _queryAdapter.queryList(
      'SELECT * FROM operation_log ORDER BY timestamp DESC LIMIT ?1',
      mapper: (Map<String, Object?> row) => OperationLog(
        id: row['id'] as int?,
        operationType: row['operation_type'] as String,
        tableName: row['table_name'] as String,
        recordId: row['record_id'] as String,
        oldData: row['old_data'] as String?,
        newData: row['new_data'] as String?,
        vectorClock: row['vector_clock'] as String,
        timestamp: row['timestamp'] as int,
        deviceId: row['device_id'] as String,
        syncedDevices: row['synced_devices'] as String,
      ),
      arguments: [limit],
    );
  }

  @override
  Future<List<OperationLog>> findSince(int since) async {
    return _queryAdapter.queryList(
      'SELECT * FROM operation_log WHERE timestamp > ?1 ORDER BY timestamp ASC',
      mapper: (Map<String, Object?> row) => OperationLog(
        id: row['id'] as int?,
        operationType: row['operation_type'] as String,
        tableName: row['table_name'] as String,
        recordId: row['record_id'] as String,
        oldData: row['old_data'] as String?,
        newData: row['new_data'] as String?,
        vectorClock: row['vector_clock'] as String,
        timestamp: row['timestamp'] as int,
        deviceId: row['device_id'] as String,
        syncedDevices: row['synced_devices'] as String,
      ),
      arguments: [since],
    );
  }

  @override
  Future<List<OperationLog>> findByRecord(
    String tableName,
    String recordId,
  ) async {
    return _queryAdapter.queryList(
      'SELECT * FROM operation_log WHERE table_name = ?1 AND record_id = ?2 ORDER BY timestamp DESC',
      mapper: (Map<String, Object?> row) => OperationLog(
        id: row['id'] as int?,
        operationType: row['operation_type'] as String,
        tableName: row['table_name'] as String,
        recordId: row['record_id'] as String,
        oldData: row['old_data'] as String?,
        newData: row['new_data'] as String?,
        vectorClock: row['vector_clock'] as String,
        timestamp: row['timestamp'] as int,
        deviceId: row['device_id'] as String,
        syncedDevices: row['synced_devices'] as String,
      ),
      arguments: [tableName, recordId],
    );
  }

  @override
  Future<List<OperationLog>> findByDevice(String deviceId) async {
    return _queryAdapter.queryList(
      'SELECT * FROM operation_log WHERE device_id = ?1 ORDER BY timestamp DESC',
      mapper: (Map<String, Object?> row) => OperationLog(
        id: row['id'] as int?,
        operationType: row['operation_type'] as String,
        tableName: row['table_name'] as String,
        recordId: row['record_id'] as String,
        oldData: row['old_data'] as String?,
        newData: row['new_data'] as String?,
        vectorClock: row['vector_clock'] as String,
        timestamp: row['timestamp'] as int,
        deviceId: row['device_id'] as String,
        syncedDevices: row['synced_devices'] as String,
      ),
      arguments: [deviceId],
    );
  }

  @override
  Future<void> deleteOlderThan(int before) async {
    await _queryAdapter.queryNoReturn(
      'DELETE FROM operation_log WHERE timestamp < ?1',
      arguments: [before],
    );
  }

  @override
  Future<int?> count() async {
    return _queryAdapter.query(
      'SELECT COUNT(*) FROM operation_log',
      mapper: (Map<String, Object?> row) => row.values.first as int,
    );
  }

  @override
  Future<void> insertLog(OperationLog log) async {
    await _operationLogInsertionAdapter.insert(log, OnConflictStrategy.abort);
  }

  @override
  Future<void> updateLog(OperationLog log) async {
    await _operationLogUpdateAdapter.update(log, OnConflictStrategy.abort);
  }
}
