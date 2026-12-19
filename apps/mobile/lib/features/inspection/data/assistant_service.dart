import 'package:obravision_mobile/features/incidents/models/incident.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';

/// A finding and corrective action the assistant proposes. Nothing is created
/// until a person confirms it.
class AssistantSuggestion {
  const AssistantSuggestion({
    required this.type,
    required this.title,
    required this.severity,
    required this.actionTitle,
    required this.responsible,
  });

  final IncidentType type;
  final String title;
  final IncidentSeverity severity;
  final String actionTitle;
  final String responsible;
}

class AssistantReply {
  const AssistantReply({
    required this.summary,
    required this.suggestions,
    this.simulated = false,
  });

  final String summary;
  final List<AssistantSuggestion> suggestions;

  /// True while the reply does not come from a real model.
  final bool simulated;
}

abstract interface class AssistantService {
  Future<AssistantReply> analyze({
    required String text,
    required Inspection inspection,
  });
}
