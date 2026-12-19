import 'package:flutter_test/flutter_test.dart';
import 'package:obravision_mobile/data_mock/mock_data.dart';
import 'package:obravision_mobile/data_mock/mock_seed.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';
import 'package:obravision_mobile/features/reports/models/report.dart';

void main() {
  final now = DateTime(2026, 12, 18, 11, 0);
  late MockData data;

  setUp(() => data = MockSeed.build(now));

  test('all identifiers are unique and stable across builds', () {
    final again = MockSeed.build(now);
    expect(
      data.inspections.map((i) => i.id),
      again.inspections.map((i) => i.id),
    );
    final ids = [
      ...data.inspections.map((e) => e.id),
      ...data.incidents.map((e) => e.id),
      ...data.evidence.map((e) => e.id),
      ...data.observations.map((e) => e.id),
      ...data.actions.map((e) => e.id),
      ...data.reports.map((e) => e.id),
    ];
    expect(ids.toSet().length, ids.length);
  });

  test('every reference points to an existing entity', () {
    final inspectionIds = data.inspections.map((e) => e.id).toSet();
    final incidentIds = data.incidents.map((e) => e.id).toSet();
    final evidenceIds = data.evidence.map((e) => e.id).toSet();
    final actionIds = data.actions.map((e) => e.id).toSet();

    for (final incident in data.incidents) {
      expect(inspectionIds, contains(incident.inspectionId));
      expect(evidenceIds.containsAll(incident.evidenceIds), isTrue);
    }
    for (final evidence in data.evidence) {
      expect(inspectionIds, contains(evidence.inspectionId));
      expect(incidentIds, contains(evidence.incidentId));
    }
    for (final report in data.reports) {
      expect(inspectionIds, contains(report.inspectionId));
      for (final finding in report.findings) {
        expect(incidentIds, contains(finding.incidentId));
      }
      for (final action in report.actions) {
        expect(actionIds, contains(action.id));
      }
    }
    for (final action in data.actions) {
      expect(incidentIds, contains(action.incidentId));
    }
  });

  test('counters continue after the highest seeded id', () {
    int maxOf(Iterable<String> ids) => ids
        .map((id) => int.parse(id.split('-').last))
        .reduce((a, b) => a > b ? a : b);
    expect(data.counters['INS'], maxOf(data.inspections.map((e) => e.id)));
    expect(data.counters['INC'], maxOf(data.incidents.map((e) => e.id)));
    expect(data.counters['EVD'], maxOf(data.evidence.map((e) => e.id)));
  });

  test('incidents happen inside their inspection window', () {
    for (final incident in data.incidents) {
      final inspection = data.inspections.firstWhere(
        (i) => i.id == incident.inspectionId,
      );
      expect(
        incident.detectedAt.isAfter(inspection.startedAt) &&
            incident.detectedAt.isBefore(inspection.endedAt!),
        isTrue,
        reason: incident.id,
      );
    }
  });

  test('report #42 matches its incidents (1 critical, 2 warnings)', () {
    final report = data.reports.firstWhere((r) => r.id == 'REP-0042');
    final incidents = [
      for (final f in report.findings)
        data.incidents.firstWhere((i) => i.id == f.incidentId),
    ];
    expect(incidents, hasLength(3));
    expect(
      incidents.where((i) => i.severity == IncidentSeverity.critical),
      hasLength(1),
    );
    expect(
      incidents.where((i) => i.severity == IncidentSeverity.warning),
      hasLength(2),
    );
    expect(report.status, ReportStatus.draft);
    expect(report.supervisorNotes, data.observations.first.text);
  });

  test('derived Home figures for today are coherent', () {
    final today = DateTime(now.year, now.month, now.day);
    bool isToday(DateTime d) => !d.isBefore(today);
    final todaysInspections = data.inspections.where(
      (i) => isToday(i.startedAt),
    );
    final detected = data.incidents.where((i) => isToday(i.detectedAt));
    final resolvedToday = data.incidents.where(
      (i) => i.resolvedAt != null && isToday(i.resolvedAt!),
    );
    expect(todaysInspections, hasLength(4));
    expect(detected, hasLength(4));
    expect(resolvedToday, hasLength(1));
  });

  test('vision incidents carry confidence, manual ones do not claim AI', () {
    for (final incident in data.incidents) {
      if (incident.source == IncidentSource.vision) {
        expect(incident.confidence, inInclusiveRange(0, 1));
        expect(
          incident.type,
          anyOf(IncidentType.missingHelmet, IncidentType.missingVest),
        );
      } else {
        expect(incident.confidence, isNull);
      }
    }
  });

  test('kit has the camera and the sensor controller', () {
    expect(data.kit!.devices.map((d) => d.model), ['ESP32-CAM', 'ESP32-S3']);
  });

  test('nothing is active in the seed and dates follow "now"', () {
    expect(
      data.inspections.every((i) => i.status == InspectionStatus.finished),
      isTrue,
    );
    final later = MockSeed.build(DateTime(2027, 1, 5, 9));
    expect(later.inspections.last.startedAt.day, 5);
  });
}
