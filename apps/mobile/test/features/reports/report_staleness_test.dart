import 'package:flutter_test/flutter_test.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';
import 'package:obravision_mobile/features/inspection/models/recorded_video.dart';
import 'package:obravision_mobile/features/reports/models/report.dart';
import 'package:obravision_mobile/features/reports/models/report_staleness.dart';

Incident _incident(String id, IncidentStatus status, {String? note}) =>
    Incident(
      id: id,
      inspectionId: 'INS-1',
      type: IncidentType.missingHelmet,
      title: 't',
      description: 'd',
      severity: IncidentSeverity.critical,
      status: status,
      source: IncidentSource.vision,
      detectedAt: DateTime(2026, 12, 19),
      location: 'l',
      resolutionNote: note,
    );

Report _report(List<Finding> findings, {bool remote = true}) => Report(
  id: 'R',
  inspectionId: 'INS-1',
  status: ReportStatus.draft,
  summary: 's',
  supervisorNotes: '',
  findings: findings,
  actions: const [],
  generatedAt: DateTime(2026, 12, 19),
  remote: remote ? const RemoteReport(version: 1, title: 't', items: []) : null,
);

void main() {
  group('reportIsOutdated', () {
    test('a report that matches the reviews is up to date', () {
      final report = _report([const Finding(incidentId: 'A')]);
      expect(
        reportIsOutdated(report, [_incident('A', IncidentStatus.inProgress)]),
        isFalse,
      );
    });

    test('an incident confirmed after the report makes it outdated', () {
      final report = _report([const Finding(incidentId: 'A')]);
      expect(
        reportIsOutdated(report, [
          _incident('A', IncidentStatus.inProgress),
          _incident('B', IncidentStatus.inProgress),
        ]),
        isTrue,
      );
    });

    test('an incident dismissed after the report makes it outdated', () {
      final report = _report([const Finding(incidentId: 'A')]);
      expect(
        reportIsOutdated(report, [
          _incident('A', IncidentStatus.resolved, note: dismissedNote),
        ]),
        isTrue,
      );
    });

    test('discarding in the report itself does not outdate it', () {
      final report = _report([
        const Finding(incidentId: 'A', decision: FindingDecision.discarded),
      ]);
      expect(
        reportIsOutdated(report, [
          _incident('A', IncidentStatus.resolved, note: dismissedNote),
        ]),
        isFalse,
      );
    });

    test('a pending incident or a local report never outdates', () {
      expect(
        reportIsOutdated(_report([]), [_incident('A', IncidentStatus.pending)]),
        isFalse,
      );
      expect(
        reportIsOutdated(_report([], remote: false), [
          _incident('A', IncidentStatus.inProgress),
        ]),
        isFalse,
      );
    });
  });

  group('videoStartFor', () {
    test('starts three seconds before the incident', () {
      expect(videoStartFor(90000), const Duration(seconds: 87));
    });

    test('never starts before the beginning', () {
      expect(videoStartFor(1500), Duration.zero);
    });
  });
}
