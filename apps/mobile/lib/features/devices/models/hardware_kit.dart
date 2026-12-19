import 'package:obravision_mobile/features/devices/models/kit_device.dart';

/// ESP32-CAM plus ESP32-S3 controller paired as one unit.
class HardwareKit {
  const HardwareKit({
    required this.id,
    required this.name,
    required this.devices,
    required this.linkedAt,
  });

  factory HardwareKit.fromJson(Map<String, dynamic> json) => HardwareKit(
    id: json['id'] as String,
    name: json['name'] as String,
    devices: (json['devices'] as List<dynamic>)
        .map((d) => KitDevice.fromJson(d as Map<String, dynamic>))
        .toList(),
    linkedAt: DateTime.parse(json['linkedAt'] as String),
  );

  final String id;
  final String name;
  final List<KitDevice> devices;
  final DateTime linkedAt;

  KitDevice? deviceWithRole(DeviceRole role) {
    for (final device in devices) {
      if (device.role == role) return device;
    }
    return null;
  }

  /// Aggregate state shown on Home: connected only when every device is.
  ConnectionState get state {
    if (devices.isEmpty) return ConnectionState.disconnected;
    if (devices.any((d) => d.state == ConnectionState.error)) {
      return ConnectionState.error;
    }
    if (devices.any((d) => d.state == ConnectionState.connecting)) {
      return ConnectionState.connecting;
    }
    if (devices.every((d) => d.isConnected)) return ConnectionState.connected;
    return ConnectionState.disconnected;
  }

  HardwareKit withDevice(KitDevice updated) => HardwareKit(
    id: id,
    name: name,
    devices: [for (final d in devices) d.id == updated.id ? updated : d],
    linkedAt: linkedAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'devices': devices.map((d) => d.toJson()).toList(),
    'linkedAt': linkedAt.toIso8601String(),
  };
}
