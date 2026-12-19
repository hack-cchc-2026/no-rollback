import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/core/network/api_client.dart';
import 'package:obravision_mobile/data_mock/mock_database.dart';
import 'package:obravision_mobile/data_mock/mock_inspection_repository.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';
import 'package:obravision_mobile/features/inspection/data/inspection_repository.dart';
import 'package:obravision_mobile/features/inspection/models/camera_source.dart';
import 'package:obravision_mobile/features/inspection/models/corrective_action.dart';
import 'package:obravision_mobile/features/inspection/models/evidence.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';
import 'package:obravision_mobile/features/inspection/models/observation.dart';

/// Who runs the inspection. The backend needs these on creation.
typedef InspectionContext =
    Future<({String kitId, String supervisor, String projectName})> Function(
      String projectId,
    );

/// Inspections come from the API. Observations, evidence and actions have no
/// endpoint yet, so they stay on the phone: every inspection read from the
/// API is mirrored into the local database so those records can attach to it.
class RemoteInspectionRepository implements InspectionRepository {
  RemoteInspectionRepository(this._api, this._db, this._local, this._context);

  final ApiClient _api;
  final MockDatabase _db;
  final MockInspectionRepository _local;
  final InspectionContext _context;

  @override
  Future<List<Inspection>> list() async {
    final json = await _api.get('/api/inspections', query: {'limit': '100'});
    final items = [
      for (final item in json! as List<dynamic>)
        inspectionFromApi(item as Map<String, dynamic>),
    ]..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    for (final inspection in items) {
      await _mirror(inspection);
    }
    return items;
  }

  @override
  Future<Inspection?> get(String id) async {
    try {
      final json = await _api.get('/api/inspections/$id');
      return await _mirror(inspectionFromApi(json! as Map<String, dynamic>));
    } on AppFailure catch (e) {
      if (e.kind == FailureKind.notFound) return null;
      rethrow;
    }
  }

  @override
  Future<Inspection?> findActive() async {
    for (final inspection in await list()) {
      if (!inspection.isFinished) return inspection;
    }
    return null;
  }

  @override
  Future<Inspection> create(NewInspection draft) async {
    final who = await _context(draft.projectId);
    final created = await _api.post(
      '/api/inspections',
      body: {
        'kitId': who.kitId,
        'project': who.projectName,
        'sector': draft.sector,
        'supervisor': who.supervisor,
      },
    );
    final id = (created! as Map<String, dynamic>)['id'] as String;
    final started = await _api.post('/api/inspections/$id/start');
    return _mirror(inspectionFromApi(started! as Map<String, dynamic>));
  }

  @override
  Future<Inspection> finish(String id) async {
    final json = await _api.post('/api/inspections/$id/stop');
    return _mirror(inspectionFromApi(json! as Map<String, dynamic>));
  }

  @override
  Future<Inspection> pause(String id) async => throw const AppFailure(
    'La pausa todavía no está disponible en el servidor',
  );

  @override
  Future<Inspection> resume(String id) => pause(id);

  @override
  Future<Inspection> changeSource(String id, CameraSource source) async {
    final current = await get(id);
    if (current == null) throw const AppFailure('Inspección no encontrada');
    return current.withSource(source);
  }

  Future<Inspection> _mirror(Inspection inspection) async {
    await _db.mutate((data) {
      final index = data.inspections.indexWhere((i) => i.id == inspection.id);
      if (index == -1) {
        data.inspections.add(inspection);
      } else {
        data.inspections[index] = inspection;
      }
    });
    return inspection;
  }

  @override
  Future<List<Observation>> observations(String inspectionId) =>
      _local.observations(inspectionId);

  @override
  Future<Observation> addObservation({
    required String inspectionId,
    required String text,
    String? audioPath,
    Duration? audioDuration,
    bool transcriptSimulated = false,
  }) => _local.addObservation(
    inspectionId: inspectionId,
    text: text,
    audioPath: audioPath,
    audioDuration: audioDuration,
    transcriptSimulated: transcriptSimulated,
  );

  @override
  Future<Observation> editObservation(String id, String text) =>
      _local.editObservation(id, text);

  @override
  Future<List<Evidence>> evidence(String inspectionId) =>
      _local.evidence(inspectionId);

  @override
  Future<Evidence> addEvidence({
    required String inspectionId,
    required EvidenceKind kind,
    required String path,
    String? incidentId,
    bool unprotectedFaces = false,
  }) => _local.addEvidence(
    inspectionId: inspectionId,
    kind: kind,
    path: path,
    incidentId: incidentId,
    unprotectedFaces: unprotectedFaces,
  );

  @override
  Future<List<CorrectiveAction>> actions(String inspectionId) =>
      _local.actions(inspectionId);

  @override
  Future<CorrectiveAction> addAction({
    required String inspectionId,
    required String title,
    required String responsible,
    required IncidentSeverity severity,
    String? incidentId,
    DateTime? dueAt,
    bool confirmed = false,
  }) => _local.addAction(
    inspectionId: inspectionId,
    title: title,
    responsible: responsible,
    severity: severity,
    incidentId: incidentId,
    dueAt: dueAt,
    confirmed: confirmed,
  );

  @override
  Future<CorrectiveAction> confirmAction(String id) => _local.confirmAction(id);

  @override
  Future<CorrectiveAction> setActionCompleted(
    String id, {
    required bool value,
  }) => _local.setActionCompleted(id, value: value);
}

/// Maps `InspectionOut` to the app model. The backend has no inspection name,
/// level or camera source, so the name is built from project and sector.
Inspection inspectionFromApi(Map<String, dynamic> json) {
  final project = json['project'] as String;
  final sector = json['sector'] as String;
  final status = switch (json['status'] as String) {
    'STARTING' ||
    'ACTIVE' ||
    'DEGRADED' ||
    'FINALIZING' => InspectionStatus.active,
    _ => InspectionStatus.finished,
  };
  final startedAt = DateTime.parse(
    (json['startedAt'] ?? json['createdAt']) as String,
  ).toLocal();
  final endedAt = json['endedAt'] as String?;
  return Inspection(
    id: json['id'] as String,
    name: '$project · $sector',
    projectId: project,
    projectName: project,
    sector: sector,
    source: CameraSource.helmet,
    status: status,
    startedAt: startedAt,
    endedAt: endedAt == null ? null : DateTime.parse(endedAt).toLocal(),
  );
}
