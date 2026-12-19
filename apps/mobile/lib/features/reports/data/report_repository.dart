import 'package:obravision_mobile/features/reports/models/report.dart';

abstract interface class ReportRepository {
  /// Newest first.
  Future<List<Report>> list();
  Future<Report?> get(String id);
  Future<Report?> forInspection(String inspectionId);

  /// Builds the (simulated) AI draft for a finished inspection. Returns the
  /// existing report when one was already generated.
  Future<Report> generateDraft(String inspectionId);

  /// Saves edits to a draft. Fails once the report is approved.
  Future<Report> save(Report report);

  /// Approves a draft. Fails while any finding is still pending review.
  Future<Report> approve(String id);
}
