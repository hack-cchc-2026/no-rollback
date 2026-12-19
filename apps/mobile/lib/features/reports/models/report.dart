import 'package:obravision_mobile/features/inspection/models/corrective_action.dart';

enum ReportStatus { draft, approved }

enum FindingDecision { pending, confirmed, discarded }

class Finding {
  const Finding({
    required this.incidentId,
    this.decision = FindingDecision.pending,
  });

  factory Finding.fromJson(Map<String, dynamic> json) => Finding(
    incidentId: json['incidentId'] as String,
    decision: FindingDecision.values.byName(json['decision'] as String),
  );

  final String incidentId;
  final FindingDecision decision;

  Finding withDecision(FindingDecision value) =>
      Finding(incidentId: incidentId, decision: value);

  Map<String, dynamic> toJson() => {
    'incidentId': incidentId,
    'decision': decision.name,
  };
}

/// One finding as the server holds it. The phone keeps these to send the
/// whole list back when the report is corrected.
class RemoteReportItem {
  const RemoteReportItem({
    required this.id,
    required this.description,
    this.incidentId,
    this.recommendation,
  });

  factory RemoteReportItem.fromJson(Map<String, dynamic> json) =>
      RemoteReportItem(
        id: json['id'] as String,
        description: json['description'] as String,
        incidentId: json['incidentId'] as String?,
        recommendation: json['recommendation'] as String?,
      );

  final String id;
  final String description;
  final String? incidentId;
  final String? recommendation;

  Map<String, dynamic> toJson() => {
    'id': id,
    'description': description,
    'incidentId': incidentId,
    'recommendation': recommendation,
  };
}

/// What the server knows about a report it wrote: the version it expects back
/// and its findings.
class RemoteReport {
  const RemoteReport({
    required this.version,
    required this.title,
    required this.items,
  });

  factory RemoteReport.fromJson(Map<String, dynamic> json) => RemoteReport(
    version: json['version'] as int,
    title: json['title'] as String,
    items: [
      for (final item in json['items'] as List<dynamic>)
        RemoteReportItem.fromJson(item as Map<String, dynamic>),
    ],
  );

  final int version;
  final String title;
  final List<RemoteReportItem> items;

  Map<String, dynamic> toJson() => {
    'version': version,
    'title': title,
    'items': [for (final i in items) i.toJson()],
  };
}

/// AI-generated draft that a person edits and approves. Generation is
/// simulated until the report agent exists in the backend.
class Report {
  const Report({
    required this.id,
    required this.inspectionId,
    required this.status,
    required this.summary,
    required this.supervisorNotes,
    required this.findings,
    required this.actions,
    required this.generatedAt,
    this.approvedAt,
    this.simulated = true,
    this.remote,
  });

  factory Report.fromJson(Map<String, dynamic> json) => Report(
    id: json['id'] as String,
    inspectionId: json['inspectionId'] as String,
    status: ReportStatus.values.byName(json['status'] as String),
    summary: json['summary'] as String,
    supervisorNotes: json['supervisorNotes'] as String,
    findings: (json['findings'] as List<dynamic>)
        .map((f) => Finding.fromJson(f as Map<String, dynamic>))
        .toList(),
    actions: (json['actions'] as List<dynamic>)
        .map((a) => CorrectiveAction.fromJson(a as Map<String, dynamic>))
        .toList(),
    generatedAt: DateTime.parse(json['generatedAt'] as String),
    approvedAt: json['approvedAt'] == null
        ? null
        : DateTime.parse(json['approvedAt'] as String),
    simulated: json['simulated'] as bool? ?? true,
    remote: json['remote'] == null
        ? null
        : RemoteReport.fromJson(json['remote'] as Map<String, dynamic>),
  );

  final String id;
  final String inspectionId;
  final ReportStatus status;
  final String summary;
  final String supervisorNotes;
  final List<Finding> findings;
  final List<CorrectiveAction> actions;
  final DateTime generatedAt;
  final DateTime? approvedAt;
  final bool simulated;

  /// Present when the API wrote this report.
  final RemoteReport? remote;

  bool get isApproved => status == ReportStatus.approved;

  /// Findings that count in the figures: everything not discarded.
  List<Finding> get activeFindings => [
    for (final f in findings)
      if (f.decision != FindingDecision.discarded) f,
  ];

  Report copyWith({
    String? summary,
    String? supervisorNotes,
    List<Finding>? findings,
    List<CorrectiveAction>? actions,
    ReportStatus? status,
    DateTime? approvedAt,
    bool? simulated,
    RemoteReport? remote,
  }) {
    return Report(
      id: id,
      inspectionId: inspectionId,
      status: status ?? this.status,
      summary: summary ?? this.summary,
      supervisorNotes: supervisorNotes ?? this.supervisorNotes,
      findings: findings ?? this.findings,
      actions: actions ?? this.actions,
      generatedAt: generatedAt,
      approvedAt: approvedAt ?? this.approvedAt,
      simulated: simulated ?? this.simulated,
      remote: remote ?? this.remote,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'inspectionId': inspectionId,
    'status': status.name,
    'summary': summary,
    'supervisorNotes': supervisorNotes,
    'findings': findings.map((f) => f.toJson()).toList(),
    'actions': actions.map((a) => a.toJson()).toList(),
    'generatedAt': generatedAt.toIso8601String(),
    'approvedAt': approvedAt?.toIso8601String(),
    'simulated': simulated,
    'remote': remote?.toJson(),
  };
}
