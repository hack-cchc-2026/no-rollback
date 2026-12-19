import 'package:obravision_mobile/features/inspection/models/camera_source.dart';

enum InspectionStatus { active, paused, finished }

class Inspection {
  const Inspection({
    required this.id,
    required this.name,
    required this.projectId,
    required this.projectName,
    required this.sector,
    required this.source,
    required this.status,
    required this.startedAt,
    this.level,
    this.endedAt,
    this.pausedAt,
    this.pausedTotal = Duration.zero,
    this.ppeChecks = 0,
    this.streamUrl,
    this.videoUrl,
  });

  factory Inspection.fromJson(Map<String, dynamic> json) => Inspection(
    id: json['id'] as String,
    name: json['name'] as String,
    projectId: json['projectId'] as String,
    projectName: json['projectName'] as String,
    sector: json['sector'] as String,
    level: json['level'] as String?,
    source: CameraSource.values.byName(json['source'] as String),
    status: InspectionStatus.values.byName(json['status'] as String),
    startedAt: DateTime.parse(json['startedAt'] as String),
    endedAt: _date(json['endedAt']),
    pausedAt: _date(json['pausedAt']),
    pausedTotal: Duration(milliseconds: json['pausedTotalMs'] as int? ?? 0),
    ppeChecks: json['ppeChecks'] as int? ?? 0,
    streamUrl: json['streamUrl'] as String?,
    videoUrl: json['videoUrl'] as String?,
  );

  final String id;
  final String name;
  final String projectId;
  final String projectName;
  final String sector;
  final String? level;
  final CameraSource source;
  final InspectionStatus status;
  final DateTime startedAt;
  final DateTime? endedAt;
  final DateTime? pausedAt;
  final Duration pausedTotal;

  /// PPE detections evaluated during the session (denominator for the
  /// "detections without finding" metric).
  final int ppeChecks;

  /// Processed video of this session, as the server reports it.
  final String? streamUrl;

  /// Recording of the session with faces covered, once it has finished.
  final String? videoUrl;

  bool get isFinished => status == InspectionStatus.finished;

  String get location => level == null ? sector : '$sector · $level';

  /// Time spent inspecting, excluding pauses.
  Duration elapsed(DateTime now) {
    final end = switch (status) {
      InspectionStatus.finished => endedAt ?? now,
      InspectionStatus.paused => pausedAt ?? now,
      InspectionStatus.active => now,
    };
    final value = end.difference(startedAt) - pausedTotal;
    return value.isNegative ? Duration.zero : value;
  }

  Inspection pause(DateTime now) {
    if (status != InspectionStatus.active) return this;
    return _copy(status: InspectionStatus.paused, pausedAt: now);
  }

  Inspection resume(DateTime now) {
    if (status != InspectionStatus.paused || pausedAt == null) return this;
    return _copy(
      status: InspectionStatus.active,
      pausedTotal: pausedTotal + now.difference(pausedAt!),
      clearPausedAt: true,
    );
  }

  Inspection finish(DateTime now) {
    if (isFinished) return this;
    final extraPause = status == InspectionStatus.paused && pausedAt != null
        ? now.difference(pausedAt!)
        : Duration.zero;
    return _copy(
      status: InspectionStatus.finished,
      endedAt: now,
      pausedTotal: pausedTotal + extraPause,
      clearPausedAt: true,
    );
  }

  Inspection withSource(CameraSource value) => _copy(source: value);

  Inspection withPpeChecks(int value) => _copy(ppeChecks: value);

  Inspection _copy({
    InspectionStatus? status,
    CameraSource? source,
    DateTime? endedAt,
    DateTime? pausedAt,
    bool clearPausedAt = false,
    Duration? pausedTotal,
    int? ppeChecks,
  }) {
    return Inspection(
      id: id,
      name: name,
      projectId: projectId,
      projectName: projectName,
      sector: sector,
      level: level,
      source: source ?? this.source,
      status: status ?? this.status,
      startedAt: startedAt,
      endedAt: endedAt ?? this.endedAt,
      pausedAt: clearPausedAt ? null : (pausedAt ?? this.pausedAt),
      pausedTotal: pausedTotal ?? this.pausedTotal,
      ppeChecks: ppeChecks ?? this.ppeChecks,
      streamUrl: streamUrl,
      videoUrl: videoUrl,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'projectId': projectId,
    'projectName': projectName,
    'sector': sector,
    'level': level,
    'source': source.name,
    'status': status.name,
    'startedAt': startedAt.toIso8601String(),
    'endedAt': endedAt?.toIso8601String(),
    'pausedAt': pausedAt?.toIso8601String(),
    'pausedTotalMs': pausedTotal.inMilliseconds,
    'ppeChecks': ppeChecks,
    'streamUrl': streamUrl,
    'videoUrl': videoUrl,
  };
}

DateTime? _date(Object? value) =>
    value == null ? null : DateTime.parse(value as String);
