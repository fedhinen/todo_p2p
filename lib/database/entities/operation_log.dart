import 'package:floor/floor.dart';

@Entity(tableName: 'operation_log')
class OperationLog {
  @PrimaryKey(autoGenerate: true)
  final int? id;

  @ColumnInfo(name: 'operation_type')
  final String operationType; // 'insert', 'update', 'delete'

  @ColumnInfo(name: 'table_name')
  final String tableName;

  @ColumnInfo(name: 'record_id')
  final String recordId;

  @ColumnInfo(name: 'old_data')
  final String? oldData; // JSON del estado anterior (null para insert)

  @ColumnInfo(name: 'new_data')
  final String? newData; // JSON del estado nuevo (null para delete)

  @ColumnInfo(name: 'vector_clock')
  final String vectorClock; // JSON: {"device1": 5, "device2": 3}

  final int timestamp; // Unix timestamp en milisegundos

  @ColumnInfo(name: 'device_id')
  final String deviceId;

  @ColumnInfo(name: 'synced_devices')
  final String syncedDevices; // JSON array de device_ids

  OperationLog({
    this.id,
    required this.operationType,
    required this.tableName,
    required this.recordId,
    this.oldData,
    this.newData,
    required this.vectorClock,
    required this.timestamp,
    required this.deviceId,
    required this.syncedDevices,
  });

  OperationLog copyWith({
    int? id,
    String? operationType,
    String? tableName,
    String? recordId,
    String? oldData,
    String? newData,
    String? vectorClock,
    int? timestamp,
    String? deviceId,
    String? syncedDevices,
  }) {
    return OperationLog(
      id: id ?? this.id,
      operationType: operationType ?? this.operationType,
      tableName: tableName ?? this.tableName,
      recordId: recordId ?? this.recordId,
      oldData: oldData ?? this.oldData,
      newData: newData ?? this.newData,
      vectorClock: vectorClock ?? this.vectorClock,
      timestamp: timestamp ?? this.timestamp,
      deviceId: deviceId ?? this.deviceId,
      syncedDevices: syncedDevices ?? this.syncedDevices,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'operation_type': operationType,
      'table_name': tableName,
      'record_id': recordId,
      'old_data': oldData,
      'new_data': newData,
      'vector_clock': vectorClock,
      'timestamp': timestamp,
      'device_id': deviceId,
      'synced_devices': syncedDevices,
    };
  }

  factory OperationLog.fromJson(Map<String, dynamic> json) {
    return OperationLog(
      id: json['id'] as int?,
      operationType: json['operation_type'] as String,
      tableName: json['table_name'] as String,
      recordId: json['record_id'] as String,
      oldData: json['old_data'] as String?,
      newData: json['new_data'] as String?,
      vectorClock: json['vector_clock'] as String,
      timestamp: json['timestamp'] as int,
      deviceId: json['device_id'] as String,
      syncedDevices: json['synced_devices'] as String,
    );
  }
}
