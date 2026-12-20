enum IncidentSeverity { critical, warning }

enum IncidentStatus { pending, inProgress, resolved }

/// `vision` incidents come from the Vision Worker (`INCIDENT_DETECTED` in
/// `contracts/`); `manual` ones are registered by the supervisor.
enum IncidentSource { vision, manual }

enum IncidentType {
  missingHelmet('Posible falta de casco', 'EPP obligatorio'),
  missingVest('Posible falta de chaleco', 'EPP obligatorio'),
  missingHelmetAndVest('Posible falta de casco y chaleco', 'EPP obligatorio'),
  missingGuardrail('Andamio sin baranda', 'Protección colectiva'),
  openElectricalPanel('Tablero provisorio abierto', 'Riesgo eléctrico'),
  other('Otro hallazgo', 'Otros');

  const IncidentType(this.defaultTitle, this.category);

  final String defaultTitle;
  final String category;
}

/// Note of an incident the supervisor discarded during the review.
const dismissedNote = 'Descartada en la revisión';

class Incident {
  const Incident({
    required this.id,
    required this.inspectionId,
    required this.type,
    required this.title,
    required this.description,
    required this.severity,
    required this.status,
    required this.source,
    required this.detectedAt,
    required this.location,
    this.confidence,
    this.evidenceIds = const [],
    this.correctiveAction,
    this.resolvedAt,
    this.resolutionNote,
    this.photoUrls = const [],
    this.startedMs,
  });

  factory Incident.fromJson(Map<String, dynamic> json) => Incident(
    id: json['id'] as String,
    inspectionId: json['inspectionId'] as String,
    type: IncidentType.values.byName(json['type'] as String),
    title: json['title'] as String,
    description: json['description'] as String,
    severity: IncidentSeverity.values.byName(json['severity'] as String),
    status: IncidentStatus.values.byName(json['status'] as String),
    source: IncidentSource.values.byName(json['source'] as String),
    detectedAt: DateTime.parse(json['detectedAt'] as String),
    location: json['location'] as String,
    confidence: (json['confidence'] as num?)?.toDouble(),
    evidenceIds: (json['evidenceIds'] as List<dynamic>? ?? const [])
        .cast<String>(),
    correctiveAction: json['correctiveAction'] as String?,
    resolvedAt: json['resolvedAt'] == null
        ? null
        : DateTime.parse(json['resolvedAt'] as String),
    resolutionNote: json['resolutionNote'] as String?,
    photoUrls: (json['photoUrls'] as List<dynamic>? ?? const []).cast<String>(),
    startedMs: json['startedMs'] as int?,
  );

  final String id;
  final String inspectionId;
  final IncidentType type;
  final String title;
  final String description;
  final IncidentSeverity severity;
  final IncidentStatus status;
  final IncidentSource source;
  final DateTime detectedAt;
  final String location;

  /// 0..1, only for vision incidents.
  final double? confidence;
  final List<String> evidenceIds;
  final String? correctiveAction;
  final DateTime? resolvedAt;
  final String? resolutionNote;

  /// Photos the server holds for this incident, in the order it sends them
  /// (the person's crop first, then the whole frame).
  final List<String> photoUrls;

  /// Milliseconds since the inspection began, where the incident starts in
  /// the recorded video.
  final int? startedMs;

  /// The same incident after a review decision. Going back to pending clears
  /// the resolution.
  Incident withReview(IncidentStatus next, {String? note, DateTime? at}) =>
      Incident(
        id: id,
        inspectionId: inspectionId,
        type: type,
        title: title,
        description: description,
        severity: severity,
        status: next,
        source: source,
        detectedAt: detectedAt,
        location: location,
        confidence: confidence,
        evidenceIds: evidenceIds,
        correctiveAction: correctiveAction,
        resolvedAt: next == IncidentStatus.resolved ? at : null,
        resolutionNote: next == IncidentStatus.resolved ? note : null,
        photoUrls: photoUrls,
        startedMs: startedMs,
      );

  String get category => type.category;
  bool get isResolved => status == IncidentStatus.resolved;
  bool get isOpen => !isResolved;
  bool get isVision => source == IncidentSource.vision;

  /// A vision incident the supervisor reviewed and threw out.
  bool get isDismissed => isResolved && resolutionNote == dismissedNote;

  /// A vision incident nobody has reviewed yet.
  bool get needsReview => isVision && status == IncidentStatus.pending;

  /// Vision detections are never final: a person must review them.
  bool get requiresHumanReview => isVision;

  Incident resolve(DateTime now, {String? note}) => _copy(
    status: IncidentStatus.resolved,
    resolvedAt: now,
    resolutionNote: note ?? resolutionNote,
  );

  Incident withStatus(IncidentStatus value, DateTime now) =>
      value == IncidentStatus.resolved
      ? resolve(now)
      : _copy(status: value, clearResolution: true);

  Incident _copy({
    IncidentStatus? status,
    DateTime? resolvedAt,
    String? resolutionNote,
    bool clearResolution = false,
  }) {
    return Incident(
      id: id,
      inspectionId: inspectionId,
      type: type,
      title: title,
      description: description,
      severity: severity,
      status: status ?? this.status,
      source: source,
      detectedAt: detectedAt,
      location: location,
      confidence: confidence,
      evidenceIds: evidenceIds,
      correctiveAction: correctiveAction,
      resolvedAt: clearResolution ? null : (resolvedAt ?? this.resolvedAt),
      resolutionNote: clearResolution
          ? null
          : (resolutionNote ?? this.resolutionNote),
      photoUrls: photoUrls,
      startedMs: startedMs,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'inspectionId': inspectionId,
    'type': type.name,
    'title': title,
    'description': description,
    'severity': severity.name,
    'status': status.name,
    'source': source.name,
    'detectedAt': detectedAt.toIso8601String(),
    'location': location,
    'confidence': confidence,
    'evidenceIds': evidenceIds,
    'correctiveAction': correctiveAction,
    'resolvedAt': resolvedAt?.toIso8601String(),
    'resolutionNote': resolutionNote,
    'photoUrls': photoUrls,
    'startedMs': startedMs,
  };
}
