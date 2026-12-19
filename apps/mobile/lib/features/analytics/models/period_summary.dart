import 'package:obravision_mobile/features/analytics/models/ppe_kind.dart';

enum SummaryPeriod {
  day('DAY'),
  week('WEEK');

  const SummaryPeriod(this.apiCode);

  final String apiCode;
}

class InspectionTotals {
  const InspectionTotals({required this.count, required this.totalDuration});

  factory InspectionTotals.fromJson(Map<String, dynamic> json) =>
      InspectionTotals(
        count: json['count'] as int,
        totalDuration: Duration(milliseconds: json['totalDurationMs'] as int),
      );

  final int count;
  final Duration totalDuration;
}

class HourBucket {
  const HourBucket({required this.hour, required this.counts});

  factory HourBucket.fromJson(Map<String, dynamic> json) =>
      HourBucket(hour: json['hour'] as int, counts: PpeCounts.fromJson(json));

  final int hour;
  final PpeCounts counts;
}

class SectorBucket {
  const SectorBucket({required this.sector, required this.counts});

  factory SectorBucket.fromJson(Map<String, dynamic> json) => SectorBucket(
    sector: json['sector'] as String,
    counts: PpeCounts.fromJson(json),
  );

  final String sector;
  final PpeCounts counts;
}

class DayBucket {
  const DayBucket({required this.date, required this.counts});

  factory DayBucket.fromJson(Map<String, dynamic> json) => DayBucket(
    date: DateTime.parse(json['date'] as String),
    counts: PpeCounts.fromJson(json),
  );

  final DateTime date;
  final PpeCounts counts;
}

/// Time with and without PPE. [unknown] is time without evidence and never
/// counts as compliance.
class PpeTime {
  const PpeTime({
    required this.compliant,
    required this.nonCompliant,
    required this.unknown,
    this.byType = const {},
  });

  factory PpeTime.fromJson(Map<String, dynamic> json) {
    final byType = json['byType'] as Map<String, dynamic>? ?? const {};
    return PpeTime(
      compliant: Duration(milliseconds: json['compliantMs'] as int),
      nonCompliant: Duration(milliseconds: json['nonCompliantMs'] as int),
      unknown: Duration(milliseconds: json['unknownMs'] as int),
      byType: {
        for (final entry in byType.entries)
          _kindOf(entry.key): PpeTime.fromJson(
            entry.value as Map<String, dynamic>,
          ),
      },
    );
  }

  static PpeKind _kindOf(String code) =>
      PpeKind.values.firstWhere((k) => k.apiCode == code);

  final Duration compliant;
  final Duration nonCompliant;
  final Duration unknown;
  final Map<PpeKind, PpeTime> byType;

  /// 0 to 1, from the measured time only. Null when nothing was measured.
  double? get compliance {
    final measured = (compliant + nonCompliant).inMilliseconds;
    return measured == 0 ? null : compliant.inMilliseconds / measured;
  }
}

class ReviewTotals {
  const ReviewTotals({
    this.pending = 0,
    this.confirmed = 0,
    this.dismissed = 0,
  });

  factory ReviewTotals.fromJson(Map<String, dynamic> json) => ReviewTotals(
    pending: json['pending'] as int? ?? 0,
    confirmed: json['confirmed'] as int? ?? 0,
    dismissed: json['dismissed'] as int? ?? 0,
  );

  final int pending;
  final int confirmed;
  final int dismissed;
}

/// Answer of `GET /api/summaries`. Counts are possible incidents without the
/// dismissed ones.
class PeriodSummary {
  const PeriodSummary({
    required this.period,
    required this.from,
    required this.to,
    required this.project,
    required this.inspections,
    required this.incidents,
    required this.previous,
    required this.byHour,
    required this.bySector,
    required this.byDay,
    required this.ppeTime,
    required this.inspectionsWithFindings,
    required this.review,
  });

  factory PeriodSummary.fromJson(Map<String, dynamic> json) {
    List<T> list<T>(String key, T Function(Map<String, dynamic>) parse) => [
      for (final item in json[key] as List<dynamic>)
        parse(item as Map<String, dynamic>),
    ];
    final previous = json['previous'] as Map<String, dynamic>?;
    final byDay = json['byDay'] as List<dynamic>?;
    final ppeTime = json['ppeTime'] as Map<String, dynamic>?;
    return PeriodSummary(
      period: SummaryPeriod.values.firstWhere(
        (p) => p.apiCode == json['period'],
      ),
      from: DateTime.parse(json['from'] as String).toLocal(),
      to: DateTime.parse(json['to'] as String).toLocal(),
      project: json['project'] as String,
      inspections: InspectionTotals.fromJson(
        json['inspections'] as Map<String, dynamic>,
      ),
      incidents: PpeCounts.fromIncidentTotals(
        json['incidents'] as Map<String, dynamic>,
      ),
      previous: previous == null
          ? null
          : PpeCounts.fromIncidentTotals(previous),
      byHour: list('byHour', HourBucket.fromJson),
      bySector: list('bySector', SectorBucket.fromJson),
      byDay: byDay == null
          ? null
          : [
              for (final item in byDay)
                DayBucket.fromJson(item as Map<String, dynamic>),
            ],
      ppeTime: ppeTime == null ? null : PpeTime.fromJson(ppeTime),
      inspectionsWithFindings:
          (json['inspectionsWithFindings'] as List<dynamic>).cast<String>(),
      review: ReviewTotals.fromJson(json['review'] as Map<String, dynamic>),
    );
  }

  final SummaryPeriod period;
  final DateTime from;

  /// Exclusive: the start of the day after the last one.
  final DateTime to;
  final String project;
  final InspectionTotals inspections;
  final PpeCounts incidents;

  /// The period before, or null when it had no inspections.
  final PpeCounts? previous;
  final List<HourBucket> byHour;
  final List<SectorBucket> bySector;

  /// The seven days of a week; null for a day.
  final List<DayBucket>? byDay;

  /// Null when no inspection measured it: hide the compliance card.
  final PpeTime? ppeTime;
  final List<String> inspectionsWithFindings;
  final ReviewTotals review;

  int get total => incidents.total;

  /// Change of the total against the previous period, or null without one.
  double? get changeVsPrevious {
    final before = previous?.total ?? 0;
    return before == 0 ? null : (total - before) / before;
  }
}
