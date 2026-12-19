import 'package:obravision_mobile/features/incidents/models/incident.dart';

class NewIncident {
  const NewIncident({
    required this.inspectionId,
    required this.type,
    required this.severity,
    required this.source,
    required this.location,
    this.title,
    this.description = '',
    this.confidence,
    this.evidenceIds = const [],
  });

  final String inspectionId;
  final IncidentType type;
  final IncidentSeverity severity;
  final IncidentSource source;
  final String location;
  final String? title;
  final String description;
  final double? confidence;
  final List<String> evidenceIds;
}

abstract interface class IncidentRepository {
  /// Newest first. Filters are optional and combine with AND.
  Future<List<Incident>> list({
    String? inspectionId,
    IncidentSeverity? severity,
    IncidentStatus? status,
  });
  Future<Incident?> get(String id);
  Future<Incident> add(NewIncident incident);
  Future<Incident> setStatus(String id, IncidentStatus status);
  Future<Incident> resolve(String id, {String? note});

  /// Review decision for a vision incident: it was not a real lack.
  Future<Incident> dismiss(String id);
}
