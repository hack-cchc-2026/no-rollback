import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obravision_mobile/core/config/app_config.dart';
import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/core/network/api_client.dart';
import 'package:obravision_mobile/data_mock/mock_analytics_data.dart';
import 'package:obravision_mobile/data_mock/mock_analytics_repository.dart';
import 'package:obravision_mobile/data_remote/no_assistant_service.dart';
import 'package:obravision_mobile/data_remote/no_recommendation_repository.dart';
import 'package:obravision_mobile/data_remote/remote_analytics_repository.dart';
import 'package:obravision_mobile/data_remote/remote_incident_repository.dart';
import 'package:obravision_mobile/data_remote/remote_inspection_repository.dart';
import 'package:obravision_mobile/data_remote/remote_report_repository.dart';
import 'package:obravision_mobile/core/utils/clock.dart';
import 'package:obravision_mobile/data_mock/mock_database.dart';
import 'package:obravision_mobile/data_mock/mock_device_repository.dart';
import 'package:obravision_mobile/data_mock/mock_incident_repository.dart';
import 'package:obravision_mobile/data_mock/mock_inspection_repository.dart';
import 'package:obravision_mobile/data_mock/mock_report_repository.dart';
import 'package:obravision_mobile/data_mock/mock_settings_repository.dart';
import 'package:obravision_mobile/data_mock/mock_recommendation_repository.dart';
import 'package:obravision_mobile/data_mock/mock_simulation.dart';
import 'package:obravision_mobile/features/recommendations/data/recommendation_repository.dart';
import 'package:obravision_mobile/data_mock/simulated_assistant_service.dart';
import 'package:obravision_mobile/features/analytics/data/analytics_repository.dart';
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

/// Artificial latency only makes sense for the demo data.
final mockSimulationProvider = Provider<MockSimulation>(
  (ref) => ref.watch(appConfigProvider).isMock
      ? MockSimulation()
      : MockSimulation.instant(),
);

/// Kit, profile and assistant have no endpoint: they stay local in both modes.
T _localOnly<T>(T Function() make) => make();

/// Recommendations have no endpoint yet (D-037): simulated in memory in mock
/// mode and empty with the real backend.
final recommendationRepositoryProvider = Provider<RecommendationRepository>(
  (ref) => switch (ref.watch(appConfigProvider).dataSource) {
    DataSourceMode.mock => MockRecommendationRepository(
      ref.watch(mockSimulationProvider),
      ref.watch(clockProvider)(),
    ),
    DataSourceMode.remote => const NoRecommendationRepository(),
  },
);

/// Server address saved in Settings, read in `main()` before the first
/// request so the app never starts on an old address.
final savedServerUrlProvider = Provider<String?>((ref) => null);

/// The address chosen in Settings, or null to use `API_BASE_URL`.
class ServerUrlNotifier extends Notifier<String?> {
  @override
  String? build() => ref.watch(savedServerUrlProvider);

  // A setter cannot take the place of this call.
  // ignore: use_setters_to_change_properties
  void change(String? url) => state = url;
}

final serverUrlProvider = NotifierProvider<ServerUrlNotifier, String?>(
  ServerUrlNotifier.new,
);

/// Where the API is. Changing it rebuilds the client and every repository.
final apiBaseUrlProvider = Provider<String>(
  (ref) =>
      ref.watch(serverUrlProvider) ?? ref.watch(appConfigProvider).apiBaseUrl,
);

/// Asks a server whether it answers, so Settings can warn before saving an
/// address that does not. Replaced in tests.
final serverProbeProvider = Provider<Future<bool> Function(String url)>(
  (ref) => (url) async {
    final client = ApiClient(baseUrl: url, timeout: const Duration(seconds: 6));
    try {
      await client.get('/api/inspections', query: {'limit': '1'});
      return true;
    } on AppFailure {
      return false;
    } finally {
      client.close();
    }
  },
);

final apiClientProvider = Provider<ApiClient>((ref) {
  final client = ApiClient(baseUrl: ref.watch(apiBaseUrlProvider));
  ref.onDispose(client.close);
  return client;
});

final inspectionRepositoryProvider = Provider<InspectionRepository>((ref) {
  MockInspectionRepository local() => MockInspectionRepository(
    ref.watch(mockDatabaseProvider),
    ref.watch(mockSimulationProvider),
    ref.watch(clockProvider),
  );
  return switch (ref.watch(appConfigProvider).dataSource) {
    DataSourceMode.mock => local(),
    DataSourceMode.remote => RemoteInspectionRepository(
      ref.watch(apiClientProvider),
      ref.watch(mockDatabaseProvider),
      local(),
      (projectId) async {
        final settings = ref.read(settingsRepositoryProvider);
        final projects = await settings.projects();
        final project = projects.where((p) => p.id == projectId);
        if (project.isEmpty) throw const AppFailure('Proyecto no encontrado');
        return (
          kitId: ref.read(appConfigProvider).kitId,
          supervisor: (await settings.supervisor()).name,
          projectName: project.first.name,
        );
      },
    ),
  };
});

final incidentRepositoryProvider = Provider<IncidentRepository>((ref) {
  final local = MockIncidentRepository(
    ref.watch(mockDatabaseProvider),
    ref.watch(mockSimulationProvider),
    ref.watch(clockProvider),
  );
  return switch (ref.watch(appConfigProvider).dataSource) {
    DataSourceMode.mock => local,
    DataSourceMode.remote => RemoteIncidentRepository(
      ref.watch(apiClientProvider),
      ref.watch(mockDatabaseProvider),
      local,
      ref.watch(inspectionRepositoryProvider),
    ),
  };
});

final reportRepositoryProvider = Provider<ReportRepository>((ref) {
  final local = MockReportRepository(
    ref.watch(mockDatabaseProvider),
    ref.watch(mockSimulationProvider),
    ref.watch(clockProvider),
  );
  return switch (ref.watch(appConfigProvider).dataSource) {
    DataSourceMode.mock => local,
    DataSourceMode.remote => RemoteReportRepository(
      ref.watch(apiClientProvider),
      ref.watch(mockDatabaseProvider),
      local,
      ref.watch(incidentRepositoryProvider),
      ref.watch(inspectionRepositoryProvider),
      ref.watch(clockProvider),
    ),
  };
});

final deviceRepositoryProvider = Provider<DeviceRepository>(
  (ref) => _localOnly(
    () => MockDeviceRepository(
      ref.watch(mockDatabaseProvider),
      ref.watch(mockSimulationProvider),
      ref.watch(clockProvider),
    ),
  ),
);

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => _localOnly(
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
  (ref) => switch (ref.watch(appConfigProvider).dataSource) {
    DataSourceMode.mock => SimulatedAssistantService(
      ref.watch(mockSimulationProvider),
    ),
    DataSourceMode.remote => const NoAssistantService(),
  },
);

/// Reports by period and patterns. The simulated ones are computed with the
/// server's rules over a fixed set of cases (D-036, D-038).
final analyticsRepositoryProvider = Provider<AnalyticsRepository>(
  (ref) => switch (ref.watch(appConfigProvider).dataSource) {
    DataSourceMode.mock => MockAnalyticsRepository(
      MockAnalyticsData.build(ref.watch(clockProvider)()),
      ref.watch(mockSimulationProvider),
    ),
    DataSourceMode.remote => RemoteAnalyticsRepository(
      ref.watch(apiClientProvider),
    ),
  },
);
