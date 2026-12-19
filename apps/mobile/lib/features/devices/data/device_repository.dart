import 'package:obravision_mobile/features/devices/models/hardware_kit.dart';
import 'package:obravision_mobile/features/devices/models/kit_device.dart';

/// Device description read from a pairing QR code.
class KitLinkRequest {
  const KitLinkRequest({
    required this.kitId,
    required this.name,
    required this.devices,
  });

  final String kitId;
  final String name;
  final List<KitDevice> devices;
}

abstract interface class DeviceRepository {
  Future<HardwareKit?> currentKit();

  /// Replaces any previous kit. Devices start disconnected.
  Future<HardwareKit> link(KitLinkRequest request);
  Future<void> unlink();

  /// Moves every device through `connecting` to `connected` or `error`.
  Future<HardwareKit> reconnect();

  /// Refreshes latency, signal and battery readings.
  Future<HardwareKit> testConnection();
  Future<HardwareKit> markDisconnected();
}
