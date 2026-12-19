enum DeviceRole { camera, sensors }

enum ConnectionState { disconnected, connecting, connected, error }

class KitDevice {
  const KitDevice({
    required this.id,
    required this.role,
    required this.name,
    required this.model,
    this.address,
    this.state = ConnectionState.disconnected,
    this.batteryPercent,
    this.wifiDbm,
    this.latencyMs,
    this.sensors = const [],
    this.lastSeenAt,
  });

  factory KitDevice.fromJson(Map<String, dynamic> json) => KitDevice(
    id: json['id'] as String,
    role: DeviceRole.values.byName(json['role'] as String),
    name: json['name'] as String,
    model: json['model'] as String,
    address: json['address'] as String?,
    state: ConnectionState.values.byName(json['state'] as String),
    batteryPercent: json['batteryPercent'] as int?,
    wifiDbm: json['wifiDbm'] as int?,
    latencyMs: json['latencyMs'] as int?,
    sensors: (json['sensors'] as List<dynamic>? ?? const []).cast<String>(),
    lastSeenAt: json['lastSeenAt'] == null
        ? null
        : DateTime.parse(json['lastSeenAt'] as String),
  );

  final String id;
  final DeviceRole role;
  final String name;
  final String model;
  final String? address;
  final ConnectionState state;
  final int? batteryPercent;
  final int? wifiDbm;
  final int? latencyMs;
  final List<String> sensors;
  final DateTime? lastSeenAt;

  bool get isConnected => state == ConnectionState.connected;

  KitDevice copyWith({
    ConnectionState? state,
    int? batteryPercent,
    int? wifiDbm,
    int? latencyMs,
    DateTime? lastSeenAt,
    bool clearTelemetry = false,
  }) {
    return KitDevice(
      id: id,
      role: role,
      name: name,
      model: model,
      address: address,
      state: state ?? this.state,
      batteryPercent: clearTelemetry
          ? null
          : (batteryPercent ?? this.batteryPercent),
      wifiDbm: clearTelemetry ? null : (wifiDbm ?? this.wifiDbm),
      latencyMs: clearTelemetry ? null : (latencyMs ?? this.latencyMs),
      sensors: sensors,
      lastSeenAt: lastSeenAt ?? this.lastSeenAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'role': role.name,
    'name': name,
    'model': model,
    'address': address,
    'state': state.name,
    'batteryPercent': batteryPercent,
    'wifiDbm': wifiDbm,
    'latencyMs': latencyMs,
    'sensors': sensors,
    'lastSeenAt': lastSeenAt?.toIso8601String(),
  };
}
