import 'package:obravision_mobile/features/incidents/models/incident.dart';
import 'package:obravision_mobile/features/reports/models/report.dart';

/// True when the supervisor reviewed incidents after the server wrote the
/// report, so its findings no longer match: an incident confirmed that is not
/// in it, or one dismissed that it still lists.
bool reportIsOutdated(Report report, Iterable<Incident> incidents) {
  if (report.remote == null || report.isApproved) return false;
  final decisions = {for (final f in report.findings) f.incidentId: f.decision};
  for (final incident in incidents) {
    if (!incident.isVision || incident.inspectionId != report.inspectionId) {
      continue;
    }
    final decision = decisions[incident.id];
    final confirmed = !incident.needsReview && !incident.isDismissed;
    if (confirmed && decision == null) return true;
    if (incident.isDismissed &&
        decision != null &&
        decision != FindingDecision.discarded) {
      return true;
    }
  }
  return false;
}
