import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obravision_mobile/app/repository_providers.dart';
import 'package:obravision_mobile/core/config/app_config.dart';
import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/data_remote/remote_inspection_repository.dart';
import 'package:obravision_mobile/features/inspection/models/camera_source.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';
import 'package:obravision_mobile/features/recommendations/models/recommendation.dart';

void main() {
  ProviderContainer remote() {
    final container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWithValue(
          const AppConfig(dataSource: DataSourceMode.remote),
        ),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('with the real backend there are no example recommendations', () async {
    final repo = remote().read(recommendationRepositoryProvider);
    expect(await repo.list(), isEmpty);
    expect(await repo.get('REC-0004'), isNull);
    await expectLater(
      repo.update('REC-0004', status: RecommendationStatus.validated),
      throwsA(isA<AppFailure>()),
    );
  });

  test('with the real backend the assistant invents no suggestions', () async {
    final reply = await remote()
        .read(assistantServiceProvider)
        .analyze(
          text: 'Falta baranda y un operario sin chaleco',
          inspection: Inspection(
            id: 'x',
            name: 'x',
            projectId: 'p',
            projectName: 'p',
            sector: 's',
            source: CameraSource.helmet,
            status: InspectionStatus.active,
            startedAt: DateTime(2026),
          ),
        );
    expect(reply.suggestions, isEmpty);
    expect(reply.summary, isEmpty);
    expect(reply.simulated, isFalse);
  });

  streamUrlTests();

  test('simulated data stays available in mock mode', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(
      await container.read(recommendationRepositoryProvider).list(),
      isNotEmpty,
    );
  });
}

void streamUrlTests() {
  test('the inspection keeps the video URL the server reports', () {
    final inspection = inspectionFromApi({
      'id': 'abc',
      'project': 'Obra',
      'sector': 'A',
      'status': 'ACTIVE',
      'createdAt': '2026-12-19T17:33:53-03:00',
      'streamUrl': 'http://10.0.0.1:8001/streams/abc/processed',
    });
    expect(inspection.streamUrl, 'http://10.0.0.1:8001/streams/abc/processed');
    expect(
      Inspection.fromJson(inspection.toJson()).streamUrl,
      inspection.streamUrl,
    );
  });
}
