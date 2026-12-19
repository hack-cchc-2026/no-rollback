import 'package:obravision_mobile/core/network/api_client.dart';
import 'package:obravision_mobile/features/analytics/data/analytics_repository.dart';
import 'package:obravision_mobile/features/analytics/models/period_summary.dart';
import 'package:obravision_mobile/features/analytics/models/ppe_kind.dart';
import 'package:obravision_mobile/features/analytics/models/safety_patterns.dart';

/// `GET /api/summaries` and `GET /api/patterns`. The server computes them
/// without AI and leaves out the dismissed incidents.
class RemoteAnalyticsRepository implements AnalyticsRepository {
  RemoteAnalyticsRepository(this._api);

  final ApiClient _api;

  @override
  Future<PeriodSummary> summary({
    required String project,
    required SummaryPeriod period,
    required DateTime date,
    String? sector,
    PpeKind? ppe,
  }) async {
    final json = await _api.get(
      '/api/summaries',
      query: {
        'project': project,
        'period': period.apiCode,
        'date': _date(date),
        ..._filters(sector, ppe),
      },
    );
    return PeriodSummary.fromJson(json! as Map<String, dynamic>);
  }

  @override
  Future<SafetyPatterns> patterns({
    required String project,
    required DateTime from,
    required DateTime to,
    String? sector,
    PpeKind? ppe,
  }) async {
    final json = await _api.get(
      '/api/patterns',
      query: {
        'project': project,
        'from': _date(from),
        'to': _date(to),
        ..._filters(sector, ppe),
      },
    );
    return SafetyPatterns.fromJson(json! as Map<String, dynamic>);
  }

  static Map<String, String> _filters(String? sector, PpeKind? ppe) => {
    'sector': ?sector,
    'ppe': ?ppe?.apiCode,
  };

  static String _date(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';
}
