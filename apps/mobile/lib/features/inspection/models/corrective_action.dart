import 'package:obravision_mobile/features/incidents/models/incident.dart';

class CorrectiveAction {
  const CorrectiveAction({
    required this.id,
    required this.inspectionId,
    required this.title,
    required this.responsible,
    required this.severity,
    this.incidentId,
    this.dueAt,
    this.confirmed = false,
    this.completed = false,
  });

  factory CorrectiveAction.fromJson(Map<String, dynamic> json) =>
      CorrectiveAction(
        id: json['id'] as String,
        inspectionId: json['inspectionId'] as String,
        title: json['title'] as String,
        responsible: json['responsible'] as String,
        severity: IncidentSeverity.values.byName(json['severity'] as String),
        incidentId: json['incidentId'] as String?,
        dueAt: json['dueAt'] == null
            ? null
            : DateTime.parse(json['dueAt'] as String),
        confirmed: json['confirmed'] as bool? ?? false,
        completed: json['completed'] as bool? ?? false,
      );

  final String id;
  final String inspectionId;
  final String title;
  final String responsible;
  final IncidentSeverity severity;
  final String? incidentId;
  final DateTime? dueAt;

  /// Suggested actions stay unconfirmed until the supervisor accepts them.
  final bool confirmed;
  final bool completed;

  CorrectiveAction copyWith({bool? confirmed, bool? completed}) =>
      CorrectiveAction(
        id: id,
        inspectionId: inspectionId,
        title: title,
        responsible: responsible,
        severity: severity,
        incidentId: incidentId,
        dueAt: dueAt,
        confirmed: confirmed ?? this.confirmed,
        completed: completed ?? this.completed,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'inspectionId': inspectionId,
    'title': title,
    'responsible': responsible,
    'severity': severity.name,
    'incidentId': incidentId,
    'dueAt': dueAt?.toIso8601String(),
    'confirmed': confirmed,
    'completed': completed,
  };
}
