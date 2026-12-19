import 'package:obravision_mobile/features/analytics/models/ppe_kind.dart';

/// Cases of one kind, in one sector, at one hour of one weekday.
class HeatmapCell {
  const HeatmapCell({
    required this.weekday,
    required this.hour,
    required this.sector,
    required this.kind,
    required this.count,
  });

  factory HeatmapCell.fromJson(Map<String, dynamic> json) => HeatmapCell(
    weekday: json['weekday'] as int,
    hour: json['hour'] as int,
    sector: json['sector'] as String,
    kind: PpeKind.fromIncidentCode(json['type'] as String),
    count: json['count'] as int,
  );

  /// 1 is Monday and 7 is Sunday.
  final int weekday;
  final int hour;
  final String sector;
  final PpeKind kind;
  final int count;
}

/// Repeated incidents of one kind, in one sector, at the same time of day.
/// Describes places and times, never people.
class SafetyPattern {
  const SafetyPattern({
    required this.id,
    required this.kind,
    required this.sector,
    required this.weekdays,
    required this.fromHour,
    required this.toHour,
    required this.cases,
    required this.days,
    required this.shareOfType,
    required this.trendVsPrevious,
    required this.sampleIncidentIds,
  });

  factory SafetyPattern.fromJson(Map<String, dynamic> json) => SafetyPattern(
    id: json['id'] as String,
    kind: PpeKind.fromIncidentCode(json['type'] as String),
    sector: json['sector'] as String,
    weekdays: (json['weekdays'] as List<dynamic>).cast<int>(),
    fromHour: (json['fromHour'] as num).toDouble(),
    toHour: (json['toHour'] as num).toDouble(),
    cases: json['cases'] as int,
    days: json['days'] as int,
    shareOfType: (json['shareOfType'] as num).toDouble(),
    trendVsPrevious: (json['trendVsPrevious'] as num?)?.toDouble(),
    sampleIncidentIds: (json['sampleIncidentIds'] as List<dynamic>)
        .cast<String>(),
  );

  final String id;
  final PpeKind kind;
  final String sector;
  final List<int> weekdays;

  /// 14.5 is 14:30.
  final double fromHour;
  final double toHour;
  final int cases;

  /// Different dates with cases.
  final int days;

  /// Part of all the incidents of this kind, 0 to 1.
  final double shareOfType;

  /// Change against the previous range of the same length; null if it had no
  /// cases.
  final double? trendVsPrevious;
  final List<String> sampleIncidentIds;
}

class PatternThresholds {
  const PatternThresholds({
    required this.minCases,
    required this.minDays,
    required this.windowMinutes,
  });

  factory PatternThresholds.fromJson(Map<String, dynamic> json) =>
      PatternThresholds(
        minCases: json['minCases'] as int,
        minDays: json['minDays'] as int,
        windowMinutes: json['windowMinutes'] as int,
      );

  final int minCases;
  final int minDays;
  final int windowMinutes;
}

/// Answer of `GET /api/patterns`. The heatmap only has hours that were
/// inspected: an empty cell does not mean there is no risk.
class SafetyPatterns {
  const SafetyPatterns({
    required this.heatmap,
    required this.patterns,
    required this.thresholds,
  });

  factory SafetyPatterns.fromJson(Map<String, dynamic> json) => SafetyPatterns(
    heatmap: [
      for (final cell in json['heatmap'] as List<dynamic>)
        HeatmapCell.fromJson(cell as Map<String, dynamic>),
    ],
    patterns: [
      for (final pattern in json['patterns'] as List<dynamic>)
        SafetyPattern.fromJson(pattern as Map<String, dynamic>),
    ],
    thresholds: PatternThresholds.fromJson(
      json['thresholds'] as Map<String, dynamic>,
    ),
  );

  final List<HeatmapCell> heatmap;
  final List<SafetyPattern> patterns;
  final PatternThresholds thresholds;

  Set<String> get sectors => {for (final cell in heatmap) cell.sector};
}
