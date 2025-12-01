import 'package:floor/floor.dart';

@Entity(tableName: 'sync_metadata', primaryKeys: ['table_name', 'record_id'])
class SyncMetadata {
  @ColumnInfo(name: 'table_name')
  final String tableName;

  @ColumnInfo(name: 'record_id')
  final String recordId;

  @ColumnInfo(name: 'device_id')
  final String deviceId; // ID del dispositivo que hizo el último cambio

  final int version; // Contador de versión local

  @ColumnInfo(name: 'last_modified')
  final int lastModified; // Unix timestamp en milisegundos

  @ColumnInfo(name: 'vector_clock')
  final String vectorClock; // JSON: {"device1": 5, "device2": 3}

  @ColumnInfo(name: 'is_deleted')
  final bool isDeleted;

  SyncMetadata({
    required this.tableName,
    required this.recordId,
    required this.deviceId,
    required this.version,
    required this.lastModified,
    required this.vectorClock,
    required this.isDeleted,
  });

  SyncMetadata copyWith({
    String? tableName,
    String? recordId,
    String? deviceId,
    int? version,
    int? lastModified,
    String? vectorClock,
    bool? isDeleted,
  }) {
    return SyncMetadata(
      tableName: tableName ?? this.tableName,
      recordId: recordId ?? this.recordId,
      deviceId: deviceId ?? this.deviceId,
      version: version ?? this.version,
      lastModified: lastModified ?? this.lastModified,
      vectorClock: vectorClock ?? this.vectorClock,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'table_name': tableName,
      'record_id': recordId,
      'device_id': deviceId,
      'version': version,
      'last_modified': lastModified,
      'vector_clock': vectorClock,
      'is_deleted': isDeleted,
    };
  }

  factory SyncMetadata.fromJson(Map<String, dynamic> json) {
    return SyncMetadata(
      tableName: json['table_name'] as String,
      recordId: json['record_id'] as String,
      deviceId: json['device_id'] as String,
      version: json['version'] as int,
      lastModified: json['last_modified'] as int,
      vectorClock: json['vector_clock'] as String,
      isDeleted: json['is_deleted'] == 1 || json['is_deleted'] == true,
    );
  }
}
