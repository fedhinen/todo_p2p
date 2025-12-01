import 'package:flutter/material.dart';
import 'services/device_discovery_service.dart';
import 'utils/preferences.dart';
import 'utils/secure_storage.dart';

class DebugDiscoveryPage extends StatefulWidget {
  const DebugDiscoveryPage({super.key});

  @override
  State<DebugDiscoveryPage> createState() => _DebugDiscoveryPageState();
}

class _DebugDiscoveryPageState extends State<DebugDiscoveryPage> {
  final _service = DeviceDiscoveryService();
  String _status = 'Detenido';
  final List<String> _logs = [];

  @override
  void initState() {
    super.initState();
    _loadInfo();
  }

  Future<void> _loadInfo() async {
    final prefs = Preferences();
    final storage = SecureStorage();

    final deviceId = prefs.deviceId;
    final groupId = await storage.getGroupId();
    final publicKey = await storage.getPublicKey();

    setState(() {
      _logs.add('--- Información del Dispositivo ---');
      _logs.add('Device ID: $deviceId');
      _logs.add('Group ID: $groupId');
      _logs.add('Public Key Length: ${publicKey?.length ?? 0}');
      _logs.add('Public Key: ${publicKey?.substring(0, 50)}...');
      _logs.add('');
      _logs.add('Service Type: _todop2p._tcp');
      _logs.add('Service Port: 8888');
      _logs.add('Service Name: TodoP2P-$deviceId');
      _logs.add('--- Fin Información ---');
      _logs.add('');
    });
  }

  Future<void> _startService() async {
    try {
      setState(() {
        _logs.add('Iniciando servicio...');
        _status = 'Iniciando...';
      });

      await _service.start();

      setState(() {
        _logs.add('✅ Servicio iniciado');
        _status = 'Activo';
      });

      _service.devicesStream.listen((devices) {
        setState(() {
          _logs.add('📱 Dispositivos encontrados: ${devices.length}');
          for (var device in devices) {
            _logs.add('  - ${device.deviceName} (${device.deviceId})');
            _logs.add('    GroupId: ${device.groupId}');
            _logs.add('    Host: ${device.host}:${device.port}');
          }
        });
      });
    } catch (e) {
      setState(() {
        _logs.add('❌ Error: $e');
        _status = 'Error';
      });
    }
  }

  Future<void> _stopService() async {
    try {
      await _service.stop();
      setState(() {
        _logs.add('🛑 Servicio detenido');
        _status = 'Detenido';
      });
    } catch (e) {
      setState(() {
        _logs.add('❌ Error al detener: $e');
      });
    }
  }

  void _clearLogs() {
    setState(() {
      _logs.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Debug Discovery'),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: _clearLogs,
            tooltip: 'Limpiar logs',
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            color: _status == 'Activo'
                ? Colors.green.withAlpha(10)
                : Colors.grey.withAlpha(10),
            child: Row(
              children: [
                Icon(
                  _status == 'Activo' ? Icons.check_circle : Icons.circle,
                  color: _status == 'Activo' ? Colors.green : Colors.grey,
                ),
                const SizedBox(width: 8),
                Text(
                  'Estado: $_status',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _status != 'Activo' ? _startService : null,
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Iniciar'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _status == 'Activo' ? _stopService : null,
                    icon: const Icon(Icons.stop),
                    label: const Text('Detener'),
                  ),
                ),
              ],
            ),
          ),

          const Divider(),

          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _logs.length,
              itemBuilder: (context, index) {
                final log = _logs[index];
                Color? color;
                if (log.contains('❌')) {
                  color = Colors.red;
                } else if (log.contains('✅')) {
                  color = Colors.green;
                } else if (log.contains('⚠️')) {
                  color = Colors.orange;
                }

                return Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    log,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      color: color,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }
}
