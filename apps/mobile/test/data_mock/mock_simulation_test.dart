import 'package:flutter_test/flutter_test.dart';
import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/data_mock/mock_simulation.dart';

void main() {
  test('instant simulation does nothing', () async {
    await MockSimulation.instant().gate();
  });

  test('forced error and offline throw the matching failure', () async {
    final simulation = MockSimulation.instant()..failure = MockFailure.error;
    await expectLater(
      simulation.gate(),
      throwsA(
        isA<AppFailure>().having((f) => f.kind, 'kind', FailureKind.server),
      ),
    );
    simulation.failure = MockFailure.offline;
    await expectLater(
      simulation.gate(),
      throwsA(
        isA<AppFailure>().having((f) => f.kind, 'kind', FailureKind.offline),
      ),
    );
  });

  test('latency delays the call', () async {
    final stopwatch = Stopwatch()..start();
    await MockSimulation(latency: const Duration(milliseconds: 40)).gate();
    expect(stopwatch.elapsedMilliseconds, greaterThanOrEqualTo(35));
  });
}
