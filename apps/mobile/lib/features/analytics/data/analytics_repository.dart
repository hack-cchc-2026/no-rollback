import 'package:obravision_mobile/features/analytics/models/period_summary.dart';
import 'package:obravision_mobile/features/analytics/models/ppe_kind.dart';
import 'package:obravision_mobile/features/analytics/models/safety_patterns.dart';

/// Reports by period and patterns. Same shape as `GET /api/summaries` and
/// `GET /api/patterns`; `project` is the exact project name.
abstract interface class AnalyticsRepository {
  /// [date] is any day of the period. A week goes from Monday to Sunday.
  Future<PeriodSummary> summary({
    required String project,
    required SummaryPeriod period,
    required DateTime date,
    String? sector,
    PpeKind? ppe,
  });

  /// [from] and [to] are inclusive days.
  Future<SafetyPatterns> patterns({
    required String project,
    required DateTime from,
    required DateTime to,
    String? sector,
    PpeKind? ppe,
  });
}
