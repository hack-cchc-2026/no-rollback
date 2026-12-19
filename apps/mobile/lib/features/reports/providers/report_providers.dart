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

  Future<Report> regenerate(String inspectionId) async {
    final report = await _ref
        .read(reportRepositoryProvider)
        .regenerate(inspectionId);
    _ref
      ..invalidate(reportsProvider)
      ..invalidate(reportOfInspectionProvider(inspectionId));
    return report;
  }

  Future<Report> save(Report report) async {
    final saved = await _ref.read(reportRepositoryProvider).save(report);
    _refresh(saved);
    return saved;
  }

  Future<Report> approve(Report report) async {
    final approved = await _ref
        .read(reportRepositoryProvider)
        .approve(report.id);
    _refresh(approved);
    return approved;
  }

  void _refresh(Report report) {
    _ref
      ..invalidate(reportsProvider)
      ..invalidate(reportOfInspectionProvider(report.inspectionId));
  }
}

final reportActionsProvider = Provider<ReportActions>(ReportActions.new);
