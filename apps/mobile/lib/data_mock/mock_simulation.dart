import 'package:obravision_mobile/core/errors/app_failure.dart';

enum MockFailure { none, error, offline }

/// Lets the app and the tests force latency, errors and disconnection on the
/// mock repositories so every screen state can be exercised.
class MockSimulation {
  MockSimulation({
    this.latency = const Duration(milliseconds: 250),
    this.failure = MockFailure.none,
  });

  MockSimulation.instant() : this(latency: Duration.zero);

  Duration latency;
  MockFailure failure;

  /// Awaited at the start of every repository call.
  Future<void> gate() async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    switch (failure) {
      case MockFailure.none:
        return;
      case MockFailure.error:
        throw const AppFailure(
          'Error simulado del servidor',
          kind: FailureKind.server,
        );
      case MockFailure.offline:
        throw const AppFailure.offline();
    }
  }
}
