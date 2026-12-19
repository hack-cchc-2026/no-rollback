import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/core/utils/clock.dart';
import 'package:obravision_mobile/data_mock/mock_database.dart';
import 'package:obravision_mobile/data_mock/mock_simulation.dart';
import 'package:obravision_mobile/features/devices/data/device_repository.dart';
import 'package:obravision_mobile/features/devices/models/hardware_kit.dart';
import 'package:obravision_mobile/features/devices/models/kit_device.dart';

/// Simulated hardware: there is no real ESP32 status channel yet.
class MockDeviceRepository implements DeviceRepository {
  MockDeviceRepository(
    this._db,
    this._simulation,
    this._now, {
    this.connectTime = const Duration(milliseconds: 900),
  });

  final MockDatabase _db;
  final MockSimulation _simulation;
  final Clock _now;
  final Duration connectTime;

  HardwareKit _requireKit() =>
      _db.data.kit ?? (throw const AppFailure('No hay un kit vinculado'));

  Future<HardwareKit> _setKit(HardwareKit kit) async {
    await _db.mutate((data) => data.kit = kit);
    return kit;
  }

  HardwareKit _mapDevices(
    HardwareKit kit,
    KitDevice Function(KitDevice device) change,
  ) => HardwareKit(
    id: kit.id,
    name: kit.name,
    linkedAt: kit.linkedAt,
    devices: kit.devices.map(change).toList(),
  );

  @override
  Future<HardwareKit?> currentKit() async {
    await _simulation.gate();
    return _db.data.kit;
  }

  @override
  Future<HardwareKit> link(KitLinkRequest request) async {
    await _simulation.gate();
    if (request.devices.isEmpty) {
      throw const AppFailure('El kit no contiene dispositivos');
    }
    return _setKit(
      HardwareKit(
        id: request.kitId,
        name: request.name,
        linkedAt: _now(),
        devices: [
          for (final d in request.devices)
            d.copyWith(
              state: ConnectionState.disconnected,
              clearTelemetry: true,
            ),
        ],
      ),
    );
  }

  @override
  Future<void> unlink() async {
    await _simulation.gate();
    await _db.mutate((data) => data.kit = null);
  }

  @override
  Future<HardwareKit> reconnect() async {
    final kit = _requireKit();
    await _setKit(
      _mapDevices(kit, (d) => d.copyWith(state: ConnectionState.connecting)),
    );
    try {
      await _simulation.gate();
      if (connectTime > Duration.zero) {
        await Future<void>.delayed(connectTime);
      }
    } on AppFailure {
      await _setKit(
        _mapDevices(kit, (d) => d.copyWith(state: ConnectionState.error)),
      );
      rethrow;
    }
    return _setKit(
      _mapDevices(
        kit,
        (d) => d.copyWith(
          state: ConnectionState.connected,
          batteryPercent:
              d.batteryPercent ?? (d.role == DeviceRole.camera ? 84 : null),
          wifiDbm: d.wifiDbm ?? -55,
          latencyMs: d.latencyMs ?? 45,
          lastSeenAt: _now(),
        ),
      ),
    );
  }

  @override
  Future<HardwareKit> testConnection() async {
    await _simulation.gate();
    final kit = _requireKit();
    if (kit.state != ConnectionState.connected) {
      throw const AppFailure('El kit no está conectado');
    }
    return _setKit(_mapDevices(kit, (d) => d.copyWith(lastSeenAt: _now())));
  }

  @override
  Future<HardwareKit> markDisconnected() async {
    await _simulation.gate();
    return _setKit(
      _mapDevices(
        _requireKit(),
        (d) => d.copyWith(
          state: ConnectionState.disconnected,
          clearTelemetry: true,
        ),
      ),
    );
  }
}
