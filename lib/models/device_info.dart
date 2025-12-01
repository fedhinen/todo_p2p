class DeviceInfo {
  final String deviceId;
  final String deviceName;
  final String groupId;
  final String publicKey;
  final String host;
  final int port;
  final DateTime lastSeen;
  final bool isAuthenticated;

  DeviceInfo({
    required this.deviceId,
    required this.deviceName,
    required this.groupId,
    required this.publicKey,
    required this.host,
    required this.port,
    required this.lastSeen,
    this.isAuthenticated = false,
  });

  Map<String, dynamic> toJson() {
    return {
      'deviceId': deviceId,
      'deviceName': deviceName,
      'groupId': groupId,
      'publicKey': publicKey,
      'host': host,
      'port': port,
      'lastSeen': lastSeen.toIso8601String(),
      'isAuthenticated': isAuthenticated,
    };
  }

  factory DeviceInfo.fromJson(Map<String, dynamic> json) {
    return DeviceInfo(
      deviceId: json['deviceId'] as String,
      deviceName: json['deviceName'] as String,
      groupId: json['groupId'] as String,
      publicKey: json['publicKey'] as String,
      host: json['host'] as String,
      port: json['port'] as int,
      lastSeen: DateTime.parse(json['lastSeen'] as String),
      isAuthenticated: json['isAuthenticated'] as bool? ?? false,
    );
  }

  DeviceInfo copyWith({
    String? deviceId,
    String? deviceName,
    String? groupId,
    String? publicKey,
    String? host,
    int? port,
    DateTime? lastSeen,
    bool? isAuthenticated,
  }) {
    return DeviceInfo(
      deviceId: deviceId ?? this.deviceId,
      deviceName: deviceName ?? this.deviceName,
      groupId: groupId ?? this.groupId,
      publicKey: publicKey ?? this.publicKey,
      host: host ?? this.host,
      port: port ?? this.port,
      lastSeen: lastSeen ?? this.lastSeen,
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
    );
  }

  @override
  String toString() {
    return 'DeviceInfo(deviceId: $deviceId, deviceName: $deviceName, host: $host:$port, authenticated: $isAuthenticated)';
  }
}
