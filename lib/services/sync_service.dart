import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../database/app_database.dart';
import '../database/entities/operation_log.dart';
import '../database/entities/sync_metadata.dart';
import '../database/entities/todo_item.dart';
import '../models/device_info.dart';
import '../utils/preferences.dart';
import 'device_discovery_service.dart';

class SyncService {
  final AppDatabase _database;
  final DeviceDiscoveryService _discoveryService;
  final Preferences _preferences;

  Timer? _syncTimer;
  bool _isSyncing = false;

  Function()? onSyncCompleted;

  SyncService(this._database, this._discoveryService, this._preferences);

  String get _deviceId => _preferences.deviceId ?? 'unknown';

  void startAutoSync({Duration interval = const Duration(minutes: 1)}) {
    stopAutoSync();

    debugPrint(
      '🔄 Sincronización automática iniciada (cada ${interval.inSeconds}s)',
    );

    Future(() async {
      debugPrint('🔍 Iniciando descubrimiento...');
      await _discoveryService.start();

      await Future.delayed(const Duration(seconds: 30));

      await syncWithAllDevices();
    });

    _syncTimer = Timer.periodic(interval, (_) async {
      await syncWithAllDevices();
    });
  }

  void stopAutoSync() {
    _syncTimer?.cancel();
    _syncTimer = null;
    debugPrint('⏸️ Sincronización automática detenida');
  }

  Future<void> syncWithAllDevices() async {
    if (_isSyncing) {
      debugPrint('⚠️ Sincronización ya en progreso, omitiendo...');
      return;
    }

    _isSyncing = true;

    try {
      final devices = _discoveryService.devices;

      if (devices.isEmpty) {
        debugPrint('📭 No hay dispositivos descubiertos para sincronizar');
        return;
      }

      debugPrint(
        '🔄 Iniciando sincronización con ${devices.length} dispositivo(s)',
      );

      for (final device in devices) {
        try {
          if (!device.isAuthenticated) {
            debugPrint(
              '🔐 Autenticando ${device.deviceId} antes de sincronizar...',
            );
            final authenticated = await _discoveryService.authenticateDevice(
              device,
            );

            if (!authenticated) {
              debugPrint(
                '❌ No se pudo autenticar ${device.deviceId}, omitiendo sincronización',
              );
              continue;
            }

            debugPrint('✅ ${device.deviceId} autenticado correctamente');
          }

          await _syncWithDevice(device);
        } catch (e) {
          debugPrint('❌ Error sincronizando con ${device.deviceId}: $e');
        }
      }

      debugPrint('✅ Sincronización completada');

      if (onSyncCompleted != null) {
        onSyncCompleted!();
      }
    } finally {
      _isSyncing = false;
    }
  }

  Future<void> _syncWithDevice(DeviceInfo device) async {
    Socket? socket;

    try {
      debugPrint(
        '📡 Conectando a ${device.deviceId} (${device.host}:${device.port})',
      );

      socket = await Socket.connect(
        device.host,
        device.port,
        timeout: const Duration(seconds: 5),
      );

      debugPrint('✅ Conectado a ${device.deviceId}');

      final syncRequest = {'type': 'sync_request', 'deviceId': _deviceId};

      socket.writeln(jsonEncode(syncRequest));
      await socket.flush();

      final unsyncedOps = await _getUnsyncedOperations(device.deviceId);

      debugPrint(
        '📤 Enviando ${unsyncedOps.length} operación(es) a ${device.deviceId}',
      );

      if (unsyncedOps.isNotEmpty) {
        debugPrint('📋 Operaciones a enviar:');
        for (final op in unsyncedOps) {
          debugPrint(
            '   • ${op.operationType} | ${op.tableName} | ${op.recordId} | timestamp: ${op.timestamp}',
          );
        }
      } else {
        debugPrint('   (ninguna operación pendiente)');
      }

      final opsData = {
        'type': 'sync_operations',
        'deviceId': _deviceId,
        'operations': unsyncedOps.map((op) => op.toJson()).toList(),
      };

      socket.writeln(jsonEncode(opsData));
      await socket.flush();

      debugPrint('⏳ Esperando respuesta del servidor...');

      final buffer = StringBuffer();
      bool receivedResponse = false;
      int completeMessages = 0;

      final receiveTimeout = Duration(seconds: 10);
      final startTime = DateTime.now();

      await for (final data in socket.timeout(receiveTimeout)) {
        final text = utf8.decode(data);
        buffer.write(text);

        final currentText = buffer.toString();
        completeMessages = '\n'.allMatches(currentText).length;

        debugPrint(
          '📨 Datos recibidos (${data.length} bytes, $completeMessages mensajes completos)',
        );

        if (completeMessages >= 1 && currentText.contains('sync_operations')) {
          receivedResponse = true;
          await Future.delayed(const Duration(milliseconds: 300));

          if (DateTime.now().difference(startTime) < receiveTimeout) {
            debugPrint('✓ Respuesta completa recibida');
            break;
          }
        }
      }

      if (!receivedResponse) {
        debugPrint('⚠️ No se recibió respuesta del servidor');
        return;
      }

      final responses = buffer
          .toString()
          .split('\n')
          .where((l) => l.trim().isNotEmpty);

      for (final line in responses) {
        try {
          if (!line.trim().startsWith('{') || !line.trim().endsWith('}')) {
            debugPrint(
              '⚠️ Línea incompleta, omitiendo: ${line.substring(0, line.length > 50 ? 50 : line.length)}...',
            );
            continue;
          }

          final data = jsonDecode(line) as Map<String, dynamic>;

          if (data['type'] == 'sync_operations') {
            final remoteOps = (data['operations'] as List)
                .map((op) => OperationLog.fromJson(op))
                .toList();

            debugPrint(
              '📥 Recibidas ${remoteOps.length} operación(es) de ${device.deviceId}',
            );

            if (remoteOps.isNotEmpty) {
              debugPrint('📋 Operaciones recibidas:');
              for (final op in remoteOps) {
                debugPrint(
                  '   • ${op.operationType} | ${op.tableName} | ${op.recordId} | timestamp: ${op.timestamp}',
                );
              }
            }

            await _applyRemoteOperations(remoteOps, device.deviceId);
          }
        } catch (e) {
          debugPrint('⚠️ Error procesando línea de respuesta: $e');
        }
      }

      await _markOperationsAsSynced(unsyncedOps, device.deviceId);

      debugPrint('✅ Sincronización con ${device.deviceId} completada');
    } catch (e) {
      debugPrint('❌ Error en sincronización con ${device.deviceId}: $e');
    } finally {
      try {
        await socket?.close();
      } catch (_) {}
    }
  }

  Future<List<OperationLog>> _getUnsyncedOperations(
    String targetDeviceId,
  ) async {
    final allOps = await _database.operationLogDao.findRecent(1000);

    debugPrint('🔍 Buscando operaciones no sincronizadas con $targetDeviceId');
    debugPrint('   Total de operaciones en log: ${allOps.length}');

    final unsynced = allOps.where((op) {
      final syncedDevices = jsonDecode(op.syncedDevices) as List;
      final isUnsynced = !syncedDevices.contains(targetDeviceId);

      if (isUnsynced) {
        debugPrint(
          '   ✓ Op ${op.id}: ${op.operationType} ${op.recordId} de ${op.deviceId} (synced: $syncedDevices)',
        );
      }

      return isUnsynced;
    }).toList();

    debugPrint('   Total no sincronizadas: ${unsynced.length}');
    return unsynced;
  }

  Future<void> _applyRemoteOperations(
    List<OperationLog> operations,
    String sourceDeviceId,
  ) async {
    debugPrint('🔧 Aplicando ${operations.length} operaciones remotas');

    for (final op in operations) {
      try {
        debugPrint(
          '   → Operación: ${op.operationType} | Tabla: ${op.tableName} | ID: ${op.recordId}',
        );

        if (op.deviceId == _deviceId) {
          debugPrint('   ⏭️ Es nuestra propia operación, omitiendo');
          continue;
        }

        final existingOps = await _database.operationLogDao.findByDevice(
          op.deviceId,
        );
        final isDuplicate = existingOps.any(
          (existing) =>
              existing.timestamp == op.timestamp &&
              existing.recordId == op.recordId &&
              existing.operationType == op.operationType,
        );

        if (isDuplicate) {
          debugPrint('   ⏭️ Operación ya existe en el log local, omitiendo');
          continue;
        }

        final shouldApply = await _shouldApplyOperation(op);

        if (!shouldApply) {
          debugPrint(
            '   ⏭️ Omitiendo operación ${op.operationType} para ${op.recordId} (vector clock)',
          );
          await _saveRemoteOperationToLog(op);
          continue;
        }

        debugPrint('   ✓ Aplicando operación ${op.operationType}');

        switch (op.operationType) {
          case 'insert':
            await _applyInsert(op);
            debugPrint('   ✅ Insert aplicado correctamente');
            break;
          case 'update':
            await _applyUpdate(op);
            debugPrint('   ✅ Update aplicado correctamente');
            break;
          case 'delete':
            await _applyDelete(op);
            debugPrint('   ✅ Delete aplicado correctamente');
            break;
          default:
            debugPrint('⚠️ Tipo de operación desconocido: ${op.operationType}');
        }

        await _saveRemoteOperationToLog(op);
      } catch (e, stackTrace) {
        debugPrint('❌ Error aplicando operación: $e');
        debugPrint('Stack: $stackTrace');
      }
    }

    debugPrint('✅ Todas las operaciones remotas procesadas');
  }

  Future<void> _saveRemoteOperationToLog(OperationLog op) async {
    try {
      final originalSynced = jsonDecode(op.syncedDevices) as List;
      final syncedSet = originalSynced.cast<String>().toSet();

      syncedSet.add(op.deviceId);

      syncedSet.add(_deviceId);

      final localOp = OperationLog(
        id: null, // Explícitamente null para auto-generar
        operationType: op.operationType,
        tableName: op.tableName,
        recordId: op.recordId,
        oldData: op.oldData,
        newData: op.newData,
        vectorClock: op.vectorClock,
        timestamp: op.timestamp,
        deviceId: op.deviceId,
        syncedDevices: jsonEncode(syncedSet.toList()),
      );

      await _database.operationLogDao.insertLog(localOp);
      debugPrint(
        '   📝 Operación guardada en log local (synced con: ${syncedSet.toList()})',
      );
    } catch (e) {
      debugPrint('   ⚠️ Error guardando operación en log: $e');
    }
  }

  Future<bool> _shouldApplyOperation(OperationLog op) async {
    final metadata = await _database.syncMetadataDao.findByKey(
      op.tableName,
      op.recordId,
    );

    if (metadata == null) {
      debugPrint('   🆕 Registro no existe localmente, aplicar');
      return true;
    }

    final localClock = jsonDecode(metadata.vectorClock) as Map<String, dynamic>;
    final remoteClock = jsonDecode(op.vectorClock) as Map<String, dynamic>;

    debugPrint('   🕐 Vector Clocks:');
    debugPrint(
      '      Local:  $localClock (timestamp: ${metadata.lastModified})',
    );
    debugPrint('      Remote: $remoteClock (timestamp: ${op.timestamp})');

    final comparison = _compareVectorClocks(localClock, remoteClock);

    debugPrint('   📊 Comparación: $comparison');

    if (comparison == VectorClockComparison.happensBefore) {
      debugPrint('   ✓ Cambio remoto es posterior (local < remote), aplicar');
      return true;
    } else if (comparison == VectorClockComparison.happensAfter) {
      debugPrint('   ⏭️ Cambio local es posterior (local > remote), omitir');
      return false;
    } else if (comparison == VectorClockComparison.concurrent) {
      final shouldApply = op.timestamp > metadata.lastModified;
      debugPrint(
        '   ⚔️ Conflicto concurrente, usar timestamp: ${shouldApply ? "aplicar" : "omitir"}',
      );
      return shouldApply;
    }

    debugPrint('   ⏭️ Cambios son iguales, omitir');
    return false;
  }

  VectorClockComparison _compareVectorClocks(
    Map<String, dynamic> clock1,
    Map<String, dynamic> clock2,
  ) {
    bool clock1LessOrEqual = true; // Asume que clock1 ≤ clock2
    bool clock1GreaterOrEqual = true; // Asume que clock1 ≥ clock2

    final allDevices = {...clock1.keys, ...clock2.keys};

    for (final deviceId in allDevices) {
      final v1 = clock1[deviceId] ?? 0;
      final v2 = clock2[deviceId] ?? 0;

      if (v1 > v2) {
        clock1LessOrEqual = false;
      }
      if (v1 < v2) {
        clock1GreaterOrEqual = false;
      }
    }

    if (clock1LessOrEqual && clock1GreaterOrEqual) {
      return VectorClockComparison.equal;
    } else if (clock1LessOrEqual) {
      return VectorClockComparison.happensBefore;
    } else if (clock1GreaterOrEqual) {
      return VectorClockComparison.happensAfter;
    } else {
      return VectorClockComparison.concurrent;
    }
  }

  Future<void> _applyInsert(OperationLog op) async {
    if (op.newData == null) return;

    final data = jsonDecode(op.newData!) as Map<String, dynamic>;

    if (op.tableName == 'todo_items') {
      final todo = TodoItem.fromJson(data);

      final existing = await _database.todoItemDao.findById(todo.id);
      if (existing != null) {
        await _applyUpdate(op);
        return;
      }

      await _database.todoItemDao.insertTodoItem(todo);

      final existingMetadata = await _database.syncMetadataDao.findByKey(
        op.tableName,
        op.recordId,
      );

      if (existingMetadata != null) {
        final localClock =
            jsonDecode(existingMetadata.vectorClock) as Map<String, dynamic>;
        final remoteClock = jsonDecode(op.vectorClock) as Map<String, dynamic>;
        final mergedClock = _mergeVectorClocks(localClock, remoteClock);

        await _database.syncMetadataDao.updateMetadata(
          existingMetadata.copyWith(
            deviceId: op.deviceId,
            version: existingMetadata.version + 1,
            lastModified: op.timestamp,
            vectorClock: jsonEncode(mergedClock),
          ),
        );
      } else {
        final metadata = SyncMetadata(
          tableName: op.tableName,
          recordId: op.recordId,
          deviceId: op.deviceId,
          version: 1,
          lastModified: op.timestamp,
          vectorClock: op.vectorClock,
          isDeleted: false,
        );

        await _database.syncMetadataDao.insertMetadata(metadata);
      }
    }
  }

  Future<void> _applyUpdate(OperationLog op) async {
    if (op.newData == null) return;

    final data = jsonDecode(op.newData!) as Map<String, dynamic>;

    if (op.tableName == 'todo_items') {
      final todo = TodoItem.fromJson(data);

      final existing = await _database.todoItemDao.findById(todo.id);

      if (existing == null) {
        debugPrint('   ℹ️ Registro ${todo.id} no existe, creándolo...');
        await _database.todoItemDao.insertTodoItem(todo);
      } else {
        await _database.todoItemDao.updateTodoItem(todo);
      }

      final metadata = await _database.syncMetadataDao.findByKey(
        op.tableName,
        op.recordId,
      );

      if (metadata != null) {
        final localClock =
            jsonDecode(metadata.vectorClock) as Map<String, dynamic>;
        final remoteClock = jsonDecode(op.vectorClock) as Map<String, dynamic>;
        final mergedClock = _mergeVectorClocks(localClock, remoteClock);

        await _database.syncMetadataDao.updateMetadata(
          metadata.copyWith(
            deviceId: op.deviceId,
            version: metadata.version + 1,
            lastModified: op.timestamp,
            vectorClock: jsonEncode(mergedClock),
          ),
        );
      } else {
        final newMetadata = SyncMetadata(
          tableName: op.tableName,
          recordId: op.recordId,
          deviceId: op.deviceId,
          version: 1,
          lastModified: op.timestamp,
          vectorClock: op.vectorClock,
          isDeleted: false,
        );

        await _database.syncMetadataDao.insertMetadata(newMetadata);
      }
    }
  }

  Future<void> _applyDelete(OperationLog op) async {
    if (op.tableName == 'todo_items') {
      await _database.todoItemDao.deleteById(op.recordId);

      final metadata = await _database.syncMetadataDao.findByKey(
        op.tableName,
        op.recordId,
      );

      if (metadata != null) {
        await _database.syncMetadataDao.updateMetadata(
          metadata.copyWith(
            isDeleted: true,
            lastModified: op.timestamp,
            vectorClock: op.vectorClock,
          ),
        );
      }
    }
  }

  Map<String, dynamic> _mergeVectorClocks(
    Map<String, dynamic> clock1,
    Map<String, dynamic> clock2,
  ) {
    final merged = <String, dynamic>{};
    final allDevices = {...clock1.keys, ...clock2.keys};

    for (final deviceId in allDevices) {
      final v1 = clock1[deviceId] ?? 0;
      final v2 = clock2[deviceId] ?? 0;
      merged[deviceId] = v1 > v2 ? v1 : v2;
    }

    return merged;
  }

  Future<void> _markOperationsAsSynced(
    List<OperationLog> operations,
    String targetDeviceId,
  ) async {
    for (final op in operations) {
      if (op.id == null) continue;

      final syncedDevices = jsonDecode(op.syncedDevices) as List;
      if (!syncedDevices.contains(targetDeviceId)) {
        syncedDevices.add(targetDeviceId);
      }

      final updated = op.copyWith(syncedDevices: jsonEncode(syncedDevices));

      await _database.operationLogDao.updateLog(updated);
    }
  }

  Future<void> handleSyncRequest(
    Socket socket,
    Map<String, dynamic> request,
    String bufferedContent,
  ) async {
    try {
      final remoteDeviceId = request['deviceId'] as String?;
      if (remoteDeviceId == null) return;

      debugPrint('📥 Solicitud de sincronización de $remoteDeviceId');

      final lines = bufferedContent
          .split('\n')
          .where((l) => l.trim().isNotEmpty);

      for (final line in lines) {
        try {
          final trimmedLine = line.trim();
          if (!trimmedLine.startsWith('{') || !trimmedLine.endsWith('}')) {
            debugPrint(
              '⚠️ Línea JSON incompleta, omitiendo: ${trimmedLine.substring(0, trimmedLine.length > 50 ? 50 : trimmedLine.length)}...',
            );
            continue;
          }

          final data = jsonDecode(trimmedLine) as Map<String, dynamic>;

          if (data['type'] == 'sync_operations') {
            final remoteOps = (data['operations'] as List)
                .map((op) => OperationLog.fromJson(op))
                .toList();

            debugPrint(
              '📥 Recibidas ${remoteOps.length} operación(es) de $remoteDeviceId',
            );

            if (remoteOps.isNotEmpty) {
              debugPrint('📋 Operaciones recibidas (servidor):');
              for (final op in remoteOps) {
                debugPrint(
                  '   • ${op.operationType} | ${op.tableName} | ${op.recordId} | timestamp: ${op.timestamp}',
                );
              }
            }

            await _applyRemoteOperations(remoteOps, remoteDeviceId);

            final ourOps = await _getUnsyncedOperations(remoteDeviceId);

            debugPrint(
              '📤 Enviando ${ourOps.length} operación(es) a $remoteDeviceId',
            );

            if (ourOps.isNotEmpty) {
              debugPrint('📋 Operaciones a enviar (servidor):');
              for (final op in ourOps) {
                debugPrint(
                  '   • ${op.operationType} | ${op.tableName} | ${op.recordId} | timestamp: ${op.timestamp}',
                );
              }
            } else {
              debugPrint('   (ninguna operación pendiente para enviar)');
            }

            final response = {
              'type': 'sync_operations',
              'deviceId': _deviceId,
              'operations': ourOps.map((op) => op.toJson()).toList(),
            };

            final jsonString = jsonEncode(response);
            socket.write(jsonString);
            socket.write('\n');
            await socket.flush();

            debugPrint('📤 Respuesta enviada: ${jsonString.length} bytes');

            await _markOperationsAsSynced(ourOps, remoteDeviceId);

            debugPrint(
              '✅ Sincronización con $remoteDeviceId completada (servidor)',
            );
          }
        } catch (e, stackTrace) {
          debugPrint('⚠️ Error procesando operación: $e');
          debugPrint('Stack: $stackTrace');
        }
      }
    } catch (e) {
      debugPrint('❌ Error manejando solicitud de sincronización: $e');
    }
  }
}

enum VectorClockComparison {
  equal, // a == b
  happensBefore, // a < b (a causalmente antes que b)
  happensAfter, // a > b (a causalmente después que b)
  concurrent, // a || b (concurrentes, conflicto)
}
