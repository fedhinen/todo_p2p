import 'dart:async';
import 'dart:io' show Platform;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:battery_plus/battery_plus.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import '../database/app_database.dart';
import '../utils/preferences.dart';
import 'device_discovery_service.dart';
import 'sync_service.dart';

@pragma('vm:entry-point')
class BackgroundSyncService {
  static BackgroundSyncService? _instance;
  static BackgroundSyncService get instance {
    _instance ??= BackgroundSyncService._internal();
    return _instance!;
  }

  BackgroundSyncService._internal();

  final FlutterBackgroundService _service = FlutterBackgroundService();

  static bool get isPlatformSupported {
    return Platform.isAndroid || Platform.isIOS;
  }

  static Future<void> initialize() async {
    if (!isPlatformSupported) {
      debugPrint(
        'ℹ️ Sincronización en segundo plano no disponible en ${Platform.operatingSystem}',
      );
      debugPrint(
        'ℹ️ La sincronización se realizará manualmente o al abrir la app',
      );
      return;
    }

    try {
      final service = FlutterBackgroundService();

      await service.configure(
        androidConfiguration: AndroidConfiguration(
          onStart: onStart,
          autoStart: false, // No auto-iniciar, se iniciará manualmente
          isForegroundMode: false, // Ejecutar en segundo plano silenciosamente
          autoStartOnBoot: false,
        ),
        iosConfiguration: IosConfiguration(
          autoStart: false,
          onForeground: onStart,
          onBackground: onIosBackground,
        ),
      );

      debugPrint('✅ Sincronización en segundo plano configurada');
    } catch (e) {
      debugPrint('❌ Error al inicializar sincronización en segundo plano: $e');
      debugPrint(
        'ℹ️ La sincronización se realizará manualmente o al abrir la app',
      );
    }
  }

  Future<void> startService() async {
    if (!isPlatformSupported) return;

    try {
      final isRunning = await _service.isRunning();
      if (!isRunning) {
        await _service.startService();
        debugPrint('🚀 Servicio de sincronización iniciado');
      }
    } catch (e) {
      debugPrint('❌ Error al iniciar servicio: $e');
    }
  }

  Future<void> stopService() async {
    if (!isPlatformSupported) return;

    try {
      _service.invoke("stop");
      debugPrint('🛑 Servicio de sincronización detenido');
    } catch (e) {
      debugPrint('❌ Error al detener servicio: $e');
    }
  }

  @pragma('vm:entry-point')
  static Future<bool> onIosBackground(ServiceInstance service) async {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();

    debugPrint('📱 iOS background fetch ejecutándose');
    await _performSync();

    return true;
  }

  @pragma('vm:entry-point')
  static void onStart(ServiceInstance service) async {
    DartPluginRegistrant.ensureInitialized();

    debugPrint('� Servicio de sincronización iniciado');

    service.on('stop').listen((event) {
      service.stopSelf();
      debugPrint('🛑 Servicio detenido desde la app');
    });

    service.on('sync_now').listen((event) async {
      debugPrint('🔄 Sincronización inmediata solicitada');
      await _performSync();
    });

    Timer.periodic(const Duration(hours: 2), (timer) async {
      debugPrint('⏰ Timer de sincronización activado (cada 2 horas)');
      await _performSync();
    });
  }

  static Future<void> _performSync() async {
    try {
      if (!await _shouldSync()) {
        debugPrint('⚠️ Condiciones no adecuadas para sincronización');
        return;
      }

      debugPrint('🔄 Iniciando sincronización...');

      await Preferences.init();

      final database = await $FloorAppDatabase
          .databaseBuilder('app_database.db')
          .build();

      final preferences = Preferences();
      final discoveryService = DeviceDiscoveryService();
      final syncService = SyncService(database, discoveryService, preferences);

      await discoveryService.initialize();
      await discoveryService.startTemporary(
        duration: const Duration(seconds: 30),
      );

      await Future.delayed(const Duration(seconds: 10));

      await syncService.syncWithAllDevices();

      await discoveryService.stopDiscovery();

      debugPrint('✅ Sincronización completada exitosamente');
    } catch (e) {
      debugPrint('❌ Error en sincronización: $e');
    }
  }

  static Future<bool> _shouldSync() async {
    try {
      final connectivity = await Connectivity().checkConnectivity();
      if (!connectivity.contains(ConnectivityResult.wifi)) {
        debugPrint('⚠️ No hay WiFi, cancelando sincronización');
        return false;
      }

      final battery = Battery();
      final batteryLevel = await battery.batteryLevel;
      if (batteryLevel < 20) {
        debugPrint(
          '⚠️ Batería baja ($batteryLevel%), cancelando sincronización',
        );
        return false;
      }

      return true;
    } catch (e) {
      debugPrint('❌ Error al verificar condiciones: $e');
      return false;
    }
  }

  Future<bool> syncNow() async {
    if (!isPlatformSupported) {
      debugPrint('ℹ️ Ejecutando sincronización directa (plataforma no móvil)');
      await _performSync();
      return true;
    }

    try {
      final isRunning = await _service.isRunning();
      if (!isRunning) {
        await startService();
      }

      _service.invoke('sync_now');
      debugPrint('🔄 Solicitud de sincronización enviada al servicio');
      return true;
    } catch (e) {
      debugPrint('❌ Error al solicitar sincronización: $e');
      await _performSync();
      return true;
    }
  }
}
