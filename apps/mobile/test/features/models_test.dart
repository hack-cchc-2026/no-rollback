import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:obravision_mobile/features/devices/models/hardware_kit.dart';
import 'package:obravision_mobile/features/devices/models/kit_device.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';
import 'package:obravision_mobile/features/inspection/models/camera_source.dart';
import 'package:obravision_mobile/features/inspection/models/corrective_action.dart';
import 'package:obravision_mobile/features/inspection/models/evidence.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';
import 'package:obravision_mobile/features/inspection/models/observation.dart';
import 'package:obravision_mobile/features/reports/models/report.dart';
import 'package:obravision_mobile/features/settings/models/app_preferences.dart';
import 'package:obravision_mobile/features/settings/models/project.dart';
import 'package:obravision_mobile/features/settings/models/supervisor.dart';

/// Encodes and decodes through real JSON text, then returns the map again.
Map<String, dynamic> _roundTrip(Map<String, dynamic> json) =>
    jsonDecode(jsonEncode(json)) as Map<String, dynamic>;

final _t0 = DateTime(2026, 12, 18, 8, 30);

Inspection _inspection() => Inspection(
  id: 'INS-0042',
  name: 'Recorrido estructural #42',
  projectId: 'PRJ-TC',
  projectName: 'Torre Costanera',
  sector: 'Sector B',
  level: 'Nivel 4',
  source: CameraSource.helmet,
  status: InspectionStatus.active,
  startedAt: _t0,
  ppeChecks: 40,
);

void main() {
  group('JSON round trips', () {
    test('inspection', () {
      final value = _inspection();
      expect(
        Inspection.fromJson(_roundTrip(value.toJson())).toJson(),
        value.toJson(),
      );
    });

    test('incident with vision fields', () {
      final value = Incident(
        id: 'INC-0102',
        inspectionId: 'INS-0042',
        type: IncidentType.missingVest,
        title: 'Posible falta de chaleco',
        description: 'Operario sin prenda reflectante.',
        severity: IncidentSeverity.warning,
        status: IncidentStatus.inProgress,
        source: IncidentSource.vision,
        detectedAt: _t0,
        location: 'Zona de acopio',
        confidence: 0.87,
        evidenceIds: const ['EVD-0002'],
      );
      final copy = Incident.fromJson(_roundTrip(value.toJson()));
      expect(copy.toJson(), value.toJson());
      expect(copy.requiresHumanReview, isTrue);
      expect(copy.category, 'EPP obligatorio');
    });

    test('evidence, observation, action', () {
      final evidence = Evidence(
        id: 'EVD-1',
        inspectionId: 'INS-0042',
        kind: EvidenceKind.video,
        storage: EvidenceStorage.file,
        path: 'inspections/INS-0042/media/a.mp4',
        capturedAt: _t0,
        unprotectedFaces: true,
      );
      expect(
        Evidence.fromJson(_roundTrip(evidence.toJson())).toJson(),
        evidence.toJson(),
      );

      final observation = Observation(
        id: 'OBS-1',
        inspectionId: 'INS-0042',
        text: 'Falta baranda norte.',
        createdAt: _t0,
        audioPath: 'inspections/INS-0042/media/o.m4a',
        audioDuration: const Duration(seconds: 12),
        transcriptSimulated: true,
      );
      expect(
        Observation.fromJson(_roundTrip(observation.toJson())).toJson(),
        observation.toJson(),
      );

      final action = CorrectiveAction(
        id: 'ACT-1',
        inspectionId: 'INS-0042',
        title: 'Instalar baranda norte',
        responsible: 'Jefe de obra',
        severity: IncidentSeverity.critical,
        dueAt: _t0,
        confirmed: true,
      );
      expect(
        CorrectiveAction.fromJson(_roundTrip(action.toJson())).toJson(),
        action.toJson(),
      );
    });

    test('report, kit, preferences, supervisor, project', () {
      final report = Report(
        id: 'REP-0042',
        inspectionId: 'INS-0042',
        status: ReportStatus.draft,
        summary: 'Resumen',
        supervisorNotes: 'Notas',
        findings: const [Finding(incidentId: 'INC-0101')],
        actions: const [],
        generatedAt: _t0,
      );
      expect(
        Report.fromJson(_roundTrip(report.toJson())).toJson(),
        report.toJson(),
      );

      final kit = HardwareKit(
        id: 'KIT-XR04',
        name: 'Casco XR-04',
        linkedAt: _t0,
        devices: const [
          KitDevice(
            id: 'DEV-CAM',
            role: DeviceRole.camera,
            name: 'Casco XR-04',
            model: 'ESP32-CAM',
            address: '192.168.4.12',
            state: ConnectionState.connected,
            batteryPercent: 84,
            sensors: ['Óptico'],
          ),
        ],
      );
      expect(
        HardwareKit.fromJson(_roundTrip(kit.toJson())).toJson(),
        kit.toJson(),
      );

      const prefs = AppPreferences(streamUrl: 'http://10.0.0.5:8001/x');
      expect(
        AppPreferences.fromJson(_roundTrip(prefs.toJson())).toJson(),
        prefs.toJson(),
      );
      expect(AppPreferences.fromJson(const {}).theme, ThemePreference.dark);

      const supervisor = Supervisor(
        id: 'SUP-2048',
        name: 'Carlos Mendoza',
        role: 'Supervisor de Obra',
        email: 'c.mendoza@constructora.cl',
        credential: 'SUP-2048',
      );
      expect(supervisor.initials, 'CM');
      expect(
        Supervisor.fromJson(_roundTrip(supervisor.toJson())).toJson(),
        supervisor.toJson(),
      );

      const project = Project(
        id: 'PRJ-TC',
        name: 'Torre Costanera',
        sector: 'Sector B',
        level: 'Nivel 4',
      );
      expect(project.location, 'Sector B · Nivel 4');
      expect(
        Project.fromJson(_roundTrip(project.toJson())).toJson(),
        project.toJson(),
      );
    });
  });

  group('Inspection timing', () {
    test('elapsed time excludes pauses', () {
      var inspection = _inspection();
      inspection = inspection.pause(_t0.add(const Duration(minutes: 10)));
      expect(
        inspection.elapsed(_t0.add(const Duration(minutes: 30))),
        const Duration(minutes: 10),
      );
      inspection = inspection.resume(_t0.add(const Duration(minutes: 15)));
      expect(inspection.pausedTotal, const Duration(minutes: 5));
      expect(
        inspection.elapsed(_t0.add(const Duration(minutes: 25))),
        const Duration(minutes: 20),
      );
    });

    test('finishing while paused closes the pause', () {
      final inspection = _inspection()
          .pause(_t0.add(const Duration(minutes: 10)))
          .finish(_t0.add(const Duration(minutes: 14)));
      expect(inspection.isFinished, isTrue);
      expect(
        inspection.elapsed(_t0.add(const Duration(hours: 5))),
        const Duration(minutes: 10),
      );
    });

    test('pause, resume and finish ignore invalid transitions', () {
      final active = _inspection();
      expect(active.resume(_t0).status, InspectionStatus.active);
      final finished = active.finish(_t0.add(const Duration(minutes: 1)));
      expect(finished.pause(_t0).status, InspectionStatus.finished);
      expect(finished.finish(_t0).endedAt, finished.endedAt);
    });
  });

  group('Kit state', () {
    KitDevice device(String id, ConnectionState state) => KitDevice(
      id: id,
      role: id == 'a' ? DeviceRole.camera : DeviceRole.sensors,
      name: id,
      model: 'ESP32',
      state: state,
    );

    HardwareKit kit(ConnectionState a, ConnectionState b) => HardwareKit(
      id: 'K',
      name: 'K',
      linkedAt: _t0,
      devices: [device('a', a), device('b', b)],
    );

    test('is connected only when every device is', () {
      expect(
        kit(ConnectionState.connected, ConnectionState.connected).state,
        ConnectionState.connected,
      );
      expect(
        kit(ConnectionState.connected, ConnectionState.disconnected).state,
        ConnectionState.disconnected,
      );
      expect(
        kit(ConnectionState.connected, ConnectionState.connecting).state,
        ConnectionState.connecting,
      );
      expect(
        kit(ConnectionState.error, ConnectionState.connecting).state,
        ConnectionState.error,
      );
    });
  });

  group('Incident and report rules', () {
    final incident = Incident(
      id: 'INC-1',
      inspectionId: 'INS-1',
      type: IncidentType.missingGuardrail,
      title: 'Andamio sin baranda',
      description: 'Borde expuesto.',
      severity: IncidentSeverity.critical,
      status: IncidentStatus.pending,
      source: IncidentSource.manual,
      detectedAt: _t0,
      location: 'Nivel 4',
    );

    test('manual incidents do not claim human review is required by AI', () {
      expect(incident.requiresHumanReview, isFalse);
      expect(incident.confidence, isNull);
    });

    test('resolving and reopening', () {
      final resolved = incident.resolve(_t0, note: 'Baranda instalada');
      expect(resolved.isResolved, isTrue);
      expect(resolved.resolutionNote, 'Baranda instalada');
      final reopened = resolved.withStatus(IncidentStatus.inProgress, _t0);
      expect(reopened.resolvedAt, isNull);
      expect(reopened.resolutionNote, isNull);
      expect(reopened.isOpen, isTrue);
    });

    test('discarded findings do not count', () {
      final report = Report(
        id: 'R',
        inspectionId: 'INS-1',
        status: ReportStatus.draft,
        summary: '',
        supervisorNotes: '',
        generatedAt: _t0,
        actions: const [],
        findings: const [
          Finding(incidentId: 'A'),
          Finding(incidentId: 'B', decision: FindingDecision.discarded),
          Finding(incidentId: 'C', decision: FindingDecision.confirmed),
        ],
      );
      expect(report.activeFindings.map((f) => f.incidentId), ['A', 'C']);
    });

    test('editing a transcript clears the simulated flag', () {
      final observation = Observation(
        id: 'O',
        inspectionId: 'INS-1',
        text: 'texto simulado',
        createdAt: _t0,
        transcriptSimulated: true,
      );
      expect(observation.copyWith().transcriptSimulated, isTrue);
      expect(
        observation.copyWith(text: 'corregido').transcriptSimulated,
        isFalse,
      );
    });
  });
}
