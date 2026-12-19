enum EvidenceKind { photo, video, audio }

/// `asset` evidence ships with the app (simulated data); `file` lives in the
/// app's documents directory and is stored as a path relative to it;
/// `network` is served by the backend and [Evidence.path] is its URL.
enum EvidenceStorage { asset, file, network }

class Evidence {
  const Evidence({
    required this.id,
    required this.inspectionId,
    required this.kind,
    required this.storage,
    required this.path,
    required this.capturedAt,
    this.incidentId,
    this.unprotectedFaces = false,
    this.uploaded = false,
  });

  factory Evidence.fromJson(Map<String, dynamic> json) => Evidence(
    id: json['id'] as String,
    inspectionId: json['inspectionId'] as String,
    kind: EvidenceKind.values.byName(json['kind'] as String),
    storage: EvidenceStorage.values.byName(json['storage'] as String),
    path: json['path'] as String,
    capturedAt: DateTime.parse(json['capturedAt'] as String),
    incidentId: json['incidentId'] as String?,
    unprotectedFaces: json['unprotectedFaces'] as bool? ?? false,
    uploaded: json['uploaded'] as bool? ?? false,
  );

  final String id;
  final String inspectionId;
  final EvidenceKind kind;
  final EvidenceStorage storage;
  final String path;
  final DateTime capturedAt;
  final String? incidentId;

  /// Local video recorded by the phone cannot hide faces; it must not leave the
  /// device or enter a report until the backend processes it.
  final bool unprotectedFaces;

  /// The server has the photo (it hides faces before saving it).
  final bool uploaded;

  Evidence asUploaded() => Evidence(
    id: id,
    inspectionId: inspectionId,
    kind: kind,
    storage: storage,
    path: path,
    capturedAt: capturedAt,
    incidentId: incidentId,
    unprotectedFaces: unprotectedFaces,
    uploaded: true,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'inspectionId': inspectionId,
    'kind': kind.name,
    'storage': storage.name,
    'path': path,
    'capturedAt': capturedAt.toIso8601String(),
    'incidentId': incidentId,
    'unprotectedFaces': unprotectedFaces,
    'uploaded': uploaded,
  };
}
