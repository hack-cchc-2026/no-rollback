import 'package:flutter_test/flutter_test.dart';
import 'package:obravision_mobile/data_mock/mock_analytics_data.dart';
import 'package:obravision_mobile/features/analytics/data/analytics_calculator.dart';
import 'package:obravision_mobile/features/analytics/models/period_summary.dart';
import 'package:obravision_mobile/features/analytics/models/ppe_kind.dart';

final _now = DateTime(2026, 12, 19, 11);
final _friday = DateTime(2026, 12, 18);
final _monday = DateTime(2026, 12, 14);

AnalyticsCalculator _data([DateTime? now]) =>
    MockAnalyticsData.build(now ?? _now);

void main() {
  group('daily report of the simulated data', () {
    final day = _data().summary(period: SummaryPeriod.day, date: _friday);

    test('keeps the figures of the mockup', () {
      expect(day.incidents, const PpeCounts(helmet: 2, vest: 4));
      expect(day.inspections.count, 12);
      expect(
        day.inspections.totalDuration,
        const Duration(hours: 4, minutes: 12),
      );
      expect(day.byDay, isNull);
    });

    test('puts the findings in the two inspections of the mockup', () {
      expect(day.inspectionsWithFindings, ['INS-0042', 'INS-0043']);
    });

    test('splits by hour and by sector', () {
      expect(
        {for (final h in day.byHour) h.hour: h.counts.total},
        {10: 2, 14: 4},
      );
      expect(day.bySector.first.sector, MockAnalyticsData.acopio);
      expect(day.bySector.first.counts.vest, 4);
    });
  });

  group('weekly report of the simulated data', () {
    final week = _data().summary(period: SummaryPeriod.week, date: _friday);

    test('keeps the figures of the mockup', () {
      expect(week.from, _monday);
      expect(week.to, DateTime(2026, 12, 21));
      expect(week.incidents, const PpeCounts(helmet: 7, vest: 17));
      expect(week.previous, const PpeCounts(helmet: 11, vest: 15));
      expect(week.inspections.count, 48);
      expect(
        week.inspections.totalDuration,
        const Duration(hours: 16, minutes: 40),
      );
    });

    test('computes the change instead of copying the mockup', () {
      expect(week.changeVsPrevious, closeTo(-2 / 26, 1e-9));
    });

    test('has the seven days, Monday first', () {
      expect(week.byDay, hasLength(7));
      expect(week.byDay!.first.date, _monday);
      expect(week.byDay![2].counts, const PpeCounts(helmet: 2, vest: 5));
      expect(week.byDay![5].counts.total, 0);
    });

    test('compliance is 93% and unknown time is not part of it', () {
      final time = week.ppeTime!;
      expect(time.compliance, closeTo(0.93, 0.005));
      expect(time.unknown, greaterThan(Duration.zero));
      expect(
        time.compliant + time.nonCompliant + time.unknown,
        week.inspections.totalDuration * 2,
      );
    });

    test('any day of the week gives the same week', () {
      final sunday = _data().summary(
        period: SummaryPeriod.week,
        date: DateTime(2026, 12, 20),
      );
      expect(sunday.from, week.from);
    });
  });

  group('filters', () {
    test('a sector and a kind narrow the figures', () {
      final vests = _data().summary(
        period: SummaryPeriod.week,
        date: _friday,
        ppe: PpeKind.vest,
      );
      expect(vests.incidents, const PpeCounts(vest: 17));
      expect(vests.ppeTime!.byType.keys, [PpeKind.vest]);

      final acopio = _data().summary(
        period: SummaryPeriod.week,
        date: _friday,
        sector: MockAnalyticsData.acopio,
      );
      expect(acopio.incidents, const PpeCounts(vest: 9));
    });

    test('dismissed cases are left out but counted in the review', () {
      final calculator = AnalyticsCalculator(
        project: 'P',
        inspections: [
          AnalyticsInspection(
            id: 'I',
            startedAt: DateTime(2026, 12, 18, 9),
            duration: const Duration(minutes: 30),
            sector: 'S',
          ),
        ],
        cases: [
          for (final (n, review) in CaseReview.values.indexed)
            AnalyticsCase(
              id: 'C$n',
              inspectionId: 'I',
              at: DateTime(2026, 12, 18, 9, n),
              sector: 'S',
              kind: PpeKind.helmet,
              review: review,
            ),
        ],
      );
      final day = calculator.summary(period: SummaryPeriod.day, date: _friday);

      expect(day.incidents.helmet, 2);
      expect(day.review.dismissed, 1);
      expect(day.ppeTime, isNull);
      expect(day.previous, isNull);
    });
  });

  group('patterns', () {
    final month = _data().patterns(from: DateTime(2026, 11, 19), to: _friday);

    test('finds the two recurring ones and nothing else', () {
      expect(month.patterns, hasLength(2));
      final vest = month.patterns.first;
      expect(vest.kind, PpeKind.vest);
      expect(vest.sector, MockAnalyticsData.acopio);
      expect((vest.fromHour, vest.toHour), (14.0, 15.5));
      expect(vest.cases, 33);
      expect(vest.trendVsPrevious, 0.18);
      final helmet = month.patterns.last;
      expect(helmet.kind, PpeKind.helmet);
      expect(helmet.sector, MockAnalyticsData.level3);
      expect((helmet.fromHour, helmet.toHour), (9.5, 11.0));
      expect(helmet.trendVsPrevious, -0.24);
    });

    test('a week shows the focus of the mockup: 9 cases, 53%', () {
      final week = _data().patterns(from: _monday, to: _friday);
      final focus = week.patterns.first;
      expect(focus.cases, 9);
      expect(focus.shareOfType, 0.53);
      expect(focus.weekdays, [1, 2, 3, 4, 5]);
      expect(focus.days, 5);
      expect(focus.sampleIncidentIds, hasLength(5));
    });

    test('the heatmap counts per weekday and hour', () {
      final wednesday = month.heatmap.where(
        (c) => c.weekday == 3 && c.hour == 14 && c.kind == PpeKind.vest,
      );
      expect(wednesday.map((c) => c.sector).toSet(), {
        MockAnalyticsData.acopio,
      });
      expect(wednesday.single.count, greaterThanOrEqualTo(6));
    });

    test('a pattern needs enough cases and days', () {
      final few = _data().patterns(from: _friday, to: _friday);
      expect(few.patterns, isEmpty);
      expect(few.heatmap, isNotEmpty);
    });

    test('a sector filter keeps only its patterns', () {
      final level3 = _data().patterns(
        from: DateTime(2026, 11, 19),
        to: _friday,
        sector: MockAnalyticsData.level3,
      );
      expect(level3.patterns.single.kind, PpeKind.helmet);
    });
  });

  test('dates follow the last Friday before today', () {
    expect(MockAnalyticsData.lastFriday(DateTime(2026, 12, 19)), _friday);
    expect(
      MockAnalyticsData.lastFriday(DateTime(2026, 12, 18)),
      DateTime(2026, 12, 11),
    );
    expect(MockAnalyticsData.lastFriday(DateTime(2026, 12, 21)), _friday);

    final shifted = _data(DateTime(2027, 1, 9))
        .summary(period: SummaryPeriod.week, date: DateTime(2027, 1, 8));
    expect(shifted.incidents, const PpeCounts(helmet: 7, vest: 17));
  });
}
