/// What a supervisor said, as the app understands it.
///
/// These items come from a spoken or typed observation, never from the YOLO
/// detector: they are shown as "manual" and never count as detections.
enum SpokenKind {
  vest('EPP · Chaleco'),
  helmet('EPP · Casco'),
  other('Nota manual');

  const SpokenKind(this.label);

  final String label;
}

class ExtractedObservation {
  const ExtractedObservation({
    required this.kind,
    required this.summary,
    required this.fragment,
    required this.at,
    this.count,
    this.location,
  });

  final SpokenKind kind;

  /// Short line for the card, e.g. "4 sin chaleco".
  final String summary;

  /// The sentence of the transcript it comes from.
  final String fragment;

  /// Moment of the recording where the fragment starts.
  final Duration at;
  final int? count;
  final String? location;
}

class SuggestedAction {
  const SuggestedAction({required this.text, required this.kind});

  final String text;
  final SpokenKind kind;
}

class ObservationInsights {
  const ObservationInsights({
    required this.observations,
    required this.actions,
    required this.simulated,
  });

  const ObservationInsights.empty()
    : observations = const [],
      actions = const [],
      simulated = false;

  final List<ExtractedObservation> observations;
  final List<SuggestedAction> actions;

  /// True when produced by the app's local rules, not by the backend.
  final bool simulated;

  bool get isEmpty => observations.isEmpty;
}
