import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obravision_mobile/data_mock/mock_observation_insights_service.dart';
import 'package:obravision_mobile/features/inspection/models/observation.dart';
import 'package:obravision_mobile/features/inspection/providers/assistant_providers.dart';
import 'package:obravision_mobile/features/inspection/providers/inspection_providers.dart';
import 'package:obravision_mobile/app/repository_providers.dart';
import 'package:obravision_mobile/features/recommendations/models/recommendation.dart';
import 'package:obravision_mobile/features/recordings/data/observation_insights_service.dart';
import 'package:obravision_mobile/features/recordings/models/observation_insights.dart';
import 'package:obravision_mobile/features/recordings/models/recording.dart';

/// Local rules until the backend offers extraction (see D-041).
final observationInsightsServiceProvider = Provider<ObservationInsightsService>(
  (ref) => const RuleBasedInsightsService(),
);

/// Whether the audio file is on this phone. Tests replace it.
final audioFileExistsProvider = Provider<bool Function(String path)>(
  (ref) =>
      (path) => File(path).existsSync(),
);

/// Voice observations of every inspection, newest first.
final recordingsProvider = FutureProvider<List<Recording>>((ref) async {
  final inspections = await ref.watch(inspectionsProvider.future);
  final lists = await Future.wait([
    for (final i in inspections) ref.watch(observationsProvider(i.id).future),
  ]);
  final byId = {for (final i in inspections) i.id: i};
  return [
    for (final list in lists)
      for (final o in list)
        if (o.audioPath != null)
          Recording(observation: o, inspection: byId[o.inspectionId]!),
  ]..sort((a, b) => b.at.compareTo(a.at));
});

final recordingProvider = FutureProvider.family<Recording?, String>((
  ref,
  id,
) async {
  final all = await ref.watch(recordingsProvider.future);
  return all.where((r) => r.id == id).firstOrNull;
});

typedef InsightsQuery = ({String transcript, Duration? length});

final insightsProvider =
    FutureProvider.family<ObservationInsights, InsightsQuery>(
      (ref, query) => ref
          .watch(observationInsightsServiceProvider)
          .analyze(query.transcript, audioLength: query.length),
    );

/// The recommendation that cites this transcript, if there is one.
final recommendationForRecordingProvider =
    FutureProvider.family<Recommendation?, String>((ref, id) async {
      final all = await ref.watch(recommendationRepositoryProvider).list();
      return all
          .where(
            (r) => r
                .sourcesOf(SourceKind.transcriptFragment)
                .any((s) => s.id == id),
          )
          .firstOrNull;
    });

/// Reads a note again before it is edited: the server may have added the
/// transcription since it was loaded, and saving replaces the whole text.
Future<String> freshNoteText(WidgetRef ref, Observation note) async {
  ref.invalidate(observationsProvider(note.inspectionId));
  final all = await ref.read(observationsProvider(note.inspectionId).future);
  return all.where((o) => o.id == note.id).firstOrNull?.text ?? note.text;
}

/// Saves a corrected transcript and refreshes every list that shows it.
Future<void> saveTranscript(WidgetRef ref, String id, String text) async {
  await ref.read(inspectionRepositoryProvider).editObservation(id, text);
  ref
    ..invalidate(recordingsProvider)
    ..invalidate(observationsProvider);
}
