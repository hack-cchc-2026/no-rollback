import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/core/utils/clock.dart';
import 'package:obravision_mobile/data_mock/mock_database.dart';
import 'package:obravision_mobile/data_mock/mock_simulation.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';
import 'package:obravision_mobile/features/inspection/data/inspection_repository.dart';
import 'package:obravision_mobile/features/inspection/models/camera_source.dart';
import 'package:obravision_mobile/features/inspection/models/corrective_action.dart';
import 'package:obravision_mobile/features/inspection/models/evidence.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';
import 'package:obravision_mobile/features/inspection/models/observation.dart';

class MockInspectionRepository implements InspectionRepository {
  MockInspectionRepository(this._db, this._simulation, this._now);

  final MockDatabase _db;
  final MockSimulation _simulation;
  final Clock _now;

  Inspection _require(String id) {
    for (final inspection in _db.data.inspections) {
      if (inspection.id == id) return inspection;
    }
    throw const AppFailure('Inspección no encontrada');
  }

  Future<Inspection> _update(
    String id,
    Inspection Function(Inspection current) change,
  ) async {
    await _simulation.gate();
    final updated = change(_require(id));
    await _db.mutate((data) {
      final index = data.inspections.indexWhere((i) => i.id == id);
      data.inspections[index] = updated;
    });
    return updated;
  }

  @override
  Future<List<Inspection>> list() async {
    await _simulation.gate();
    return [..._db.data.inspections]
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
  }

  @override
  Future<Inspection?> get(String id) async {
    await _simulation.gate();
    for (final inspection in _db.data.inspections) {
      if (inspection.id == id) return inspection;
    }
    return null;
  }

  @override
  Future<Inspection?> findActive() async {
    await _simulation.gate();
    for (final inspection in _db.data.inspections) {
      if (!inspection.isFinished) return inspection;
    }
    return null;
  }

  @override
  Future<Inspection> create(NewInspection draft) async {
    await _simulation.gate();
    if (_db.data.inspections.any((i) => !i.isFinished)) {
      throw const AppFailure('Ya hay una inspección en curso');
    }
    final project = _db.data.projects.firstWhere(
      (p) => p.id == draft.projectId,
      orElse: () => throw const AppFailure('Proyecto no encontrado'),
    );
    final inspection = Inspection(
      id: _db.nextId('INS'),
      name: draft.name,
      projectId: project.id,
      projectName: project.name,
      sector: draft.sector,
      level: draft.level,
      source: draft.source,
      status: InspectionStatus.active,
      startedAt: _now(),
    );
    await _db.mutate((data) => data.inspections.add(inspection));
    return inspection;
  }

  @override
  Future<Inspection> pause(String id) => _update(id, (i) => i.pause(_now()));

  @override
  Future<Inspection> resume(String id) => _update(id, (i) => i.resume(_now()));

  @override
  Future<Inspection> finish(String id) => _update(id, (i) => i.finish(_now()));

  @override
  Future<Inspection> changeSource(String id, CameraSource source) =>
      _update(id, (i) => i.withSource(source));

  @override
  Future<List<Observation>> observations(String inspectionId) async {
    await _simulation.gate();
    return [
      for (final o in _db.data.observations)
        if (o.inspectionId == inspectionId) o,
    ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }

  @override
  Future<Observation> addObservation({
    required String inspectionId,
    required String text,
    String? audioPath,
    Duration? audioDuration,
    bool transcriptSimulated = false,
  }) async {
    await _simulation.gate();
    _require(inspectionId);
    final observation = Observation(
      id: _db.nextId('OBS'),
      inspectionId: inspectionId,
      text: text,
      createdAt: _now(),
      audioPath: audioPath,
      audioDuration: audioDuration,
      transcriptSimulated: transcriptSimulated,
    );
    await _db.mutate((data) => data.observations.add(observation));
    return observation;
  }

  @override
  Future<Observation> retryTranscription(String id) async {
    await _simulation.gate();
    final index = _db.data.observations.indexWhere((o) => o.id == id);
    if (index < 0) throw const AppFailure('Observación no encontrada');
    return _db.data.observations[index];
  }

  @override
  Future<Observation> editObservation(String id, String text) async {
    await _simulation.gate();
    final index = _db.data.observations.indexWhere((o) => o.id == id);
    if (index < 0) throw const AppFailure('Observación no encontrada');
    final updated = _db.data.observations[index].copyWith(text: text);
    await _db.mutate((data) => data.observations[index] = updated);
    return updated;
  }

  @override
  Future<List<Evidence>> evidence(String inspectionId) async {
    await _simulation.gate();
    return [
      for (final e in _db.data.evidence)
        if (e.inspectionId == inspectionId) e,
    ]..sort((a, b) => a.capturedAt.compareTo(b.capturedAt));
  }

  @override
  Future<Evidence> addEvidence({
    required String inspectionId,
    required EvidenceKind kind,
    required String path,
    String? incidentId,
    bool unprotectedFaces = false,
  }) async {
    await _simulation.gate();
    _require(inspectionId);
    final evidence = Evidence(
      id: _db.nextId('EVD'),
      inspectionId: inspectionId,
      kind: kind,
      storage: path.startsWith('assets/')
          ? EvidenceStorage.asset
          : EvidenceStorage.file,
      path: path,
      capturedAt: _now(),
      incidentId: incidentId,
      unprotectedFaces: unprotectedFaces,
    );
    await _db.mutate((data) => data.evidence.add(evidence));
    return evidence;
  }

  @override
  Future<List<CorrectiveAction>> actions(String inspectionId) async {
    await _simulation.gate();
    return [
      for (final a in _db.data.actions)
        if (a.inspectionId == inspectionId) a,
    ];
  }

  @override
  Future<CorrectiveAction> addAction({
    required String inspectionId,
    required String title,
    required String responsible,
    required IncidentSeverity severity,
    String? incidentId,
    DateTime? dueAt,
    bool confirmed = false,
  }) async {
    await _simulation.gate();
    _require(inspectionId);
    final action = CorrectiveAction(
      id: _db.nextId('ACT'),
      inspectionId: inspectionId,
      title: title,
      responsible: responsible,
      severity: severity,
      incidentId: incidentId,
      dueAt: dueAt,
      confirmed: confirmed,
    );
    await _db.mutate((data) => data.actions.add(action));
    return action;
  }

  Future<CorrectiveAction> _updateAction(
    String id,
    CorrectiveAction Function(CorrectiveAction current) change,
  ) async {
    await _simulation.gate();
    final index = _db.data.actions.indexWhere((a) => a.id == id);
    if (index < 0) throw const AppFailure('Acción no encontrada');
    final updated = change(_db.data.actions[index]);
    await _db.mutate((data) => data.actions[index] = updated);
    return updated;
  }

  @override
  Future<CorrectiveAction> confirmAction(String id) =>
      _updateAction(id, (a) => a.copyWith(confirmed: true));

  @override
  Future<CorrectiveAction> setActionCompleted(
    String id, {
    required bool value,
  }) => _updateAction(id, (a) => a.copyWith(completed: value));
}
