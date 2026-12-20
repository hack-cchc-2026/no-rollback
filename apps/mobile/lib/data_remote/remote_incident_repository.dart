import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/core/network/api_client.dart';
import 'package:obravision_mobile/data_mock/mock_database.dart';
import 'package:obravision_mobile/data_mock/mock_incident_repository.dart';
import 'package:obravision_mobile/features/incidents/data/incident_repository.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';
import 'package:obravision_mobile/features/inspection/data/inspection_repository.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';

/// Vision incidents come from the API and only their human review is written
/// back (`PENDING`, `CONFIRMED`, `DISMISSED`). Resolution, corrective actions
/// and manual findings have no endpoint, so they live in the local database,
/// where every API incident is mirrored.
class RemoteIncidentRepository implements IncidentRepository {
  RemoteIncidentRepository(this._api, this._db, this._local, this._inspections);

  /// The global alerts list reads this many of the newest inspections.
  static const recentInspections = 10;

  final ApiClient _api;
  final MockDatabase _db;
  final MockIncidentRepository _local;
  final InspectionRepository _inspections;

  @override
  Future<List<Incident>> list({
    String? inspectionId,
    IncidentSeverity? severity,
    IncidentStatus? status,
  }) async {
    final Iterable<Inspection> scope;
    if (inspectionId != null) {
      final inspection = await _inspections.get(inspectionId);
      scope = [?inspection];
    } else {
      scope = (await _inspections.list()).take(recentInspections);
    }
    await Future.wait([for (final i in scope) _refresh(i)]);
    return _local.list(
      inspectionId: inspectionId,
      severity: severity,
      status: status,
    );
  }

  @override
  Future<Incident?> get(String id) => _local.get(id);

  @override
  Future<Incident> add(NewIncident incident) => _local.add(incident);

  @override
  Future<Incident> setStatus(String id, IncidentStatus status) async {
    if (status == IncidentStatus.resolved) return resolve(id);
    final current = await _requireVision(id);
    if (current == null) return _local.setStatus(id, status);
    final review = status == IncidentStatus.pending ? 'PENDING' : 'CONFIRMED';
    await _review(id, review);
    return _local.setStatus(id, status);
  }

  @override
  Future<Incident> resolve(String id, {String? note}) async {
    final current = await _requireVision(id);
    if (current != null && current.status == IncidentStatus.pending) {
      await _review(id, 'CONFIRMED');
    }
    return _local.resolve(id, note: note);
  }

  @override
  Future<Incident> dismiss(String id) async {
    final current = await _requireVision(id);
    if (current != null) await _review(id, 'DISMISSED');
    return _local.dismiss(id);
  }

  /// The mirrored incident when it came from vision, null when it is manual.
  Future<Incident?> _requireVision(String id) async {
    final incident = await _local.get(id);
    if (incident == null) throw const AppFailure('Incidencia no encontrada');
    return incident.isVision ? incident : null;
  }

  Future<void> _review(String id, String reviewStatus) async {
    await _api.patch(
      '/api/incidents/$id',
      body: {'reviewStatus': reviewStatus},
    );
  }

  Future<void> _refresh(Inspection inspection) async {
    final json = await _api.get('/api/inspections/${inspection.id}/incidents');
    final remote = [
      for (final item in json! as List<dynamic>)
        incidentFromApi(item as Map<String, dynamic>, inspection),
    ];
    await _db.mutate((data) {
      for (final incoming in remote) {
        final index = data.incidents.indexWhere((i) => i.id == incoming.id);
        if (index == -1) {
          data.incidents.add(incoming);
        } else {
          data.incidents[index] = mergeIncident(
            local: data.incidents[index],
            remote: incoming,
          );
        }
      }
    });
  }
}

/// Keeps what only the phone knows (resolution, action, evidence) and takes
/// the review state from the server. A confirmed incident the supervisor
/// already resolved stays resolved.
Incident mergeIncident({required Incident local, required Incident remote}) {
  final keepResolved =
      local.status == IncidentStatus.resolved &&
      remote.status == IncidentStatus.inProgress;
  final base = keepResolved ? local : remote;
  return Incident(
    id: remote.id,
    inspectionId: remote.inspectionId,
    type: remote.type,
    title: remote.title,
    description: remote.description,
    severity: remote.severity,
    status: base.status,
    source: remote.source,
    detectedAt: remote.detectedAt,
    location: remote.location,
    confidence: remote.confidence,
    evidenceIds: local.evidenceIds,
    correctiveAction: local.correctiveAction,
    resolvedAt: base.resolvedAt,
    resolutionNote: base.resolutionNote,
    photoUrls: remote.photoUrls,
    startedMs: remote.startedMs,
  );
}

/// Maps `IncidentOut`. The backend gives milliseconds since the inspection
/// began, so the time is rebuilt from the inspection start. Severity is the
/// app's rule: no helmet is critical, no vest is a warning.
Incident incidentFromApi(Map<String, dynamic> json, Inspection inspection) {
  final type = switch (json['type'] as String) {
    'POSSIBLE_MISSING_HELMET' => IncidentType.missingHelmet,
    'POSSIBLE_MISSING_VEST' => IncidentType.missingVest,
    'POSSIBLE_MISSING_HELMET_AND_VEST' => IncidentType.missingHelmetAndVest,
    _ => IncidentType.other,
  };
  final review = json['reviewStatus'] as String;
  final reviewedAt = json['reviewedAt'] as String?;
  final dismissed = review == 'DISMISSED';
  return Incident(
    id: json['id'] as String,
    inspectionId: json['inspectionId'] as String,
    type: type,
    title: (json['typeName'] as String?) ?? type.defaultTitle,
    description: 'Detectado por visión artificial. Requiere revisión humana.',
    severity: type == IncidentType.missingVest
        ? IncidentSeverity.warning
        : IncidentSeverity.critical,
    status: switch (review) {
      'CONFIRMED' => IncidentStatus.inProgress,
      'DISMISSED' => IncidentStatus.resolved,
      _ => IncidentStatus.pending,
    },
    source: IncidentSource.vision,
    detectedAt: inspection.startedAt.add(
      Duration(milliseconds: json['startedMs'] as int),
    ),
    location: inspection.location,
    confidence: (json['confidence'] as num).toDouble(),
    resolvedAt: dismissed && reviewedAt != null
        ? DateTime.parse(reviewedAt).toLocal()
        : null,
    resolutionNote: dismissed ? dismissedNote : null,
    photoUrls: [
      for (final url in json['photoUrls'] as List<dynamic>? ?? const [])
        url as String,
    ],
    startedMs: json['startedMs'] as int,
  );
}
