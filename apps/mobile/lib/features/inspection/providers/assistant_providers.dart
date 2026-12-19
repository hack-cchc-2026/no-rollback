import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obravision_mobile/app/repository_providers.dart';
import 'package:obravision_mobile/features/incidents/data/incident_repository.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';
import 'package:obravision_mobile/features/incidents/providers/incident_providers.dart';
import 'package:obravision_mobile/features/inspection/data/assistant_service.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';
import 'package:obravision_mobile/features/inspection/models/observation.dart';

final observationsProvider = FutureProvider.family<List<Observation>, String>(
  (ref, inspectionId) =>
      ref.watch(inspectionRepositoryProvider).observations(inspectionId),
);

class AssistantActions {
  AssistantActions(this._ref);

  final Ref _ref;

  Future<Observation> saveObservation({
    required String inspectionId,
    required String text,
    String? audioPath,
    Duration? audioDuration,
    bool transcriptSimulated = false,
  }) async {
    final observation = await _ref
        .read(inspectionRepositoryProvider)
        .addObservation(
          inspectionId: inspectionId,
          text: text,
          audioPath: audioPath,
          audioDuration: audioDuration,
          transcriptSimulated: transcriptSimulated,
        );
    _ref.invalidate(observationsProvider(inspectionId));
    return observation;
  }

  Future<AssistantReply> analyze(String text, Inspection inspection) => _ref
      .read(assistantServiceProvider)
      .analyze(text: text, inspection: inspection);

  /// A person confirmed the suggestion: it becomes a manual finding and a
  /// confirmed corrective action that will appear in the report.
  Future<void> confirm(
    AssistantSuggestion suggestion,
    Inspection inspection, {
    required String observationText,
    List<String> evidenceIds = const [],
  }) async {
    final incident = await _ref
        .read(incidentRepositoryProvider)
        .add(
          NewIncident(
            inspectionId: inspection.id,
            type: suggestion.type,
            title: suggestion.title,
            severity: suggestion.severity,
            source: IncidentSource.manual,
            location: inspection.location,
            description: observationText,
            evidenceIds: evidenceIds,
          ),
        );
    await _ref
        .read(inspectionRepositoryProvider)
        .addAction(
          inspectionId: inspection.id,
          title: suggestion.actionTitle,
          responsible: suggestion.responsible,
          severity: suggestion.severity,
          incidentId: incident.id,
          confirmed: true,
        );
    _ref.invalidate(incidentsProvider);
  }
}

final assistantActionsProvider = Provider<AssistantActions>(
  AssistantActions.new,
);
