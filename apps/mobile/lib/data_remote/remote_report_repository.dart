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
    // A report the server already has is opened, never generated again.
    final saved = await forInspection(inspectionId);
    if (saved != null) return saved;
    return _generate(inspectionId);
  }

  @override
  Future<Report> regenerate(String inspectionId) async {
    await _db.mutate(
      (data) => data.reports.removeWhere((r) => r.inspectionId == inspectionId),
    );
    return _generate(inspectionId);
  }

  Future<Report> _generate(String inspectionId) async {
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

  static const _changed =
      'El informe cambió en el servidor. Ábrelo de nuevo para ver la '
      'última versión';

  @override
  Future<Report> save(Report report) async {
    if (report.remote == null) return _local.save(report);
    if (report.isApproved) return _local.save(report);
    return _sync(report);
  }

  @override
  Future<Report> approve(String id) async {
    final current = await _local.get(id);
    if (current == null) throw const AppFailure('Informe no encontrado');
    if (current.remote == null || current.isApproved) {
      return _local.approve(id);
    }
    if (current.findings.any((f) => f.decision == FindingDecision.pending)) {
      throw const AppFailure(
        'Confirma o descarta todos los hallazgos antes de aprobar',
      );
    }
    // Sending the corrections first leaves the server with the reviews and
    // the version it will check.
    final saved = await _sync(current);
    final json = await _api.post(
      '/api/inspections/${saved.inspectionId}/report/approve',
      body: {'version': saved.remote!.version},
      conflictMessage:
          'El servidor no aprobó el informe: revisa que no queden '
          'hallazgos sin revisar y que tengan gravedad',
    );
    final report = _applyState(saved, json! as Map<String, dynamic>);
    await _local.save(report);
    return report;
  }

  /// Sends the reviews of each finding, then the corrected report.
  Future<Report> _sync(Report report) async {
    final incidents = {
      for (final i in await _incidents.list(inspectionId: report.inspectionId))
        i.id: i,
    };
    for (final finding in report.findings) {
      final incident = incidents[finding.incidentId];
      if (incident == null || !incident.isVision) continue;
      final wanted = switch (finding.decision) {
        FindingDecision.pending => 'PENDING',
        FindingDecision.confirmed => 'CONFIRMED',
        FindingDecision.discarded => 'DISMISSED',
      };
      if (_review(incident) == wanted) continue;
      await _api.patch(
        '/api/incidents/${incident.id}',
        body: {'reviewStatus': wanted},
      );
      await _mirrorReview(incident, finding.decision);
    }
    final json = await _api.put(
      '/api/inspections/${report.inspectionId}/report',
      body: reportBody(report, incidents),
      conflictMessage: _changed,
    );
    final saved = _applyState(report, json! as Map<String, dynamic>);
    await _local.save(saved);
    return saved;
  }

  String _review(Incident incident) => switch (incident.status) {
    IncidentStatus.pending => 'PENDING',
    IncidentStatus.resolved when incident.resolutionNote == dismissedNote =>
      'DISMISSED',
    _ => 'CONFIRMED',
  };

  Future<void> _mirrorReview(Incident incident, FindingDecision decision) =>
      _db.mutate((data) {
        final index = data.incidents.indexWhere((i) => i.id == incident.id);
        if (index < 0) return;
        final current = data.incidents[index];
        data.incidents[index] = switch (decision) {
          FindingDecision.pending => current.withReview(IncidentStatus.pending),
          FindingDecision.confirmed => current.withReview(
            IncidentStatus.inProgress,
          ),
          FindingDecision.discarded => current.withReview(
            IncidentStatus.resolved,
            note: dismissedNote,
            at: _now(),
          ),
        };
      });

  /// Keeps the phone's decisions and takes the server's version and status.
  Report _applyState(Report local, Map<String, dynamic> state) {
    final json = state['report'] as Map<String, dynamic>;
    final approvedAt = json['approvedAt'] as String?;
    return local.copyWith(
      status: json['status'] == 'APPROVED'
          ? ReportStatus.approved
          : ReportStatus.draft,
      approvedAt: approvedAt == null ? null : DateTime.parse(approvedAt),
      remote: RemoteReport.fromJson(json),
    );
  }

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
    );
    await _db.mutate((data) => data.reports.add(report));
    return report;
  }
}

/// Body of `PUT /report`: the full list of findings, in order. Discarded
/// findings are left out, so the server drops them. Severity follows the
/// app's rule (no helmet is critical, no vest a warning).
Map<String, dynamic> reportBody(
  Report report,
  Map<String, Incident> incidents,
) {
  final remote = report.remote!;
  final notes = report.supervisorNotes.trim();
  return {
    'version': remote.version,
    'title': remote.title,
    'summary': report.summary,
    'supervisorNotes': notes.isEmpty ? null : notes,
    'items': [
      for (final item in remote.items)
        if (!_discarded(report, item))
          {
            'id': item.id,
            'description': item.description,
            'recommendation': _recommendation(report, item),
            'severity':
                incidents[item.incidentId]?.severity ==
                    IncidentSeverity.critical
                ? 'CRITICAL'
                : 'WARNING',
          },
    ],
  };
}

bool _discarded(Report report, RemoteReportItem item) => report.findings.any(
  (f) =>
      f.incidentId == item.incidentId &&
      f.decision == FindingDecision.discarded,
);

String? _recommendation(Report report, RemoteReportItem item) {
  for (final action in report.actions) {
    if (action.id == 'ACT-${item.id}') return action.title;
  }
  return null;
}

/// Maps `ReportOut`. Each item with an incident becomes a finding to review;
/// each recommendation becomes a suggested action that stays unconfirmed.
Report reportFromApi(
  Map<String, dynamic> json, {
  required String inspectionId,
  required DateTime generatedAt,
  required Map<String, Incident> incidents,
  required List<CorrectiveAction> confirmedActions,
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
    // Observations already arrive as findings; this is only what the
    // supervisor writes in the report.
    supervisorNotes: (json['supervisorNotes'] as String?) ?? '',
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
    remote: RemoteReport.fromJson(json),
  );
}
