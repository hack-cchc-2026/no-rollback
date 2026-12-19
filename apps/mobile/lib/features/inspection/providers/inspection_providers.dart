import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obravision_mobile/app/repository_providers.dart';
import 'package:obravision_mobile/features/inspection/models/evidence.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';

final inspectionsProvider = FutureProvider<List<Inspection>>(
  (ref) => ref.watch(inspectionRepositoryProvider).list(),
);

final inspectionProvider = FutureProvider.family<Inspection?, String>(
  (ref, id) => ref.watch(inspectionRepositoryProvider).get(id),
);

final inspectionEvidenceProvider =
    FutureProvider.family<List<Evidence>, String>(
      (ref, inspectionId) =>
          ref.watch(inspectionRepositoryProvider).evidence(inspectionId),
    );
