import 'package:obravision_mobile/features/recordings/models/observation_insights.dart';

/// Extracts findings and suggested actions from a transcript.
///
/// The real implementation lives in the backend (a language model reads the
/// transcript). The app only sends text and shows what comes back; it never
/// calls an AI provider or holds its keys.
abstract interface class ObservationInsightsService {
  /// [audioLength] spreads the fragments over the recording.
  Future<ObservationInsights> analyze(
    String transcript, {
    Duration? audioLength,
  });
}
