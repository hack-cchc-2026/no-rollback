import 'package:obravision_mobile/features/analytics/models/period_summary.dart';
import 'package:obravision_mobile/features/analytics/models/ppe_kind.dart';
import 'package:obravision_mobile/features/analytics/models/safety_patterns.dart';

enum CaseReview { pending, confirmed, dismissed }

/// One possible incident, reduced to what the reports need.
class AnalyticsCase {
  const AnalyticsCase({
    required this.id,
    required this.inspectionId,
    required this.at,
    required this.sector,
    required this.kind,
    this.review = CaseReview.pending,
  });

  final String id;
  final String inspectionId;
  final DateTime at;
  final String sector;
  final PpeKind kind;
  final CaseReview review;

  int get minute => at.hour * 60 + at.minute;
}

class AnalyticsInspection {
  const AnalyticsInspection({
    required this.id,
    required this.startedAt,
    required this.duration,
    required this.sector,
    this.nonCompliantShare = const {},
    this.unknownShare = 0,
  });

  final String id;
  final DateTime startedAt;
  final Duration duration;
  final String sector;

  /// Share of the measured time without the PPE, per kind. Empty means the
  /// inspection did not measure PPE time.
  final Map<PpeKind, double> nonCompliantShare;

  /// Share of the whole time without evidence.
  final double unknownShare;

  bool get measured => nonCompliantShare.isNotEmpty;
}

/// Computes the same figures as `GET /api/summaries` and `GET /api/patterns`
/// (same thresholds and rounding), from cases and inspections the phone has.
class AnalyticsCalculator {
  const AnalyticsCalculator({
    required this.project,
    required this.cases,
    required this.inspections,
    this.minCases = 5,
    this.minDays = 3,
    this.windowMinutes = 90,
    this.samples = 5,
  });

  final String project;
  final List<AnalyticsCase> cases;
  final List<AnalyticsInspection> inspections;
  final int minCases;
  final int minDays;
  final int windowMinutes;
  final int samples;

  PeriodSummary summary({
    required SummaryPeriod period,
    required DateTime date,
    String? sector,
    PpeKind? ppe,
  }) {
    final days = period == SummaryPeriod.day ? 1 : 7;
    final first = period == SummaryPeriod.day
        ? _day(date)
        : _shift(_day(date), -(date.weekday - DateTime.monday));
    final end = _shift(first, days);
    final before = _shift(first, -days);

    List<AnalyticsInspection> inspectionsIn(DateTime from, DateTime to) => [
      for (final i in inspections)
        if (_inside(i.startedAt, from, to) && _sectorMatches(i.sector, sector))
          i,
    ];
    List<AnalyticsCase> casesIn(DateTime from, DateTime to) => [
      for (final c in cases)
        if (_inside(c.at, from, to) &&
            _sectorMatches(c.sector, sector) &&
            (ppe == null || c.kind == ppe))
          c,
    ];

    final inRange = casesIn(first, end);
    final kept = _kept(inRange);
    final measured = inspectionsIn(first, end);
    final hadPrevious = inspectionsIn(before, first).isNotEmpty;

    final byDay = <DateTime, List<AnalyticsCase>>{};
    for (final c in kept) {
      byDay.putIfAbsent(_day(c.at), () => []).add(c);
    }
    return PeriodSummary(
      period: period,
      from: first,
      to: end,
      project: project,
      inspections: InspectionTotals(
        count: measured.length,
        totalDuration: measured.fold(
          Duration.zero,
          (sum, i) => sum + i.duration,
        ),
      ),
      incidents: _counts(kept),
      previous: hadPrevious ? _counts(_kept(casesIn(before, first))) : null,
      byHour: [
        for (final entry in _group(kept, (c) => c.at.hour))
          HourBucket(hour: entry.$1, counts: entry.$2),
      ],
      bySector: [
        for (final entry
            in _group(kept, (c) => c.sector)..sort((a, b) {
              final byTotal = b.$2.total.compareTo(a.$2.total);
              return byTotal != 0 ? byTotal : a.$1.compareTo(b.$1);
            }))
          SectorBucket(sector: entry.$1, counts: entry.$2),
      ],
      byDay: period == SummaryPeriod.day
          ? null
          : [
              for (var n = 0; n < days; n++)
                DayBucket(
                  date: _shift(first, n),
                  counts: _counts(byDay[_shift(first, n)] ?? const []),
                ),
            ],
      ppeTime: _ppeTime(measured, ppe),
      inspectionsWithFindings: {for (final c in kept) c.inspectionId}.toList(),
      review: ReviewTotals(
        pending: inRange.where((c) => c.review == CaseReview.pending).length,
        confirmed: inRange
            .where((c) => c.review == CaseReview.confirmed)
            .length,
        dismissed: inRange
            .where((c) => c.review == CaseReview.dismissed)
            .length,
      ),
    );
  }

  SafetyPatterns patterns({
    required DateTime from,
    required DateTime to,
    String? sector,
    PpeKind? ppe,
  }) {
    final first = _day(from);
    final length = _day(to).difference(first).inDays + 1;
    final end = _shift(first, length);
    final start = _shift(first, -length);

    List<AnalyticsCase> casesIn(DateTime a, DateTime b) => _kept([
      for (final c in cases)
        if (_inside(c.at, a, b) &&
            _sectorMatches(c.sector, sector) &&
            (ppe == null || c.kind == ppe))
          c,
    ]);
    final current = casesIn(first, end);
    final previous = casesIn(start, first);

    final cells = <(int, int, String, PpeKind), int>{};
    final groups = <(String, PpeKind), List<AnalyticsCase>>{};
    final totals = <PpeKind, int>{};
    for (final c in current) {
      final key = (c.at.weekday, c.at.hour, c.sector, c.kind);
      cells[key] = (cells[key] ?? 0) + 1;
      groups.putIfAbsent((c.sector, c.kind), () => []).add(c);
      totals[c.kind] = (totals[c.kind] ?? 0) + 1;
    }
    final sortedCells = cells.entries.toList()
      ..sort((a, b) {
        final x = a.key;
        final y = b.key;
        final byWeekday = x.$1.compareTo(y.$1);
        if (byWeekday != 0) return byWeekday;
        final byHour = x.$2.compareTo(y.$2);
        if (byHour != 0) return byHour;
        final bySector = x.$3.compareTo(y.$3);
        return bySector != 0 ? bySector : x.$4.index.compareTo(y.$4.index);
      });

    final found = [
      for (final group in groups.values)
        for (final window in _windows(group))
          _pattern(window, totals[window.first.kind]!, previous),
    ]..sort(_byRelevance);

    return SafetyPatterns(
      heatmap: [
        for (final e in sortedCells)
          HeatmapCell(
            weekday: e.key.$1,
            hour: e.key.$2,
            sector: e.key.$3,
            kind: e.key.$4,
            count: e.value,
          ),
      ],
      patterns: found,
      thresholds: PatternThresholds(
        minCases: minCases,
        minDays: minDays,
        windowMinutes: windowMinutes,
      ),
    );
  }

  /// Takes the fullest window first, then looks for others in what is left.
  List<List<AnalyticsCase>> _windows(List<AnalyticsCase> group) {
    var remaining = [...group]
      ..sort((a, b) {
        final byMinute = a.minute.compareTo(b.minute);
        return byMinute != 0 ? byMinute : a.at.compareTo(b.at);
      });
    final windows = <List<AnalyticsCase>>[];
    while (true) {
      List<AnalyticsCase>? best;
      for (final opening in remaining) {
        final window = [
          for (final c in remaining)
            if (c.minute - opening.minute >= 0 &&
                c.minute - opening.minute < windowMinutes)
              c,
        ];
        final dates = {for (final c in window) _day(c.at)};
        final valid = window.length >= minCases && dates.length >= minDays;
        if (valid && (best == null || window.length > best.length)) {
          best = window;
        }
      }
      if (best == null) return windows;
      windows.add(best);
      final taken = {for (final c in best) c.id};
      remaining = [
        for (final c in remaining)
          if (!taken.contains(c.id)) c,
      ];
    }
  }

  SafetyPattern _pattern(
    List<AnalyticsCase> window,
    int totalOfKind,
    List<AnalyticsCase> previous,
  ) {
    final sector = window.first.sector;
    final kind = window.first.kind;
    // Rounded outwards to half hours, which read better than exact minutes.
    final from = (window.first.minute ~/ 30) / 2;
    final to = (window.last.minute ~/ 30 + 1) / 2;
    final before = previous
        .where(
          (c) =>
              c.sector == sector &&
              c.kind == kind &&
              c.minute >= from * 60 &&
              c.minute < to * 60,
        )
        .length;
    final latest = [...window]..sort((a, b) => b.at.compareTo(a.at));
    return SafetyPattern(
      id: '$sector:${kind.incidentCode}:$from',
      kind: kind,
      sector: sector,
      weekdays: ({for (final c in window) c.at.weekday}.toList()..sort()),
      fromHour: from,
      toHour: to,
      cases: window.length,
      days: {for (final c in window) _day(c.at)}.length,
      shareOfType: _round2(window.length / totalOfKind),
      trendVsPrevious: before == 0
          ? null
          : _round2((window.length - before) / before),
      sampleIncidentIds: [for (final c in latest.take(samples)) c.id],
    );
  }

  static int _byRelevance(SafetyPattern a, SafetyPattern b) {
    final byCases = b.cases.compareTo(a.cases);
    if (byCases != 0) return byCases;
    final bySector = a.sector.compareTo(b.sector);
    if (bySector != 0) return bySector;
    final byKind = a.kind.index.compareTo(b.kind.index);
    return byKind != 0 ? byKind : a.fromHour.compareTo(b.fromHour);
  }

  PpeTime? _ppeTime(List<AnalyticsInspection> measured, PpeKind? ppe) {
    final used = [
      for (final i in measured)
        if (i.measured) i,
    ];
    if (used.isEmpty) return null;
    final kinds = ppe == null ? PpeKind.values : [ppe];
    final byType = {
      for (final kind in kinds) kind: _timeOf(used, [kind]),
    };
    final all = _timeOf(used, kinds);
    return PpeTime(
      compliant: all.compliant,
      nonCompliant: all.nonCompliant,
      unknown: all.unknown,
      byType: byType,
    );
  }

  PpeTime _timeOf(List<AnalyticsInspection> used, List<PpeKind> kinds) {
    var compliant = 0;
    var non = 0;
    var unknown = 0;
    for (final i in used) {
      final total = i.duration.inMilliseconds;
      final gap = (total * i.unknownShare).round();
      final seen = total - gap;
      for (final kind in kinds) {
        final bad = (seen * (i.nonCompliantShare[kind] ?? 0)).round();
        non += bad;
        compliant += seen - bad;
        unknown += gap;
      }
    }
    return PpeTime(
      compliant: Duration(milliseconds: compliant),
      nonCompliant: Duration(milliseconds: non),
      unknown: Duration(milliseconds: unknown),
    );
  }

  static List<AnalyticsCase> _kept(List<AnalyticsCase> list) => [
    for (final c in list)
      if (c.review != CaseReview.dismissed) c,
  ];

  static PpeCounts _counts(List<AnalyticsCase> list) => PpeCounts(
    helmet: list.where((c) => c.kind == PpeKind.helmet).length,
    vest: list.where((c) => c.kind == PpeKind.vest).length,
  );

  /// Groups by [key] and sorts by key.
  static List<(K, PpeCounts)> _group<K extends Comparable<Object>>(
    List<AnalyticsCase> list,
    K Function(AnalyticsCase) key,
  ) {
    final groups = <K, List<AnalyticsCase>>{};
    for (final c in list) {
      groups.putIfAbsent(key(c), () => []).add(c);
    }
    return [
      for (final k in groups.keys.toList()..sort()) (k, _counts(groups[k]!)),
    ];
  }

  static bool _sectorMatches(String value, String? filter) =>
      filter == null || value == filter;

  static bool _inside(DateTime at, DateTime from, DateTime to) =>
      !at.isBefore(from) && at.isBefore(to);

  static DateTime _day(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  static DateTime _shift(DateTime day, int days) =>
      DateTime(day.year, day.month, day.day + days);

  static double _round2(double value) => (value * 100).round() / 100;
}
