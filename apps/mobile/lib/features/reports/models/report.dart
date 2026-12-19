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
  };
}
