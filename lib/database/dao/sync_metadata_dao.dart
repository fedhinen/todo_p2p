import 'package:floor/floor.dart';
import '../entities/sync_metadata.dart';

@dao
abstract class SyncMetadataDao {
  @Query(
    'SELECT * FROM sync_metadata WHERE table_name = :tableName AND record_id = :recordId',
  )
  Future<SyncMetadata?> findByKey(String tableName, String recordId);

  @Query('SELECT * FROM sync_metadata WHERE table_name = :tableName')
  Future<List<SyncMetadata>> findByTable(String tableName);

  @Query('SELECT * FROM sync_metadata WHERE last_modified > :since')
  Future<List<SyncMetadata>> findModifiedSince(int since);

  @Query('SELECT * FROM sync_metadata WHERE is_deleted = 1')
  Future<List<SyncMetadata>> findDeleted();

  @insert
  Future<void> insertMetadata(SyncMetadata metadata);

  @update
  Future<void> updateMetadata(SyncMetadata metadata);

  @delete
  Future<void> deleteMetadata(SyncMetadata metadata);

  @Query(
    'DELETE FROM sync_metadata WHERE table_name = :tableName AND record_id = :recordId',
  )
  Future<void> deleteByKey(String tableName, String recordId);
}
