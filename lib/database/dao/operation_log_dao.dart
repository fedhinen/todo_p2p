import 'package:floor/floor.dart';
import '../entities/operation_log.dart';

@dao
abstract class OperationLogDao {
  @Query('SELECT * FROM operation_log ORDER BY timestamp DESC LIMIT :limit')
  Future<List<OperationLog>> findRecent(int limit);

  @Query(
    'SELECT * FROM operation_log WHERE timestamp > :since ORDER BY timestamp ASC',
  )
  Future<List<OperationLog>> findSince(int since);

  @Query(
    'SELECT * FROM operation_log WHERE table_name = :tableName AND record_id = :recordId ORDER BY timestamp DESC',
  )
  Future<List<OperationLog>> findByRecord(String tableName, String recordId);

  @Query(
    'SELECT * FROM operation_log WHERE device_id = :deviceId ORDER BY timestamp DESC',
  )
  Future<List<OperationLog>> findByDevice(String deviceId);

  @insert
  Future<void> insertLog(OperationLog log);

  @update
  Future<void> updateLog(OperationLog log);

  @Query('DELETE FROM operation_log WHERE timestamp < :before')
  Future<void> deleteOlderThan(int before);

  @Query('SELECT COUNT(*) FROM operation_log')
  Future<int?> count();
}
