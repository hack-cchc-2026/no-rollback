import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obravision_mobile/app/repository_providers.dart';
import 'package:obravision_mobile/features/recommendations/models/recommendation.dart';

typedef RecommendationQuery = ({
  RecommendationScope scope,
  DateTime periodStart,
});

final recommendationsProvider =
    FutureProvider.family<List<Recommendation>, RecommendationQuery>(
      (ref, query) => ref
          .watch(recommendationRepositoryProvider)
          .list(scope: query.scope, periodStart: query.periodStart),
    );

final recommendationProvider = FutureProvider.family<Recommendation?, String>(
  (ref, id) => ref.watch(recommendationRepositoryProvider).get(id),
);

/// Edit, validate or discard. Reloads every list and the detail afterwards.
Future<Recommendation> updateRecommendation(
  WidgetRef ref,
  String id, {
  String? text,
  RecommendationStatus? status,
}) async {
  final updated = await ref
      .read(recommendationRepositoryProvider)
      .update(id, text: text, status: status);
  ref
    ..invalidate(recommendationProvider(id))
    ..invalidate(recommendationsProvider);
  return updated;
}

/// The recommendation that cites a pattern, if there is one.
final recommendationForPatternProvider =
    FutureProvider.family<Recommendation?, String>((ref, patternId) async {
      final all = await ref.watch(recommendationRepositoryProvider).list();
      return all
          .where(
            (r) =>
                r.sourcesOf(SourceKind.pattern).any((s) => s.id == patternId),
          )
          .firstOrNull;
    });
