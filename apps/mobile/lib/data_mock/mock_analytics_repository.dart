import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/data_mock/mock_simulation.dart';
import 'package:obravision_mobile/features/analytics/data/analytics_calculator.dart';
import 'package:obravision_mobile/features/analytics/data/analytics_repository.dart';
import 'package:obravision_mobile/features/analytics/models/period_summary.dart';
import 'package:obravision_mobile/features/analytics/models/ppe_kind.dart';
import 'package:obravision_mobile/features/analytics/models/safety_patterns.dart';

class MockAnalyticsRepository implements AnalyticsRepository {
  MockAnalyticsRepository(this._calculator, this._simulation);

  final AnalyticsCalculator _calculator;
  final MockSimulation _simulation;

  @override
  Future<PeriodSummary> summary({
    required String project,
    required SummaryPeriod period,
    required DateTime date,
    String? sector,
    PpeKind? ppe,
  }) async {
    await _simulation.gate();
    _checkProject(project);
    return _calculator.summary(
      period: period,
      date: date,
      sector: sector,
      ppe: ppe,
    );
  }

  @override
  Future<SafetyPatterns> patterns({
    required String project,
    required DateTime from,
    required DateTime to,
    String? sector,
    PpeKind? ppe,
  }) async {
    await _simulation.gate();
    _checkProject(project);
    return _calculator.patterns(from: from, to: to, sector: sector, ppe: ppe);
  }

  void _checkProject(String project) {
    if (project != _calculator.project) {
      throw const AppFailure(
        'No se encontró lo que se pidió',
        kind: FailureKind.notFound,
      );
    }
  }
}
