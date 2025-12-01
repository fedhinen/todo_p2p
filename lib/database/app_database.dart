import 'dart:async';
import 'package:floor/floor.dart';
import 'package:sqflite/sqflite.dart' as sqflite;

import 'dao/todo_item_dao.dart';
import 'dao/sync_metadata_dao.dart';
import 'dao/operation_log_dao.dart';
import 'entities/todo_item.dart';
import 'entities/sync_metadata.dart';
import 'entities/operation_log.dart';

part 'app_database.g.dart';

@Database(version: 1, entities: [TodoItem, SyncMetadata, OperationLog])
abstract class AppDatabase extends FloorDatabase {
  TodoItemDao get todoItemDao;
  SyncMetadataDao get syncMetadataDao;
  OperationLogDao get operationLogDao;
}
