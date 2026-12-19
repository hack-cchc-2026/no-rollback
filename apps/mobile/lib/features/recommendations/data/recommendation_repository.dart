import 'package:obravision_mobile/features/recommendations/models/recommendation.dart';

/// Recommendations written by the backend. Editing, validating and
/// discarding are the only changes the app makes.
abstract interface class RecommendationRepository {
  /// Of one scope that starts on [periodStart], newest first.
  Future<List<Recommendation>> list({
    RecommendationScope? scope,
    DateTime? periodStart,
  });

  Future<Recommendation?> get(String id);

  /// Changing the text marks it as written by a person.
  Future<Recommendation> update(
    String id, {
    String? text,
    RecommendationStatus? status,
  });
}
