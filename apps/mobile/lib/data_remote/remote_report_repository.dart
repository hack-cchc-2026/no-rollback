import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/core/network/api_client.dart';
import 'package:obravision_mobile/core/utils/clock.dart';
import 'package:obravision_mobile/data_mock/mock_database.dart';
import 'package:obravision_mobile/data_mock/mock_report_repository.dart';
import 'package:obravision_mobile/features/incidents/data/incident_repository.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';
import 'package:obravision_mobile/features/inspection/data/inspection_repository.dart';
import 'package:obravision_mobile/features/inspection/models/corrective_action.dart';
import 'package:obravision_mobile/features/reports/data/report_repository.dart';
import 'package:obravision_mobile/features/reports/models/report.dart';

/// The draft is written by the API agent. Reviewing the findings, editing the
/// summary and approving have no endpoint yet, so once a draft arrives it is
/// kept in the local database and those steps happen there.
class RemoteReportRepository implements ReportRepository {
  RemoteReportRepository(
    this._api,
    this._db,
    this._local,
    this._incidents,
    this._inspections,
    this._now, {
    this.pollEvery = const Duration(seconds: 2),
    this.giveUpAfter = const Duration(seconds: 120),
    Future<void> Function(Duration)? wait,
  }) : _wait = wait ?? Future<void>.delayed;

  final ApiClient _api;
  final MockDatabase _db;
  final MockReportRepository _local;
  final IncidentRepository _incidents;
  final InspectionRepository _inspections;
  final Clock _now;
  final Duration pollEvery;
  final Duration giveUpAfter;
  final Future<void> Function(Duration) _wait;

  @override
  Future<List<Report>> list() => _local.list();

  @override
  Future<Report?> get(String id) => _local.get(id);

  @override
  Future<Report?> forInspection(String inspectionId) async {
    final saved = await _local.forInspection(inspectionId);
    if (saved != null) return saved;
    final state = await _state(inspectionId);
    final draft = state?['report'];
    if (draft == null) return null;
    return _keep(inspectionId, draft as Map<String, dynamic>);
  }

  @override
  Future<Report> generateDraft(String inspectionId) async {
    final saved = await _local.forInspection(inspectionId);
    if (saved != null) return saved;

    var state = await _api.post('/api/inspections/$inspectionId/report');
    var waited = Duration.zero;
    while (true) {
      final json = state! as Map<String, dynamic>;
      switch (json['generation'] as String) {
        case 'DONE':
          return _keep(inspectionId, json['report'] as Map<String, dynamic>);
        case 'FAILED':
          throw AppFailure(
            (json['error'] as String?) ?? 'No se pudo generar el informe',
            kind: FailureKind.server,
          );
      }
      if (waited >= giveUpAfter) {
        throw const AppFailure(
          'El informe está tardando demasiado. Intenta de nuevo en un momento',
          kind: FailureKind.server,
        );
      }
      await _wait(pollEvery);
      waited += pollEvery;
      state = await _api.get('/api/inspections/$inspectionId/report');
    }
  }

  @override
  Future<Report> save(Report report) => _local.save(report);

  @override
  Future<Report> approve(String id) => _local.approve(id);

  Future<Map<String, dynamic>?> _state(String inspectionId) async {
    try {
      final json = await _api.get('/api/inspections/$inspectionId/report');
      final state = json! as Map<String, dynamic>;
      return state['generation'] == 'DONE' ? state : null;
    } on AppFailure catch (e) {
      if (e.kind == FailureKind.notFound) return null;
      rethrow;
    }
  }

  Future<Report> _keep(String inspectionId, Map<String, dynamic> json) async {
    final incidents = {
      for (final i in await _incidents.list(inspectionId: inspectionId))
        i.id: i,
    };
    final report = reportFromApi(
      json,
      inspectionId: inspectionId,
      generatedAt: _now(),
      incidents: incidents,
      confirmedActions: [
        for (final a in await _inspections.actions(inspectionId))
          if (a.confirmed) a,
      ],
      supervisorNotes: [
        for (final o in await _inspections.observations(inspectionId))
          if (o.text.isNotEmpty) o.text,
      ].join('\n\n'),
    );
    await _db.mutate((data) => data.reports.add(report));
    return report;
  }
}

/// Maps `ReportOut`. Each item with an incident becomes a finding to review;
/// each recommendation becomes a suggested action that stays unconfirmed.
Report reportFromApi(
  Map<String, dynamic> json, {
  required String inspectionId,
  required DateTime generatedAt,
  required Map<String, Incident> incidents,
  required List<CorrectiveAction> confirmedActions,
  required String supervisorNotes,
}) {
  final items = [
    for (final item in json['items'] as List<dynamic>)
      item as Map<String, dynamic>,
  ]..sort((a, b) => (a['position'] as int).compareTo(b['position'] as int));
  final approvedAt = json['approvedAt'] as String?;
  return Report(
    id: json['id'] as String,
    inspectionId: inspectionId,
    status: json['status'] == 'APPROVED'
        ? ReportStatus.approved
        : ReportStatus.draft,
    summary: json['summary'] as String,
    supervisorNotes: supervisorNotes,
    findings: [
      for (final item in items)
        if (item['incidentId'] != null)
          Finding(incidentId: item['incidentId'] as String),
    ],
    actions: [
      ...confirmedActions,
      for (final item in items)
        if ((item['recommendation'] as String?)?.isNotEmpty ?? false)
          CorrectiveAction(
            id: 'ACT-${item['id']}',
            inspectionId: inspectionId,
            title: item['recommendation'] as String,
            responsible: 'Por asignar',
            severity:
                incidents[item['incidentId']]?.severity ??
                IncidentSeverity.warning,
            incidentId: item['incidentId'] as String?,
          ),
    ],
    generatedAt: generatedAt,
    approvedAt: approvedAt == null ? null : DateTime.parse(approvedAt),
    simulated: false,
  );
}
