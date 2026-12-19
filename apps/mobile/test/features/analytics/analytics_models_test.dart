import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:obravision_mobile/features/analytics/models/period_summary.dart';
import 'package:obravision_mobile/features/analytics/models/ppe_kind.dart';
import 'package:obravision_mobile/features/analytics/models/safety_patterns.dart';

Map<String, dynamic> _fixture(String name) => jsonDecode(
  File('test/features/analytics/fixtures/$name').readAsStringSync(),
) as Map<String, dynamic>;

void main() {
  // Responses copied from the demo project of the real server.
  test('reads a weekly summary as the API sends it', () {
    final summary = PeriodSummary.fromJson(_fixture('summary_week.json'));

    expect(summary.period, SummaryPeriod.week);
    expect(summary.inspections.count, 15);
    expect(
      summary.inspections.totalDuration,
      const Duration(hours: 6, minutes: 40),
    );
    expect(summary.incidents, const PpeCounts(helmet: 4, vest: 9));
    expect(summary.previous, const PpeCounts(helmet: 12, vest: 11));
    expect(summary.byDay, hasLength(7));
    expect(summary.review.pending, 7);
    expect(summary.changeVsPrevious, closeTo((13 - 23) / 23, 1e-9));
  });

  test('compliance comes from measured time and leaves unknown aside', () {
    final time = PeriodSummary.fromJson(_fixture('summary_week.json')).ppeTime!;

    expect(time.compliance, closeTo(0.9791, 1e-3));
    expect(time.unknown.inMilliseconds, 12304566);
    expect(time.byType[PpeKind.vest]!.compliance, closeTo(0.9677, 1e-3));
  });

  test('a period without a previous one has no change', () {
    final json = _fixture('summary_week.json')
      ..['previous'] = null
      ..['ppeTime'] = null;
    final summary = PeriodSummary.fromJson(json);

    expect(summary.previous, isNull);
    expect(summary.changeVsPrevious, isNull);
    expect(summary.ppeTime, isNull);
  });

  test('reads patterns and the heatmap', () {
    final result = SafetyPatterns.fromJson(_fixture('patterns.json'));

    expect(result.thresholds.minCases, 5);
    expect(result.thresholds.windowMinutes, 90);
    expect(result.patterns, isNotEmpty);
    final first = result.patterns.first;
    expect(first.kind, PpeKind.vest);
    expect(first.toHour, greaterThan(first.fromHour));
    expect(first.trendVsPrevious, isNull);
    expect(
      result.heatmap.every((c) => c.weekday >= 1 && c.weekday <= 7),
      isTrue,
    );
    expect(result.sectors, contains(first.sector));
  });

  test('rejects an incident type the app does not know', () {
    expect(
      () => PpeKind.fromIncidentCode('POSSIBLE_MISSING_BOOTS'),
      throwsFormatException,
    );
  });
}
