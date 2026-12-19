import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obravision_mobile/app/repository_providers.dart';
import 'package:obravision_mobile/core/config/app_config.dart';
import 'package:obravision_mobile/core/persistence/json_store.dart';
import 'package:obravision_mobile/data_mock/mock_database.dart';
import 'package:obravision_mobile/data_remote/remote_incident_repository.dart';
import 'package:obravision_mobile/data_remote/remote_inspection_repository.dart';
import 'package:obravision_mobile/data_remote/remote_report_repository.dart';

void main() {
  test(
    'remote mode builds API repositories and keeps the rest local',
    () async {
      final database = await MockDatabase.open(
        MemoryJsonStore(),
        withActivity: false,
      );
      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWithValue(
            const AppConfig(
              dataSource: DataSourceMode.remote,
              apiBaseUrl: 'http://10.0.0.5:8000',
              kitId: 'OV-KIT-009',
            ),
          ),
          mockDatabaseProvider.overrideWithValue(database),
        ],
      );
      addTearDown(container.dispose);

      expect(
        container.read(inspectionRepositoryProvider),
        isA<RemoteInspectionRepository>(),
      );
      expect(
        container.read(incidentRepositoryProvider),
        isA<RemoteIncidentRepository>(),
      );
      expect(
        container.read(reportRepositoryProvider),
        isA<RemoteReportRepository>(),
      );
      expect(
        container.read(apiClientProvider).uri('/health').toString(),
        'http://10.0.0.5:8000/health',
      );
      expect(
        (await container.read(settingsRepositoryProvider).projects()),
        isNotEmpty,
      );
      expect(container.read(demoDataServiceProvider), isNull);
    },
  );
}
