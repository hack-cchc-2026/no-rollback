import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obravision_mobile/core/config/app_config.dart';
import 'package:obravision_mobile/core/utils/clock.dart';
import 'package:obravision_mobile/data_mock/mock_database.dart';
import 'package:obravision_mobile/data_mock/mock_device_repository.dart';
import 'package:obravision_mobile/data_mock/mock_incident_repository.dart';
import 'package:obravision_mobile/data_mock/mock_inspection_repository.dart';
import 'package:obravision_mobile/data_mock/mock_report_repository.dart';
import 'package:obravision_mobile/data_mock/mock_settings_repository.dart';
import 'package:obravision_mobile/data_mock/mock_simulation.dart';
import 'package:obravision_mobile/data_mock/simulated_assistant_service.dart';
import 'package:obravision_mobile/features/inspection/data/assistant_service.dart';
import 'package:obravision_mobile/features/devices/data/device_repository.dart';
import 'package:obravision_mobile/features/incidents/data/incident_repository.dart';
import 'package:obravision_mobile/features/inspection/data/inspection_repository.dart';
import 'package:obravision_mobile/features/reports/data/report_repository.dart';
import 'package:obravision_mobile/features/settings/data/settings_repository.dart';

/// Overridden in `main()` (and in tests) once the database is open.
final mockDatabaseProvider = Provider<MockDatabase>(
  (ref) => throw StateError('mockDatabaseProvider was not overridden'),
);

final mockSimulationProvider = Provider<MockSimulation>(
  (ref) => MockSimulation(),
);

Never _remoteNotAvailable() => throw UnsupportedError(
  'Remote repositories are not implemented: the backend contract does not '
  'define these endpoints yet.',
);

/// The only place that picks an implementation from [AppConfig.dataSource].
T _select<T>(Ref ref, T Function() mock) {
  return switch (ref.watch(appConfigProvider).dataSource) {
    DataSourceMode.mock => mock(),
    DataSourceMode.remote => _remoteNotAvailable(),
  };
}

final inspectionRepositoryProvider = Provider<InspectionRepository>(
  (ref) => _select(
    ref,
    () => MockInspectionRepository(
      ref.watch(mockDatabaseProvider),
      ref.watch(mockSimulationProvider),
      ref.watch(clockProvider),
    ),
  ),
);

final incidentRepositoryProvider = Provider<IncidentRepository>(
  (ref) => _select(
    ref,
    () => MockIncidentRepository(
      ref.watch(mockDatabaseProvider),
      ref.watch(mockSimulationProvider),
      ref.watch(clockProvider),
    ),
  ),
);

final reportRepositoryProvider = Provider<ReportRepository>(
  (ref) => _select(
    ref,
    () => MockReportRepository(
      ref.watch(mockDatabaseProvider),
      ref.watch(mockSimulationProvider),
      ref.watch(clockProvider),
    ),
  ),
);

final deviceRepositoryProvider = Provider<DeviceRepository>(
  (ref) => _select(
    ref,
    () => MockDeviceRepository(
      ref.watch(mockDatabaseProvider),
      ref.watch(mockSimulationProvider),
      ref.watch(clockProvider),
    ),
  ),
);

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => _select(
    ref,
    () => MockSettingsRepository(
      ref.watch(mockDatabaseProvider),
      ref.watch(mockSimulationProvider),
    ),
  ),
);

/// Null when data comes from the real backend.
final demoDataServiceProvider = Provider<DemoDataService?>(
  (ref) => switch (ref.watch(appConfigProvider).dataSource) {
    DataSourceMode.mock => MockDemoDataService(ref.watch(mockDatabaseProvider)),
    DataSourceMode.remote => null,
  },
);

final assistantServiceProvider = Provider<AssistantService>(
  (ref) => _select(
    ref,
    () => SimulatedAssistantService(ref.watch(mockSimulationProvider)),
  ),
);
