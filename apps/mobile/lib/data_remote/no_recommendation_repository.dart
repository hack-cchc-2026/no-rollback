import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/features/recommendations/data/recommendation_repository.dart';
import 'package:obravision_mobile/features/recommendations/models/recommendation.dart';

/// With the real backend there are no recommendations until it publishes
/// the endpoints (D-037): nothing is shown instead of example advice.
class NoRecommendationRepository implements RecommendationRepository {
  const NoRecommendationRepository();

  @override
  Future<List<Recommendation>> list({
    RecommendationScope? scope,
    DateTime? periodStart,
  }) async => const [];

  @override
  Future<Recommendation?> get(String id) async => null;

  @override
  Future<Recommendation> update(
    String id, {
    String? text,
    RecommendationStatus? status,
  }) async => throw const AppFailure(
    'Las recomendaciones aún no están disponibles en el servidor',
  );
}
