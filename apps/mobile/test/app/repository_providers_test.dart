import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obravision_mobile/app/repository_providers.dart';
import 'package:obravision_mobile/core/config/app_config.dart';
import 'package:obravision_mobile/core/persistence/json_store.dart';
import 'package:obravision_mobile/data_mock/mock_database.dart';
import 'package:obravision_mobile/data_mock/mock_inspection_repository.dart';
import 'package:obravision_mobile/data_mock/mock_simulation.dart';

void main() {
  test('mock mode wires the mock repositories and demo service', () async {
    final db = await MockDatabase.open(MemoryJsonStore());
    final container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWithValue(const AppConfig()),
        mockDatabaseProvider.overrideWithValue(db),
        mockSimulationProvider.overrideWithValue(MockSimulation.instant()),
      ],
    );
    addTearDown(container.dispose);

    expect(
      container.read(inspectionRepositoryProvider),
      isA<MockInspectionRepository>(),
    );
    expect(container.read(demoDataServiceProvider), isNotNull);
    expect(await container.read(incidentRepositoryProvider).list(), isNotEmpty);
  });

  test('remote mode refuses to invent a backend', () {
    final container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWithValue(
          const AppConfig(dataSource: DataSourceMode.remote),
        ),
      ],
    );
    addTearDown(container.dispose);

    expect(container.read(demoDataServiceProvider), isNull);
    expect(
      () => container.read(inspectionRepositoryProvider),
      throwsA(anything),
    );
  });
}
