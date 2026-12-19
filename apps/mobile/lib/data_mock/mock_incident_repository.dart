import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/core/utils/clock.dart';
import 'package:obravision_mobile/data_mock/mock_database.dart';
import 'package:obravision_mobile/data_mock/mock_simulation.dart';
import 'package:obravision_mobile/features/incidents/data/incident_repository.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';

class MockIncidentRepository implements IncidentRepository {
  MockIncidentRepository(this._db, this._simulation, this._now);

  final MockDatabase _db;
  final MockSimulation _simulation;
  final Clock _now;

  Future<Incident> _update(
    String id,
    Incident Function(Incident current) change,
  ) async {
    await _simulation.gate();
    final index = _db.data.incidents.indexWhere((i) => i.id == id);
    if (index < 0) throw const AppFailure('Incidencia no encontrada');
    final updated = change(_db.data.incidents[index]);
    await _db.mutate((data) => data.incidents[index] = updated);
    return updated;
  }

  @override
  Future<List<Incident>> list({
    String? inspectionId,
    IncidentSeverity? severity,
    IncidentStatus? status,
  }) async {
    await _simulation.gate();
    return [
      for (final incident in _db.data.incidents)
        if ((inspectionId == null || incident.inspectionId == inspectionId) &&
            (severity == null || incident.severity == severity) &&
            (status == null || incident.status == status))
          incident,
    ]..sort((a, b) => b.detectedAt.compareTo(a.detectedAt));
  }

  @override
  Future<Incident?> get(String id) async {
    await _simulation.gate();
    for (final incident in _db.data.incidents) {
      if (incident.id == id) return incident;
    }
    return null;
  }

  @override
  Future<Incident> add(NewIncident draft) async {
    await _simulation.gate();
    if (!_db.data.inspections.any((i) => i.id == draft.inspectionId)) {
      throw const AppFailure('Inspección no encontrada');
    }
    final incident = Incident(
      id: _db.nextId('INC'),
      inspectionId: draft.inspectionId,
      type: draft.type,
      title: draft.title ?? draft.type.defaultTitle,
      description: draft.description,
      severity: draft.severity,
      status: IncidentStatus.pending,
      source: draft.source,
      detectedAt: _now(),
      location: draft.location,
      confidence: draft.confidence,
      evidenceIds: draft.evidenceIds,
    );
    await _db.mutate((data) => data.incidents.add(incident));
    return incident;
  }

  @override
  Future<Incident> setStatus(String id, IncidentStatus status) =>
      _update(id, (i) => i.withStatus(status, _now()));

  @override
  Future<Incident> dismiss(String id) =>
      _update(id, (i) => i.resolve(_now(), note: dismissedNote));

  @override
  Future<Incident> resolve(String id, {String? note}) =>
      _update(id, (i) => i.resolve(_now(), note: note));
}
