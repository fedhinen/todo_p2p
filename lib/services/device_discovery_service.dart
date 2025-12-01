import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:bonsoir/bonsoir.dart';
import 'package:cryptography/cryptography.dart';
import '../models/device_info.dart';
import '../utils/secure_storage.dart';
import '../utils/preferences.dart';

class DeviceDiscoveryService {
  static final DeviceDiscoveryService _instance =
      DeviceDiscoveryService._internal();
  factory DeviceDiscoveryService() => _instance;
  DeviceDiscoveryService._internal();

  static const String _serviceType = '_todop2p._tcp';
  static const int _servicePort = 8888;

  BonsoirBroadcast? _broadcast;
  BonsoirDiscovery? _discovery;
  ServerSocket? _serverSocket;
  RawDatagramSocket? _multicastSocket;
  Timer? _multicastTimer;

  Future<void> Function(Socket, Map<String, dynamic>, String)? onSyncRequest;

  static const String _multicastAddress = '224.0.0.251';
  static const int _multicastPort = 5354;

  final StreamController<List<DeviceInfo>> _devicesController =
      StreamController<List<DeviceInfo>>.broadcast();

  final Map<String, DeviceInfo> _discoveredDevices = {};

  String? _myDeviceId;
  String? _myGroupId;
  String? _myPublicKey;
  String? _myPrivateKey;
  bool _isRunning = false;
  bool _isBroadcasting = false;
  bool _isDiscovering = false;
  bool _isInForeground = false;
  Timer? _autoStopTimer;

  Stream<List<DeviceInfo>> get devicesStream => _devicesController.stream;
  List<DeviceInfo> get devices => _discoveredDevices.values.toList();
  bool get isRunning => _isRunning;
  bool get isBroadcasting => _isBroadcasting;
  bool get isDiscovering => _isDiscovering;

  Future<void> initialize() async {
    final prefs = Preferences();
    final storage = SecureStorage();

    _myDeviceId = prefs.deviceId;
    _myGroupId = await storage.getGroupId();
    _myPublicKey = await storage.getPublicKey();
    _myPrivateKey = await storage.getPrivateKey();

    if (_myDeviceId == null ||
        _myGroupId == null ||
        _myPublicKey == null ||
        _myPrivateKey == null) {
      throw Exception('Dispositivo no configurado correctamente');
    }
  }

  Future<void> startBase() async {
    if (_isRunning) return;

    await initialize();
    _isRunning = true;

    await _startTcpServer();

    await _startMulticast();
    _isBroadcasting = true;

    await _registerService();

    debugPrint('✅ Servicio base iniciado (servidor + anuncio activos)');
  }

  Future<void> startDiscovery() async {
    if (_isDiscovering) {
      debugPrint('ℹ️ Descubrimiento ya activo');
      return;
    }

    if (!_isRunning) {
      await startBase();
    }

    await _startDiscoveryService();
    _isDiscovering = true;
    debugPrint('🔍 Descubrimiento activo iniciado');
  }

  Future<void> stopDiscovery() async {
    if (!_isDiscovering) return;

    await _discovery?.stop();
    _discovery = null;
    _isDiscovering = false;
    debugPrint(
      '⏸️ Descubrimiento detenido (servidor y anuncio siguen activos)',
    );
  }

  Future<void> start() async {
    await startBase();
    await startDiscovery();
  }

  Future<void> stop() async {
    if (!_isRunning) return;

    _isRunning = false;
    _isBroadcasting = false;
    _isDiscovering = false;
    _isInForeground = false;
    _autoStopTimer?.cancel();
    _autoStopTimer = null;
    _multicastTimer?.cancel();
    _multicastTimer = null;
    _multicastSocket?.close();
    _multicastSocket = null;
    await _serverSocket?.close();
    _serverSocket = null;
    await _broadcast?.stop();
    _broadcast = null;
    await _discovery?.stop();
    _discovery = null;
    _discoveredDevices.clear();
    _notifyListeners();
  }

  Future<void> startTemporary({
    Duration duration = const Duration(seconds: 30),
  }) async {
    debugPrint('🔄 Iniciando descubrimiento temporal (${duration.inSeconds}s)');

    if (!_isRunning) {
      await startBase();
    }

    if (!_isDiscovering) {
      await startDiscovery();
    }

    _autoStopTimer?.cancel();

    if (!_isInForeground) {
      _autoStopTimer = Timer(duration, () async {
        if (!_isInForeground) {
          debugPrint(
            '⏱️ Timer de descubrimiento temporal expirado, deteniendo descubrimiento...',
          );
          await stopDiscovery();
        }
      });
    }
  }

  void setForegroundState(bool isInForeground) {
    _isInForeground = isInForeground;

    if (isInForeground) {
      debugPrint(
        '📱 App en primer plano, cancelando auto-stop de descubrimiento',
      );
      _autoStopTimer?.cancel();
      _autoStopTimer = null;
    } else {
      debugPrint('📱 App en segundo plano');
      if (_isDiscovering && _autoStopTimer == null) {
        _autoStopTimer = Timer(const Duration(seconds: 10), () async {
          if (!_isInForeground) {
            debugPrint('⏱️ Auto-deteniendo descubrimiento (app en background)');
            await stopDiscovery();
          }
        });
      }
    }
  }

  Future<void> _startTcpServer() async {
    try {
      _serverSocket = await ServerSocket.bind(
        InternetAddress.anyIPv4,
        _servicePort,
      );

      debugPrint('🌐 Servidor TCP escuchando en puerto $_servicePort');

      _serverSocket!.listen(
        (Socket clientSocket) {
          debugPrint(
            '🔌 Nueva conexión entrante desde ${clientSocket.remoteAddress.address}:${clientSocket.remotePort}',
          );
          _handleIncomingConnection(clientSocket);
        },
        onError: (error) {
          debugPrint('❌ Error en servidor TCP: $error');
        },
      );
    } catch (e, stackTrace) {
      debugPrint('❌ Error al iniciar servidor TCP: $e');
      debugPrint('Stack trace: $stackTrace');
      rethrow;
    }
  }

  Future<void> _startMulticast() async {
    try {
      _multicastSocket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        _multicastPort,
      );

      _multicastSocket!.joinMulticast(InternetAddress(_multicastAddress));

      debugPrint('📻 Multicast iniciado en $_multicastAddress:$_multicastPort');

      _multicastSocket!.listen((RawSocketEvent event) {
        if (event == RawSocketEvent.read) {
          final datagram = _multicastSocket!.receive();
          if (datagram != null) {
            try {
              final message = utf8.decode(datagram.data);
              final data = jsonDecode(message) as Map<String, dynamic>;

              if (data['type'] == 'ip_announcement') {
                _handleIpAnnouncement(data, datagram.address.address);
              }
            } catch (e) {}
          }
        }
      });

      _multicastTimer = Timer.periodic(
        const Duration(seconds: 5),
        (_) => _sendIpAnnouncement(),
      );

      _sendIpAnnouncement();
    } catch (e, stackTrace) {
      debugPrint('❌ Error al iniciar multicast: $e');
      debugPrint('Stack trace: $stackTrace');
    }
  }

  void _sendIpAnnouncement() {
    try {
      final announcement = {
        'type': 'ip_announcement',
        'deviceId': _myDeviceId,
        'groupId': _myGroupId,
        'publicKey': _myPublicKey,
        'deviceName': Platform.isAndroid ? 'android' : Platform.localHostname,
        'port': _servicePort,
      };

      final message = utf8.encode(jsonEncode(announcement));
      _multicastSocket?.send(
        message,
        InternetAddress(_multicastAddress),
        _multicastPort,
      );

      debugPrint('📤 Anuncio IP enviado');
    } catch (e) {
      debugPrint('❌ Error enviando anuncio IP: $e');
    }
  }

  void _handleIpAnnouncement(Map<String, dynamic> data, String senderIp) {
    try {
      final deviceId = data['deviceId'] as String?;
      final groupId = data['groupId'] as String?;
      final publicKey = data['publicKey'] as String?;
      final deviceName = data['deviceName'] as String?;
      final port = data['port'] as int?;

      if (deviceId == null ||
          groupId == null ||
          publicKey == null ||
          port == null) {
        return;
      }

      if (deviceId == _myDeviceId) {
        return;
      }

      if (groupId != _myGroupId) {
        return;
      }

      debugPrint('📻 Anuncio IP recibido de $deviceId');
      debugPrint('   IP: $senderIp:$port');
      debugPrint('   GroupId: $groupId');

      final deviceInfo = DeviceInfo(
        deviceId: deviceId,
        deviceName: deviceName ?? 'Desconocido',
        groupId: groupId,
        publicKey: publicKey,
        host: senderIp,
        port: port,
        lastSeen: DateTime.now(),
      );

      _discoveredDevices[deviceId] = deviceInfo;
      _notifyListeners();

      debugPrint('✅ Dispositivo agregado vía multicast: $deviceInfo');
    } catch (e) {
      debugPrint('❌ Error procesando anuncio IP: $e');
    }
  }

  Future<void> _handleIncomingConnection(Socket socket) async {
    try {
      debugPrint('🔌 Procesando conexión entrante...');

      final buffer = StringBuffer();
      String? firstMessageType;
      Map<String, dynamic>? firstMessage;
      int completeLines = 0;

      await for (final data in socket.cast<List<int>>().timeout(
        const Duration(seconds: 30),
        onTimeout: (sink) {
          debugPrint('⏱️ Timeout leyendo datos del socket');
          sink.close();
        },
      )) {
        final text = utf8.decode(data);
        buffer.write(text);

        completeLines = '\n'.allMatches(buffer.toString()).length;

        debugPrint(
          '📨 Recibidos ${data.length} bytes, $completeLines líneas completas',
        );

        if (completeLines > 0) {
          final content = buffer.toString();
          final lines = content.split('\n');

          for (var i = 0; i < lines.length - 1; i++) {
            final line = lines[i].trim();
            if (line.isEmpty) continue;

            if (!line.startsWith('{') || !line.endsWith('}')) {
              debugPrint('⚠️ Línea incompleta, esperando más datos...');
              continue;
            }

            try {
              final message = jsonDecode(line) as Map<String, dynamic>;

              if (firstMessage == null) {
                firstMessage = message;
                firstMessageType = message['type'] as String?;
                debugPrint('📥 Primer mensaje: $firstMessageType');
              }

              if (firstMessageType == 'challenge') {
                await _respondToChallenge(socket, message);
                await socket.close();
                return;
              }
            } catch (e) {
              debugPrint('❌ Error parseando JSON: $e');
              debugPrint(
                'Línea problemática: ${line.substring(0, line.length > 100 ? 100 : line.length)}...',
              );
            }
          }

          if (firstMessageType == 'sync_request' &&
              content.contains('"type":"sync_operations"') &&
              completeLines >= 2) {
            debugPrint('✓ Datos completos recibidos para sincronización');
            break;
          }
        }
      }

      if (firstMessageType == 'sync_request' && firstMessage != null) {
        if (onSyncRequest != null) {
          final allContent = buffer.toString();
          debugPrint('📦 Enviando ${allContent.length} bytes al sync service');
          await onSyncRequest!(socket, firstMessage, allContent);

          await Future.delayed(const Duration(milliseconds: 500));
          debugPrint('⏳ Esperando antes de cerrar socket...');
        }
        await socket.close();
        return;
      }
    } catch (e) {
      debugPrint('❌ Error manejando conexión entrante: $e');
    } finally {
      try {
        await socket.close();
      } catch (_) {}
    }
  }

  Future<void> _respondToChallenge(
    Socket socket,
    Map<String, dynamic> challenge,
  ) async {
    try {
      final remoteDeviceId = challenge['deviceId'] as String;
      final remoteGroupId = challenge['groupId'] as String;
      final remotePublicKey = challenge['publicKey'] as String;
      final remoteNonce = base64Decode(challenge['nonce'] as String);
      final remoteSignature = base64Decode(challenge['signature'] as String);

      debugPrint('🔐 Procesando desafío de autenticación');
      debugPrint('   DeviceId remoto: $remoteDeviceId');
      debugPrint('   GroupId remoto: $remoteGroupId');

      if (remoteGroupId != _myGroupId) {
        debugPrint('❌ Dispositivo de otro grupo, rechazando');
        socket.writeln(
          jsonEncode({'type': 'error', 'message': 'Different group'}),
        );
        await socket.flush();
        return;
      }

      final isValid = await _verifySignature(
        remoteNonce,
        remoteSignature,
        remotePublicKey,
      );

      if (!isValid) {
        debugPrint('❌ Firma inválida, rechazando');
        socket.writeln(
          jsonEncode({'type': 'error', 'message': 'Invalid signature'}),
        );
        await socket.flush();
        return;
      }

      debugPrint('✅ Firma válida, generando respuesta');

      final myNonce = _generateNonce();
      final mySignature = await _signData(myNonce);

      final response = {
        'type': 'challenge_response',
        'nonce': base64Encode(myNonce),
        'signature': base64Encode(mySignature),
      };

      socket.writeln(jsonEncode(response));
      await socket.flush();

      debugPrint('📤 Respuesta enviada');

      if (_discoveredDevices.containsKey(remoteDeviceId)) {
        _discoveredDevices[remoteDeviceId] = _discoveredDevices[remoteDeviceId]!
            .copyWith(isAuthenticated: true);
        _notifyListeners();
        debugPrint('✅ Dispositivo $remoteDeviceId marcado como autenticado');
      }
    } catch (e) {
      debugPrint('❌ Error respondiendo a desafío: $e');
    }
  }

  Future<void> _registerService() async {
    try {
      final deviceName = await _getDeviceName();

      debugPrint('📢 Registrando servicio con:');
      debugPrint('   DeviceId: $_myDeviceId');
      debugPrint('   GroupId: $_myGroupId');
      debugPrint('   DeviceName: $deviceName');
      debugPrint('   PublicKey: $_myPublicKey');

      final service = BonsoirService(
        name: 'TodoP2P-$_myDeviceId',
        type: _serviceType,
        port: _servicePort,
        attributes: {
          'deviceId': _myDeviceId!,
          'groupId': _myGroupId!,
          'publicKey': _myPublicKey!,
          'deviceName': deviceName,
        },
      );

      _broadcast = BonsoirBroadcast(service: service);

      _broadcast!.eventStream!.listen((event) {
        final eventType = event.runtimeType.toString();
        debugPrint('📢 Evento broadcast: $eventType');

        if (eventType.contains('Started') || eventType.contains('Ready')) {
          debugPrint('✅ Servicio registrado: ${service.name}');
        } else if (eventType.contains('Stopped')) {
          debugPrint('🛑 Servicio detenido');
        }
      });

      debugPrint('🔧 Inicializando broadcast...');
      await _broadcast!.start();
      debugPrint('📢 Broadcast iniciado correctamente');
    } catch (e, stackTrace) {
      debugPrint('❌ Error al registrar servicio: $e');
      debugPrint('Stack trace: $stackTrace');
    }
  }

  Future<void> _startDiscoveryService() async {
    try {
      _discovery = BonsoirDiscovery(type: _serviceType);

      debugPrint('⏳ Inicializando discovery...');
      await _discovery!.initialize();
      debugPrint('✅ Discovery inicializado');

      _discovery!.eventStream?.listen((event) {
        final eventType = event.runtimeType.toString();
        debugPrint('📡 Evento discovery: $eventType');

        if (eventType.contains('DiscoveryStarted')) {
          debugPrint('🔎 Discovery iniciado');
        } else if (eventType.contains('DiscoveryStopped')) {
          debugPrint('🛑 Discovery detenido');
        } else if (eventType.contains('ServiceFound')) {
          final foundEvent = event as dynamic;
          final service = foundEvent.service as BonsoirService?;
          debugPrint('🔍 Servicio encontrado: ${service?.name}');
          debugPrint('   Type: ${service?.type}');
          debugPrint('   🔍 DEBUG: Intentando acceder a IP desde service...');
          debugPrint('   DEBUG host: ${service?.host}');
          debugPrint('   DEBUG port: ${service?.port}');
          debugPrint('   DEBUG toJson: ${service?.toJson()}');
          if (service != null) {
            _onServiceDiscovered(service);
          }
        } else if (eventType.contains('ServiceUpdated')) {
          final updatedEvent = event as dynamic;
          final service = updatedEvent.service as BonsoirService?;
          debugPrint('🔄 Servicio actualizado: ${service?.name}');
          debugPrint('   🔍 DEBUG: Service completo después de update...');
          debugPrint('   DEBUG host: ${service?.host}');
          debugPrint('   DEBUG port: ${service?.port}');
          debugPrint('   DEBUG toJson: ${service?.toJson()}');
          if (service != null) {
            _onServiceDiscovered(service);
          }
        } else if (eventType.contains('ServiceResolved')) {
          final resolvedEvent = event as dynamic;
          final service = resolvedEvent.service as BonsoirService?;
          debugPrint('✅ Servicio resuelto: ${service?.name}');
          if (service != null) {
            _onServiceDiscovered(service);
          }
        } else if (eventType.contains('ServiceLost')) {
          final lostEvent = event as dynamic;
          final service = lostEvent.service as BonsoirService?;
          debugPrint('❌ Servicio perdido: ${service?.name}');
          if (service != null) {
            _onServiceLost(service);
          }
        } else {
          debugPrint('ℹ️ Otro evento: $eventType');
        }
      });

      await _discovery!.start();
      debugPrint('🔎 Búsqueda de dispositivos iniciada correctamente');
    } catch (e, stackTrace) {
      debugPrint('❌ Error en descubrimiento: $e');
      debugPrint('Stack trace: $stackTrace');
      rethrow;
    }
  }

  void _onServiceDiscovered(BonsoirService service) async {
    try {
      debugPrint('🔍 Procesando servicio descubierto: ${service.name}');
      debugPrint('   Atributos: ${service.attributes}');
      debugPrint('   Host: ${service.host}');
      debugPrint('   Port: ${service.port}');

      final attributes = service.attributes;
      final deviceId = attributes['deviceId'];
      final groupId = attributes['groupId'];
      final publicKey = attributes['publicKey'];
      final deviceName = attributes['deviceName'] ?? 'Desconocido';

      debugPrint('   DeviceId: $deviceId');
      debugPrint('   GroupId: $groupId');
      debugPrint('   Mi GroupId: $_myGroupId');

      if (deviceId == null || groupId == null || publicKey == null) {
        debugPrint('⚠️ Servicio sin datos completos: ${service.name}');
        debugPrint('   Falta deviceId: ${deviceId == null}');
        debugPrint('   Falta groupId: ${groupId == null}');
        debugPrint('   Falta publicKey: ${publicKey == null}');
        debugPrint('   ⏳ Esperando actualización de atributos...');
        return;
      }

      if (deviceId == _myDeviceId) {
        debugPrint('⚠️ Ignorando mi propio dispositivo');
        return;
      }

      if (groupId != _myGroupId) {
        debugPrint('⚠️ Dispositivo de otro grupo:');
        debugPrint('   Su groupId: $groupId');
        debugPrint('   Mi groupId: $_myGroupId');
        return;
      }

      final host = service.host ?? '';
      final port = service.port;

      if (host.isEmpty) {
        debugPrint('⚠️ Host vacío, esperando resolución completa...');
        return;
      }

      if (port == 0) {
        debugPrint('⚠️ Puerto inválido (0), esperando resolución completa...');
        return;
      }

      final deviceInfo = DeviceInfo(
        deviceId: deviceId,
        deviceName: deviceName,
        groupId: groupId,
        publicKey: publicKey,
        host: host,
        port: port,
        lastSeen: DateTime.now(),
      );

      _discoveredDevices[deviceId] = deviceInfo;
      _notifyListeners();

      debugPrint('✅ Dispositivo descubierto: $deviceInfo');
    } catch (e) {
      debugPrint('❌ Error al procesar servicio: $e');
    }
  }

  void _onServiceLost(BonsoirService service) {
    final deviceId = service.attributes['deviceId'];
    if (deviceId != null) {
      _discoveredDevices.remove(deviceId);
      _notifyListeners();
      debugPrint('📤 Dispositivo perdido: $deviceId');
    }
  }

  Future<bool> authenticateDevice(DeviceInfo device) async {
    try {
      debugPrint('🔐 Iniciando autenticación con ${device.deviceId}');
      debugPrint('   Conectando a ${device.host}:${device.port}');

      final socket = await Socket.connect(
        device.host,
        device.port,
        timeout: const Duration(seconds: 5),
      );

      debugPrint('✅ Conectado a ${device.deviceId}');

      final nonce = _generateNonce();

      final signature = await _signData(nonce);

      final challenge = {
        'type': 'challenge',
        'deviceId': _myDeviceId,
        'groupId': _myGroupId,
        'publicKey': _myPublicKey,
        'nonce': base64Encode(nonce),
        'signature': base64Encode(signature),
      };

      socket.writeln(jsonEncode(challenge));
      await socket.flush();
      debugPrint('📤 Desafío enviado');

      final buffer = StringBuffer();
      Map<String, dynamic>? responseData;

      await for (final data in socket.cast<List<int>>()) {
        buffer.write(utf8.decode(data));

        final content = buffer.toString();
        if (content.contains('\n')) {
          final lines = content.split('\n');
          final line = lines[0].trim();

          if (line.isNotEmpty) {
            try {
              responseData = jsonDecode(line) as Map<String, dynamic>;
              debugPrint('📥 Respuesta recibida: ${responseData['type']}');
              break;
            } catch (e) {
              debugPrint('❌ Error parseando respuesta: $e');
              await socket.close();
              return false;
            }
          }
        }
      }

      if (responseData == null) {
        debugPrint('❌ No se recibió respuesta válida');
        await socket.close();
        return false;
      }

      if (responseData['type'] == 'challenge_response') {
        final responseNonce = base64Decode(responseData['nonce'] as String);
        final responseSignature = base64Decode(
          responseData['signature'] as String,
        );

        final isValid = await _verifySignature(
          responseNonce,
          responseSignature,
          device.publicKey,
        );

        if (isValid) {
          debugPrint('✅ Firma válida');

          socket.writeln(jsonEncode({'type': 'authenticated'}));
          await socket.flush();

          _discoveredDevices[device.deviceId] = device.copyWith(
            isAuthenticated: true,
          );
          _notifyListeners();

          debugPrint('✅ Dispositivo autenticado: ${device.deviceId}');
          return true;
        } else {
          debugPrint('❌ Firma inválida del dispositivo: ${device.deviceId}');
          return false;
        }
      } else if (responseData['type'] == 'error') {
        debugPrint('❌ Error del servidor: ${responseData['message']}');
        return false;
      }

      await socket.close();
      return false;
    } catch (e) {
      debugPrint('❌ Error al autenticar dispositivo ${device.deviceId}: $e');
      return false;
    }
  }

  List<int> _generateNonce() {
    final random = Random.secure();
    return List<int>.generate(32, (_) => random.nextInt(256));
  }

  Future<List<int>> _signData(List<int> data) async {
    final algorithm = Ed25519();
    final privateKeyBytes = _hexToBytes(_myPrivateKey!);

    final keyPair = await algorithm.newKeyPairFromSeed(privateKeyBytes);
    final signature = await algorithm.sign(data, keyPair: keyPair);

    return signature.bytes;
  }

  Future<bool> _verifySignature(
    List<int> data,
    List<int> signature,
    String publicKeyHex,
  ) async {
    try {
      final algorithm = Ed25519();
      final publicKeyBytes = _hexToBytes(publicKeyHex);
      final publicKey = SimplePublicKey(
        publicKeyBytes,
        type: KeyPairType.ed25519,
      );

      return await algorithm.verify(
        data,
        signature: Signature(signature, publicKey: publicKey),
      );
    } catch (e) {
      debugPrint('❌ Error al verificar firma: $e');
      return false;
    }
  }

  List<int> _hexToBytes(String hex) {
    final result = <int>[];
    for (int i = 0; i < hex.length; i += 2) {
      result.add(int.parse(hex.substring(i, i + 2), radix: 16));
    }
    return result;
  }

  Future<String> _getDeviceName() async {
    try {
      if (Platform.isAndroid || Platform.isIOS) {
        return Platform.operatingSystem;
      }
      return Platform.localHostname;
    } catch (e) {
      return 'Dispositivo Desconocido';
    }
  }

  void _notifyListeners() {
    if (!_devicesController.isClosed) {
      _devicesController.add(devices);
    }
  }

  void dispose() {
    stop();
    _devicesController.close();
  }
}
