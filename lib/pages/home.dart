import 'package:flutter/material.dart';
import 'package:todo_p2p/models/device_info.dart';
import 'package:todo_p2p/services/device_discovery_service.dart';
import 'package:todo_p2p/utils/preferences.dart';
import 'package:todo_p2p/utils/secure_storage.dart';
import 'package:todo_p2p/debug_discovery.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  final DeviceDiscoveryService _discoveryService = DeviceDiscoveryService();
  List<DeviceInfo> _devices = [];
  bool _isDiscovering = false;
  String? _myDeviceId;
  String? _myGroupId;
  String _errorMessage = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadDeviceInfo();
    _startDiscovery();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    final isInForeground = state == AppLifecycleState.resumed;
    _discoveryService.setForegroundState(isInForeground);

    if (isInForeground) {
      debugPrint('📱 Vista de dispositivos activa, manteniendo descubrimiento');
      if (!_discoveryService.isRunning) {
        _startDiscovery();
      }
    }
  }

  Future<void> _loadDeviceInfo() async {
    try {
      final prefs = Preferences();
      final storage = SecureStorage();

      _myDeviceId = prefs.deviceId;
      _myGroupId = await storage.getGroupId();

      if (mounted) {
        setState(() {});
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Error al cargar información: $e';
      });
    }
  }

  Future<void> _startDiscovery() async {
    try {
      setState(() {
        _isDiscovering = true;
        _errorMessage = '';
      });

      _discoveryService.setForegroundState(true);

      await _discoveryService.initialize();
      await _discoveryService.start();

      _discoveryService.devicesStream.listen(
        (devices) {
          if (mounted) {
            setState(() {
              _devices = devices;
            });
          }
        },
        onError: (error) {
          if (mounted) {
            setState(() {
              _errorMessage = 'Error en descubrimiento: $error';
            });
          }
        },
      );
    } catch (e) {
      setState(() {
        _isDiscovering = false;
        _errorMessage = 'Error al iniciar descubrimiento: $e';
      });
    }
  }

  Future<void> _stopDiscovery() async {
    try {
      await _discoveryService.stopDiscovery();
      setState(() {
        _isDiscovering = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = 'Error al detener descubrimiento: $e';
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _discoveryService.setForegroundState(false);
    _discoveryService.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dispositivos P2P'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        actions: [
          IconButton(
            icon: const Icon(Icons.bug_report),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const DebugDiscoveryPage(),
                ),
              );
            },
            tooltip: 'Debug',
          ),
          IconButton(
            icon: Icon(_isDiscovering ? Icons.stop : Icons.play_arrow),
            onPressed: _isDiscovering ? _stopDiscovery : _startDiscovery,
            tooltip: _isDiscovering ? 'Detener' : 'Iniciar',
          ),
          IconButton(
            icon: const Icon(Icons.info_outline),
            onPressed: _showDeviceInfo,
            tooltip: 'Info del dispositivo',
          ),
        ],
      ),
      body: Column(
        children: [
          _buildStatusHeader(),

          Expanded(child: _buildDeviceList()),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _isDiscovering ? null : _startDiscovery,
        tooltip: 'Buscar dispositivos',
        child: const Icon(Icons.search),
      ),
    );
  }

  Widget _buildStatusHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      color: _isDiscovering ? Colors.green[50] : Colors.grey[100],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                _isDiscovering ? Icons.wifi_tethering : Icons.wifi_off,
                color: _isDiscovering ? Colors.green : Colors.grey,
              ),
              const SizedBox(width: 8),
              Text(
                _isDiscovering
                    ? 'Buscando dispositivos...'
                    : 'Descubrimiento detenido',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: _isDiscovering ? Colors.green[800] : Colors.grey[800],
                ),
              ),
            ],
          ),
          if (_myDeviceId != null) ...[
            const SizedBox(height: 8),
            Text(
              'Mi dispositivo: ${_myDeviceId!.substring(0, 8)}...',
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
          ],
          if (_myGroupId != null) ...[
            const SizedBox(height: 4),
            Text(
              'Grupo: ${_myGroupId!.substring(0, 12)}...',
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
          ],
          if (_errorMessage.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.red[50],
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: Colors.red[200]!),
              ),
              child: Row(
                children: [
                  Icon(Icons.error_outline, color: Colors.red[700], size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _errorMessage,
                      style: TextStyle(fontSize: 12, color: Colors.red[700]),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDeviceList() {
    if (!_isDiscovering && _devices.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.devices, size: 80, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text(
              'No hay dispositivos',
              style: TextStyle(fontSize: 18, color: Colors.grey[600]),
            ),
            const SizedBox(height: 8),
            Text(
              'Presiona el botón para buscar',
              style: TextStyle(fontSize: 14, color: Colors.grey[500]),
            ),
          ],
        ),
      );
    }

    if (_devices.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(
              'Buscando dispositivos en la red local...',
              style: TextStyle(fontSize: 14, color: Colors.grey[600]),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(8),
      itemCount: _devices.length,
      itemBuilder: (context, index) {
        final device = _devices[index];
        return _buildDeviceCard(device);
      },
    );
  }

  Widget _buildDeviceCard(DeviceInfo device) {
    final isAuthenticated = device.isAuthenticated;
    final timeSinceLastSeen = DateTime.now().difference(device.lastSeen);
    final isRecent = timeSinceLastSeen.inSeconds < 30;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      elevation: isAuthenticated ? 3 : 1,
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: isAuthenticated
              ? Colors.green[100]
              : isRecent
              ? Colors.blue[100]
              : Colors.grey[300],
          child: Icon(
            isAuthenticated
                ? Icons.verified_user
                : isRecent
                ? Icons.devices
                : Icons.device_unknown,
            color: isAuthenticated
                ? Colors.green[700]
                : isRecent
                ? Colors.blue[700]
                : Colors.grey[600],
          ),
        ),
        title: Text(
          device.deviceName,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(
              'ID: ${device.deviceId.substring(0, 8)}...',
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 2),
            Text(
              'Host: ${device.host}:${device.port}',
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 2),
            Text(
              'Última vez: ${_formatTimeSince(timeSinceLastSeen)}',
              style: TextStyle(fontSize: 11, color: Colors.grey[600]),
            ),
          ],
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [_buildStatusChip(isAuthenticated, isRecent)],
        ),
        onTap: () => _showDeviceDetails(device),
      ),
    );
  }

  Widget _buildStatusChip(bool isAuthenticated, bool isRecent) {
    if (isAuthenticated) {
      return Chip(
        label: const Text('Autenticado', style: TextStyle(fontSize: 10)),
        backgroundColor: Colors.green[100],
        padding: EdgeInsets.zero,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      );
    } else if (isRecent) {
      return Chip(
        label: const Text('Descubierto', style: TextStyle(fontSize: 10)),
        backgroundColor: Colors.blue[100],
        padding: EdgeInsets.zero,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      );
    } else {
      return Chip(
        label: const Text('Inactivo', style: TextStyle(fontSize: 10)),
        backgroundColor: Colors.grey[300],
        padding: EdgeInsets.zero,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      );
    }
  }

  String _formatTimeSince(Duration duration) {
    if (duration.inSeconds < 60) {
      return '${duration.inSeconds}s';
    } else if (duration.inMinutes < 60) {
      return '${duration.inMinutes}m';
    } else {
      return '${duration.inHours}h';
    }
  }

  void _showDeviceDetails(DeviceInfo device) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(device.deviceName),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildDetailRow('Device ID', device.deviceId),
              _buildDetailRow('Group ID', device.groupId),
              _buildDetailRow('Host', device.host),
              _buildDetailRow('Puerto', device.port.toString()),
              _buildDetailRow('Llave Pública', device.publicKey, maxLines: 3),
              _buildDetailRow(
                'Estado',
                device.isAuthenticated ? 'Autenticado ✓' : 'Sin autenticar',
              ),
              _buildDetailRow(
                'Última vez visto',
                device.lastSeen.toLocal().toString(),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, {int maxLines = 1}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 12,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(fontSize: 14),
            maxLines: maxLines,
            overflow: TextOverflow.ellipsis,
          ),
          const Divider(),
        ],
      ),
    );
  }

  void _showDeviceInfo() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Información del Dispositivo'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildDetailRow('Mi Device ID', _myDeviceId ?? 'No disponible'),
              _buildDetailRow(
                'Mi Group ID',
                _myGroupId ?? 'No disponible',
                maxLines: 2,
              ),
              const Divider(),
              const SizedBox(height: 8),
              const Text(
                'Estado del Servicio',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              const SizedBox(height: 8),
              Text(
                _isDiscovering
                    ? '✓ Servicio de descubrimiento activo'
                    : '✗ Servicio de descubrimiento detenido',
                style: TextStyle(
                  fontSize: 13,
                  color: _isDiscovering ? Colors.green : Colors.grey,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Dispositivos encontrados: ${_devices.length}',
                style: const TextStyle(fontSize: 13),
              ),
              Text(
                'Autenticados: ${_devices.where((d) => d.isAuthenticated).length}',
                style: const TextStyle(fontSize: 13),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }
}
