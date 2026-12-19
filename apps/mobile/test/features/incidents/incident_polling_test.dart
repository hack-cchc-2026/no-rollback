import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obravision_mobile/app/repository_providers.dart';
import 'package:obravision_mobile/core/config/app_config.dart';
import 'package:obravision_mobile/features/incidents/data/incident_repository.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';
import 'package:obravision_mobile/features/incidents/providers/incident_providers.dart';
import 'package:obravision_mobile/features/inspection/data/inspection_repository.dart';
import 'package:obravision_mobile/features/inspection/models/camera_source.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';

class _Incidents implements IncidentRepository {
  int calls = 0;

  @override
  Future<List<Incident>> list({
    String? inspectionId,
    IncidentSeverity? severity,
    IncidentStatus? status,
  }) async {
    calls++;
    return const [];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Inspections implements InspectionRepository {
  _Inspections(this.active);

  final Inspection? active;

  @override
  Future<Inspection?> findActive() async => active;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _running = Inspection(
  id: 'i1',
  name: 'x',
  projectId: 'p',
  projectName: 'p',
  sector: 's',
  source: CameraSource.helmet,
  status: InspectionStatus.active,
  startedAt: DateTime(2026, 12, 19, 10),
);

Future<int> _callsAfterWaiting({
  required DataSourceMode mode,
  required Inspection? active,
}) async {
  final incidents = _Incidents();
  final container = ProviderContainer(
    overrides: [
      appConfigProvider.overrideWithValue(AppConfig(dataSource: mode)),
      incidentRepositoryProvider.overrideWithValue(incidents),
      inspectionRepositoryProvider.overrideWithValue(_Inspections(active)),
      incidentPollIntervalProvider.overrideWithValue(
        const Duration(milliseconds: 30),
      ),
    ],
  );
  addTearDown(container.dispose);
  container.listen(incidentsProvider, (_, _) {});
  await Future<void>.delayed(const Duration(milliseconds: 200));
  return incidents.calls;
}

void main() {
  test('reloads while an inspection runs against the API', () async {
    final calls = await _callsAfterWaiting(
      mode: DataSourceMode.remote,
      active: _running,
    );
    expect(calls, greaterThan(2));
  });

  test('loads once when nothing is running', () async {
    final calls = await _callsAfterWaiting(
      mode: DataSourceMode.remote,
      active: null,
    );
    expect(calls, 1);
  });

  test('never polls the demo data', () async {
    final calls = await _callsAfterWaiting(
      mode: DataSourceMode.mock,
      active: _running,
    );
    expect(calls, 1);
  });
}
