import 'package:flutter_test/flutter_test.dart';
import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/core/persistence/json_store.dart';
import 'package:obravision_mobile/data_mock/mock_database.dart';
import 'package:obravision_mobile/data_mock/mock_device_repository.dart';
import 'package:obravision_mobile/data_mock/mock_incident_repository.dart';
import 'package:obravision_mobile/data_mock/mock_inspection_repository.dart';
import 'package:obravision_mobile/data_mock/mock_report_repository.dart';
import 'package:obravision_mobile/data_mock/mock_settings_repository.dart';
import 'package:obravision_mobile/data_mock/mock_simulation.dart';
import 'package:obravision_mobile/features/devices/data/device_repository.dart';
import 'package:obravision_mobile/features/devices/models/kit_device.dart';
import 'package:obravision_mobile/features/incidents/data/incident_repository.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';
import 'package:obravision_mobile/features/inspection/data/inspection_repository.dart';
import 'package:obravision_mobile/features/inspection/models/camera_source.dart';
import 'package:obravision_mobile/features/inspection/models/evidence.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';
import 'package:obravision_mobile/features/reports/models/report.dart';
import 'package:obravision_mobile/features/settings/models/app_preferences.dart';

class _Env {
  _Env(this.store, this.db, this.now);

  final MemoryJsonStore store;
  final MockDatabase db;
  DateTime now;
  final simulation = MockSimulation.instant();

  DateTime clock() => now;

  MockInspectionRepository get inspections =>
      MockInspectionRepository(db, simulation, clock);
  MockIncidentRepository get incidents =>
      MockIncidentRepository(db, simulation, clock);
  MockReportRepository get reports => MockReportRepository(
    db,
    simulation,
    clock,
    processingTime: Duration.zero,
  );
  MockDeviceRepository get devices =>
      MockDeviceRepository(db, simulation, clock, connectTime: Duration.zero);
  MockSettingsRepository get settings => MockSettingsRepository(db, simulation);

  static Future<_Env> create() async {
    final store = MemoryJsonStore();
    final now = DateTime(2026, 12, 18, 11);
    final db = await MockDatabase.open(store, now: () => now);
    return _Env(store, db, now);
  }
}

const _draft = NewInspection(
  name: 'Ronda nivel 5',
  projectId: 'PRJ-TORRE-COSTANERA',
  sector: 'Sector B',
  level: 'Nivel 5',
  source: CameraSource.helmet,
);

void main() {
  late _Env env;
  setUp(() async => env = await _Env.create());

  group('InspectionRepository', () {
    test('lists newest first', () async {
      final list = await env.inspections.list();
      expect(list.first.id, 'INS-0043');
      expect(list.last.id, 'INS-0038');
    });

    test(
      'creates an active inspection and allows only one at a time',
      () async {
        final created = await env.inspections.create(_draft);
        expect(created.id, 'INS-0044');
        expect(created.status, InspectionStatus.active);
        expect(created.projectName, 'Torre Costanera');
        expect((await env.inspections.findActive())!.id, created.id);

        await expectLater(
          env.inspections.create(_draft),
          throwsA(isA<AppFailure>()),
        );
      },
    );

    test('pause, resume and finish update time and persist', () async {
      final created = await env.inspections.create(_draft);
      env.now = env.now.add(const Duration(minutes: 5));
      await env.inspections.pause(created.id);
      env.now = env.now.add(const Duration(minutes: 3));
      await env.inspections.resume(created.id);
      env.now = env.now.add(const Duration(minutes: 7));
      final finished = await env.inspections.finish(created.id);

      expect(finished.isFinished, isTrue);
      expect(finished.elapsed(env.now), const Duration(minutes: 12));
      expect(await env.inspections.findActive(), isNull);

      final reopened = await MockDatabase.open(env.store, now: env.clock);
      expect(
        reopened.data.inspections.firstWhere((i) => i.id == created.id).status,
        InspectionStatus.finished,
      );
    });

    test('adds observations, evidence and actions to an inspection', () async {
      final created = await env.inspections.create(_draft);
      final note = await env.inspections.addObservation(
        inspectionId: created.id,
        text: 'Falta baranda norte',
        audioPath: 'inspections/${created.id}/media/obs.m4a',
        audioDuration: const Duration(seconds: 12),
        transcriptSimulated: true,
      );
      final edited = await env.inspections.editObservation(
        note.id,
        'Falta baranda en el borde norte',
      );
      expect(edited.transcriptSimulated, isFalse);
      expect(
        (await env.inspections.observations(created.id)).single.text,
        'Falta baranda en el borde norte',
      );

      final photo = await env.inspections.addEvidence(
        inspectionId: created.id,
        kind: EvidenceKind.photo,
        path: 'inspections/${created.id}/media/foto.jpg',
      );
      final video = await env.inspections.addEvidence(
        inspectionId: created.id,
        kind: EvidenceKind.video,
        path: 'inspections/${created.id}/media/v.mp4',
        unprotectedFaces: true,
      );
      expect(photo.storage, EvidenceStorage.file);
      expect(video.unprotectedFaces, isTrue);
      expect(await env.inspections.evidence(created.id), hasLength(2));

      final action = await env.inspections.addAction(
        inspectionId: created.id,
        title: 'Instalar baranda',
        responsible: 'Jefe de obra',
        severity: IncidentSeverity.critical,
      );
      expect(action.confirmed, isFalse);
      final confirmed = await env.inspections.confirmAction(action.id);
      expect(confirmed.confirmed, isTrue);
      final done = await env.inspections.setActionCompleted(
        action.id,
        value: true,
      );
      expect(done.completed, isTrue);
    });

    test('unknown ids fail with AppFailure', () async {
      await expectLater(
        env.inspections.pause('INS-9999'),
        throwsA(isA<AppFailure>()),
      );
      expect(await env.inspections.get('INS-9999'), isNull);
    });
  });

  group('IncidentRepository', () {
    test('filters by severity, status and inspection', () async {
      final repo = env.incidents;
      expect(await repo.list(), hasLength(5));
      expect(
        await repo.list(severity: IncidentSeverity.critical),
        hasLength(2),
      );
      expect(await repo.list(status: IncidentStatus.resolved), hasLength(2));
      expect(await repo.list(inspectionId: 'INS-0042'), hasLength(3));
      expect(
        (await repo.list()).first.detectedAt.isAfter(
          (await repo.list()).last.detectedAt,
        ),
        isTrue,
      );
    });

    test('resolving an incident is visible through every repository', () async {
      await env.incidents.resolve('INC-0101', note: 'Baranda instalada');
      final incident = (await env.incidents.get('INC-0101'))!;
      expect(incident.isResolved, isTrue);
      expect(incident.resolvedAt, env.now);

      final open = await env.incidents.list(inspectionId: 'INS-0042');
      expect(open.where((i) => i.isOpen), hasLength(1));
    });

    test('adds a detection to an existing inspection only', () async {
      final incident = await env.incidents.add(
        const NewIncident(
          inspectionId: 'INS-0043',
          type: IncidentType.missingHelmet,
          severity: IncidentSeverity.warning,
          source: IncidentSource.vision,
          location: 'Acceso Vehicular',
          confidence: 0.9,
        ),
      );
      expect(incident.id, 'INC-0106');
      expect(incident.title, 'Posible falta de casco');
      expect(incident.status, IncidentStatus.pending);
      await expectLater(
        env.incidents.add(
          const NewIncident(
            inspectionId: 'INS-9999',
            type: IncidentType.other,
            severity: IncidentSeverity.warning,
            source: IncidentSource.manual,
            location: '-',
          ),
        ),
        throwsA(isA<AppFailure>()),
      );
    });

    test('reopening clears the resolution', () async {
      await env.incidents.setStatus('INC-0102', IncidentStatus.inProgress);
      final incident = (await env.incidents.get('INC-0102'))!;
      expect(incident.resolvedAt, isNull);
      expect(incident.status, IncidentStatus.inProgress);
    });
  });

  group('ReportRepository', () {
    test('cannot generate a report for an unfinished inspection', () async {
      final created = await env.inspections.create(_draft);
      await expectLater(
        env.reports.generateDraft(created.id),
        throwsA(isA<AppFailure>()),
      );
    });

    test('generates a draft from the inspection data', () async {
      final created = await env.inspections.create(_draft);
      await env.incidents.add(
        NewIncident(
          inspectionId: created.id,
          type: IncidentType.missingGuardrail,
          severity: IncidentSeverity.critical,
          source: IncidentSource.manual,
          location: 'Nivel 5',
        ),
      );
      await env.incidents.add(
        NewIncident(
          inspectionId: created.id,
          type: IncidentType.missingVest,
          severity: IncidentSeverity.warning,
          source: IncidentSource.vision,
          location: 'Nivel 5',
          confidence: 0.8,
        ),
      );
      await env.inspections.addObservation(
        inspectionId: created.id,
        text: 'Zona restringida',
      );
      await env.inspections.finish(created.id);

      final report = await env.reports.generateDraft(created.id);
      expect(report.id, 'REP-0044');
      expect(report.status, ReportStatus.draft);
      expect(report.simulated, isTrue);
      expect(report.findings, hasLength(2));
      expect(report.supervisorNotes, 'Zona restringida');
      expect(report.summary, contains('1 crítico y 1 advertencia'));

      expect((await env.reports.generateDraft(created.id)).id, report.id);
      expect((await env.reports.forInspection(created.id))!.id, report.id);
    });

    test('an inspection without incidents gets a clean summary', () async {
      final created = await env.inspections.create(_draft);
      await env.inspections.finish(created.id);
      final report = await env.reports.generateDraft(created.id);
      expect(report.findings, isEmpty);
      expect(report.summary, contains('sin hallazgos'));
    });

    test('approval requires every finding to be reviewed', () async {
      final draft = (await env.reports.get('REP-0042'))!;
      await expectLater(
        env.reports.approve(draft.id),
        throwsA(isA<AppFailure>()),
      );

      final reviewed = draft.copyWith(
        summary: 'Resumen corregido por el supervisor.',
        findings: [
          draft.findings[0].withDecision(FindingDecision.confirmed),
          draft.findings[1].withDecision(FindingDecision.confirmed),
          draft.findings[2].withDecision(FindingDecision.discarded),
        ],
      );
      await env.reports.save(reviewed);
      final approved = await env.reports.approve(draft.id);
      expect(approved.isApproved, isTrue);
      expect(approved.approvedAt, env.now);
      expect(approved.activeFindings, hasLength(2));

      await expectLater(
        env.reports.save(approved.copyWith(summary: 'otro')),
        throwsA(isA<AppFailure>()),
      );
      expect((await env.reports.approve(draft.id)).approvedAt, env.now);
    });
  });

  group('DeviceRepository', () {
    test(
      'starts with a connected kit of camera and sensor controller',
      () async {
        final kit = (await env.devices.currentKit())!;
        expect(kit.state, ConnectionState.connected);
        expect(kit.devices, hasLength(2));
      },
    );

    test('disconnect and reconnect cycle the connection state', () async {
      final disconnected = await env.devices.markDisconnected();
      expect(disconnected.state, ConnectionState.disconnected);
      expect(disconnected.devices.first.latencyMs, isNull);

      final reconnected = await env.devices.reconnect();
      expect(reconnected.state, ConnectionState.connected);
      expect(reconnected.devices.first.latencyMs, isNotNull);
    });

    test('a failed reconnect leaves the kit in error', () async {
      await env.devices.markDisconnected();
      env.simulation.failure = MockFailure.error;
      await expectLater(env.devices.reconnect(), throwsA(isA<AppFailure>()));
      env.simulation.failure = MockFailure.none;
      expect((await env.devices.currentKit())!.state, ConnectionState.error);
    });

    test('links a new kit, tests it and unlinks', () async {
      final kit = await env.devices.link(
        const KitLinkRequest(
          kitId: 'KIT-XR05',
          name: 'Casco XR-05',
          devices: [
            KitDevice(
              id: 'DEV-XR05-CAM',
              role: DeviceRole.camera,
              name: 'Casco XR-05',
              model: 'ESP32-CAM',
              state: ConnectionState.connected,
              batteryPercent: 10,
            ),
          ],
        ),
      );
      expect(kit.state, ConnectionState.disconnected);
      expect(kit.devices.single.batteryPercent, isNull);

      await expectLater(
        env.devices.testConnection(),
        throwsA(isA<AppFailure>()),
      );
      await env.devices.reconnect();
      expect(
        (await env.devices.testConnection()).state,
        ConnectionState.connected,
      );

      await env.devices.unlink();
      expect(await env.devices.currentKit(), isNull);
      await expectLater(env.devices.reconnect(), throwsA(isA<AppFailure>()));
    });

    test('rejects a kit with no devices', () async {
      await expectLater(
        env.devices.link(
          const KitLinkRequest(kitId: 'K', name: 'K', devices: []),
        ),
        throwsA(isA<AppFailure>()),
      );
    });
  });

  group('SettingsRepository and demo data', () {
    test('exposes supervisor, project and default preferences', () async {
      expect((await env.settings.supervisor()).name, 'Carlos Mendoza');
      expect((await env.settings.activeProject()).name, 'Torre Costanera');
      expect((await env.settings.preferences()).theme, ThemePreference.dark);
    });

    test('preferences persist and survive a data reset', () async {
      await env.settings.savePreferences(
        const AppPreferences(
          theme: ThemePreference.light,
          streamUrl: 'http://10.0.0.5:8001/streams/X/processed',
        ),
      );
      await env.incidents.resolve('INC-0101');
      await MockDemoDataService(env.db).reset();

      final preferences = await env.settings.preferences();
      expect(preferences.theme, ThemePreference.light);
      expect(preferences.streamUrl, contains('10.0.0.5'));
      expect((await env.incidents.get('INC-0101'))!.isOpen, isTrue);
    });
  });

  group('Simulation', () {
    test('forced failures reach every repository', () async {
      env.simulation.failure = MockFailure.offline;
      for (final call in <Future<Object?> Function()>[
        env.inspections.list,
        env.incidents.list,
        env.reports.list,
        env.devices.currentKit,
        env.settings.supervisor,
      ]) {
        await expectLater(
          call(),
          throwsA(
            isA<AppFailure>().having(
              (f) => f.kind,
              'kind',
              FailureKind.offline,
            ),
          ),
        );
      }
    });

    test('an empty database yields empty lists, not errors', () async {
      await env.db.mutate((data) {
        data.inspections.clear();
        data.incidents.clear();
        data.reports.clear();
      });
      expect(await env.inspections.list(), isEmpty);
      expect(await env.incidents.list(), isEmpty);
      expect(await env.reports.list(), isEmpty);
      expect(await env.inspections.findActive(), isNull);
    });
  });
}
