import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obravision_mobile/app/repository_providers.dart';
import 'package:obravision_mobile/features/reports/models/report.dart';

final reportsProvider = FutureProvider<List<Report>>(
  (ref) => ref.watch(reportRepositoryProvider).list(),
);

final reportOfInspectionProvider = FutureProvider.family<Report?, String>(
  (ref, inspectionId) =>
      ref.watch(reportRepositoryProvider).forInspection(inspectionId),
);

class ReportActions {
  ReportActions(this._ref);

  final Ref _ref;

  Future<Report> generateDraft(String inspectionId) async {
    final report = await _ref
        .read(reportRepositoryProvider)
        .generateDraft(inspectionId);
    _ref
      ..invalidate(reportsProvider)
      ..invalidate(reportOfInspectionProvider(inspectionId));
    return report;
  }
}

final reportActionsProvider = Provider<ReportActions>(ReportActions.new);
