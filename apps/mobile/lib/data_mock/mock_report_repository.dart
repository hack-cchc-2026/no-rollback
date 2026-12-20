import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/core/utils/clock.dart';
import 'package:obravision_mobile/data_mock/mock_database.dart';
import 'package:obravision_mobile/data_mock/mock_simulation.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';
import 'package:obravision_mobile/features/reports/data/report_repository.dart';
import 'package:obravision_mobile/features/reports/models/report.dart';

class MockReportRepository implements ReportRepository {
  MockReportRepository(
    this._db,
    this._simulation,
    this._now, {
    this.processingTime = const Duration(seconds: 2),
  });

  final MockDatabase _db;
  final MockSimulation _simulation;
  final Clock _now;

  /// How long the simulated AI takes to "write" the draft.
  final Duration processingTime;

  @override
  Future<List<Report>> list() async {
    await _simulation.gate();
    return [..._db.data.reports]
      ..sort((a, b) => b.generatedAt.compareTo(a.generatedAt));
  }

  @override
  Future<Report?> get(String id) async {
    await _simulation.gate();
    for (final report in _db.data.reports) {
      if (report.id == id) return report;
    }
    return null;
  }

  @override
  Future<Report?> forInspection(String inspectionId) async {
    await _simulation.gate();
    for (final report in _db.data.reports) {
      if (report.inspectionId == inspectionId) return report;
    }
    return null;
  }

  @override
  Future<Report> regenerate(String inspectionId) async {
    await _db.mutate(
      (data) => data.reports.removeWhere((r) => r.inspectionId == inspectionId),
    );
    return generateDraft(inspectionId);
  }

  @override
  Future<Report> generateDraft(String inspectionId) async {
    await _simulation.gate();
    for (final report in _db.data.reports) {
      if (report.inspectionId == inspectionId) return report;
    }
    final inspection = _db.data.inspections.firstWhere(
      (i) => i.id == inspectionId,
      orElse: () => throw const AppFailure('Inspección no encontrada'),
    );
    if (inspection.status != InspectionStatus.finished) {
      throw const AppFailure(
        'Finaliza la inspección antes de generar el informe',
      );
    }
    if (processingTime > Duration.zero) {
      await Future<void>.delayed(processingTime);
    }

    final incidents = [
      for (final i in _db.data.incidents)
        if (i.inspectionId == inspectionId) i,
    ]..sort((a, b) => a.detectedAt.compareTo(b.detectedAt));
    final observations = [
      for (final o in _db.data.observations)
        if (o.inspectionId == inspectionId) o,
    ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final actions = [
      for (final a in _db.data.actions)
        if (a.inspectionId == inspectionId && a.confirmed) a,
    ];

    final report = Report(
      id: 'REP-${inspectionId.substring(4)}',
      inspectionId: inspectionId,
      status: ReportStatus.draft,
      summary: _summary(inspection, incidents),
      supervisorNotes: observations.map((o) => o.text).join('\n\n'),
      findings: [for (final i in incidents) Finding(incidentId: i.id)],
      actions: actions,
      generatedAt: _now(),
    );
    await _db.mutate((data) => data.reports.add(report));
    return report;
  }

  String _summary(Inspection inspection, List<Incident> incidents) {
    final place = inspection.location;
    if (incidents.isEmpty) {
      return 'Recorrido en $place sin hallazgos de seguridad.';
    }
    final critical = incidents
        .where((i) => i.severity == IncidentSeverity.critical)
        .length;
    final warnings = incidents.length - critical;
    final parts = [
      if (critical > 0) '$critical ${critical == 1 ? 'crítico' : 'críticos'}',
      if (warnings > 0)
        '$warnings ${warnings == 1 ? 'advertencia' : 'advertencias'}',
    ].join(' y ');
    final total = incidents.length;
    return 'Recorrido en $place. Se detectaron $total '
        '${total == 1 ? 'hallazgo' : 'hallazgos'} de seguridad ($parts) '
        'que requieren revisión.';
  }

  @override
  Future<Report> save(Report report) async {
    await _simulation.gate();
    final index = _db.data.reports.indexWhere((r) => r.id == report.id);
    if (index < 0) throw const AppFailure('Informe no encontrado');
    if (_db.data.reports[index].isApproved) {
      throw const AppFailure('El informe ya fue aprobado y no se puede editar');
    }
    await _db.mutate((data) => data.reports[index] = report);
    return report;
  }

  @override
  Future<Report> approve(String id) async {
    await _simulation.gate();
    final index = _db.data.reports.indexWhere((r) => r.id == id);
    if (index < 0) throw const AppFailure('Informe no encontrado');
    final current = _db.data.reports[index];
    if (current.isApproved) return current;
    if (current.findings.any((f) => f.decision == FindingDecision.pending)) {
      throw const AppFailure(
        'Confirma o descarta todos los hallazgos antes de aprobar',
      );
    }
    final approved = current.copyWith(
      status: ReportStatus.approved,
      approvedAt: _now(),
    );
    await _db.mutate((data) => data.reports[index] = approved);
    return approved;
  }
}
