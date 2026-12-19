import 'package:obravision_mobile/data_mock/mock_data.dart';
import 'package:obravision_mobile/features/devices/models/hardware_kit.dart';
import 'package:obravision_mobile/features/devices/models/kit_device.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';
import 'package:obravision_mobile/features/inspection/models/camera_source.dart';
import 'package:obravision_mobile/features/inspection/models/corrective_action.dart';
import 'package:obravision_mobile/features/inspection/models/evidence.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';
import 'package:obravision_mobile/features/inspection/models/observation.dart';
import 'package:obravision_mobile/features/reports/models/report.dart';
import 'package:obravision_mobile/features/settings/models/project.dart';
import 'package:obravision_mobile/features/settings/models/supervisor.dart';

/// Simulated data for the whole app. Dates are relative to [now] so "Hoy" and
/// "Ayer" always have content. Summary figures (counts, percentages) are never
/// stored: screens derive them from these entities.
abstract final class MockSeed {
  static const _project = 'PRJ-TORRE-COSTANERA';
  static const _projectName = 'Torre Costanera';

  static MockData build(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    DateTime at(int dayOffset, int hour, int minute) =>
        today.add(Duration(days: dayOffset, hours: hour, minutes: minute));

    Inspection inspection(
      String id,
      String name,
      String sector,
      String? level,
      DateTime start,
      int minutes,
      int ppeChecks,
    ) {
      return Inspection(
        id: id,
        name: name,
        projectId: _project,
        projectName: _projectName,
        sector: sector,
        level: level,
        source: CameraSource.helmet,
        status: InspectionStatus.finished,
        startedAt: start,
        endedAt: start.add(Duration(minutes: minutes)),
        ppeChecks: ppeChecks,
      );
    }

    final inspections = [
      inspection(
        'INS-0038',
        'Control EPP turno mañana',
        'Sector A',
        'Nivel 2',
        at(-1, 8, 0),
        18,
        30,
      ),
      inspection(
        'INS-0039',
        'Control EPP cierre de jornada',
        'Subestación Norte',
        'Nivel 1',
        at(-1, 17, 40),
        15,
        22,
      ),
      inspection(
        'INS-0040',
        'Apertura de jornada',
        'Sector C',
        null,
        at(0, 6, 40),
        12,
        18,
      ),
      inspection(
        'INS-0041',
        'Revisión losa nivel 3',
        'Sector A',
        'Nivel 3',
        at(0, 7, 15),
        18,
        27,
      ),
      inspection(
        'INS-0042',
        'Recorrido estructural #42',
        'Sector B',
        'Nivel 4',
        at(0, 8, 30),
        24,
        38,
      ),
      inspection(
        'INS-0043',
        'Control EPP acceso vehicular',
        'Acceso Vehicular',
        null,
        at(0, 9, 5),
        15,
        21,
      ),
    ];

    Evidence photo(
      String id,
      String inspectionId,
      String incidentId,
      String asset,
      DateTime when,
    ) {
      return Evidence(
        id: id,
        inspectionId: inspectionId,
        kind: EvidenceKind.photo,
        storage: EvidenceStorage.asset,
        path: 'assets/mock/$asset.jpg',
        capturedAt: when,
        incidentId: incidentId,
      );
    }

    final evidence = [
      photo(
        'EVD-0001',
        'INS-0042',
        'INC-0101',
        'incident_scaffold_edge',
        at(0, 8, 42),
      ),
      photo(
        'EVD-0002',
        'INS-0042',
        'INC-0102',
        'incident_missing_vest',
        at(0, 8, 47),
      ),
      photo('EVD-0003', 'INS-0042', 'INC-0103', 'live_preview', at(0, 8, 51)),
      photo(
        'EVD-0004',
        'INS-0043',
        'INC-0104',
        'incident_missing_vest',
        at(0, 9, 18),
      ),
      photo(
        'EVD-0005',
        'INS-0039',
        'INC-0105',
        'incident_open_panel',
        at(-1, 17, 52),
      ),
    ];

    final incidents = [
      Incident(
        id: 'INC-0101',
        inspectionId: 'INS-0042',
        type: IncidentType.missingGuardrail,
        title: 'Andamio sin baranda',
        description:
            'Borde expuesto en losa norte sin rodapié ni baranda intermedia '
            'en zona de tránsito.',
        severity: IncidentSeverity.critical,
        status: IncidentStatus.pending,
        source: IncidentSource.manual,
        detectedAt: at(0, 8, 42),
        location: 'Sector B · Nivel 4',
        evidenceIds: const ['EVD-0001'],
        correctiveAction: 'Instalar baranda perimetral nivel 4',
      ),
      Incident(
        id: 'INC-0102',
        inspectionId: 'INS-0042',
        type: IncidentType.missingVest,
        title: 'Posible falta de chaleco',
        description:
            'Operario en zona de acopio sin prenda reflectante visible.',
        severity: IncidentSeverity.warning,
        status: IncidentStatus.resolved,
        source: IncidentSource.vision,
        confidence: 0.87,
        detectedAt: at(0, 8, 47),
        location: 'Zona de acopio · Sector B',
        evidenceIds: const ['EVD-0002'],
        correctiveAction: 'Reposición de chaleco en acopio',
        resolvedAt: at(0, 9, 40),
        resolutionNote: 'Chaleco repuesto',
      ),
      Incident(
        id: 'INC-0103',
        inspectionId: 'INS-0042',
        type: IncidentType.missingHelmet,
        title: 'Posible falta de casco',
        description: 'Persona en nivel 4 sin casco visible durante 6 segundos.',
        severity: IncidentSeverity.warning,
        status: IncidentStatus.inProgress,
        source: IncidentSource.vision,
        confidence: 0.91,
        detectedAt: at(0, 8, 51),
        location: 'Sector B · Nivel 4',
        evidenceIds: const ['EVD-0003'],
        correctiveAction: 'Recordar uso de casco en la cuadrilla',
      ),
      Incident(
        id: 'INC-0104',
        inspectionId: 'INS-0043',
        type: IncidentType.missingVest,
        title: 'Posible falta de chaleco',
        description:
            'Operario en zona de descarga de materiales sin prenda de alta '
            'visibilidad.',
        severity: IncidentSeverity.warning,
        status: IncidentStatus.inProgress,
        source: IncidentSource.vision,
        confidence: 0.87,
        detectedAt: at(0, 9, 18),
        location: 'Acceso Vehicular',
        evidenceIds: const ['EVD-0004'],
      ),
      Incident(
        id: 'INC-0105',
        inspectionId: 'INS-0039',
        type: IncidentType.openElectricalPanel,
        title: 'Tablero provisorio abierto',
        description:
            'Gabinete eléctrico temporal sin cierre ni señalización en muro '
            'de acceso.',
        severity: IncidentSeverity.critical,
        status: IncidentStatus.resolved,
        source: IncidentSource.manual,
        detectedAt: at(-1, 17, 52),
        location: 'Subestación Norte · Nivel 1',
        evidenceIds: const ['EVD-0005'],
        resolvedAt: at(-1, 18, 30),
        resolutionNote: 'Tapa instalada · Verificada',
      ),
    ];

    final observations = [
      Observation(
        id: 'OBS-0001',
        inspectionId: 'INS-0042',
        text:
            'Se restringió el acceso al sector norte del nivel 4 hasta '
            'completar la instalación de barandas y rodapiés. Cuadrilla de '
            'descarga notificada sobre uso de chaleco.',
        createdAt: at(0, 8, 50),
      ),
      // Example voice note: there is no audio file behind it, so the player
      // says it is a sample.
      Observation(
        id: 'OBS-0002',
        inspectionId: 'INS-0042',
        text:
            'En Sector B acopio se observan cuatro operarios sin chaleco '
            'reflectante tras el almuerzo y un ingreso sin casco en Nivel 3. '
            'Como nota adicional, falta despejar el pasillo de acceso.',
        createdAt: at(0, 8, 58),
        audioPath: 'seed/obs-0002.m4a',
        audioDuration: const Duration(seconds: 42),
        transcriptSimulated: true,
      ),
    ];

    final actions = [
      CorrectiveAction(
        id: 'ACT-0001',
        inspectionId: 'INS-0042',
        title: 'Instalar baranda perimetral nivel 4',
        responsible: 'Jefe de obra',
        severity: IncidentSeverity.critical,
        incidentId: 'INC-0101',
        dueAt: at(0, 12, 0),
        confirmed: true,
      ),
      CorrectiveAction(
        id: 'ACT-0002',
        inspectionId: 'INS-0042',
        title: 'Reposición de chaleco en acopio',
        responsible: 'Capataz turno',
        severity: IncidentSeverity.warning,
        incidentId: 'INC-0102',
        dueAt: at(0, 10, 0),
        confirmed: true,
        completed: true,
      ),
    ];

    Report approved(
      String inspectionId,
      String summary,
      List<Finding> findings,
      DateTime when,
    ) {
      return Report(
        id: 'REP-${inspectionId.substring(4)}',
        inspectionId: inspectionId,
        status: ReportStatus.approved,
        summary: summary,
        supervisorNotes: '',
        findings: findings,
        actions: const [],
        generatedAt: when,
        approvedAt: when.add(const Duration(minutes: 20)),
      );
    }

    final reports = [
      approved(
        'INS-0038',
        'Recorrido sin hallazgos de seguridad.',
        const [],
        at(-1, 8, 20),
      ),
      approved(
        'INS-0039',
        'Se detectó un tablero eléctrico provisorio abierto en la '
            'subestación. Se cerró y verificó durante la jornada.',
        const [
          Finding(incidentId: 'INC-0105', decision: FindingDecision.confirmed),
        ],
        at(-1, 17, 58),
      ),
      approved(
        'INS-0040',
        'Apertura de jornada sin hallazgos de seguridad.',
        const [],
        at(0, 6, 55),
      ),
      approved(
        'INS-0041',
        'Revisión de losa nivel 3 sin hallazgos de seguridad.',
        const [],
        at(0, 7, 35),
      ),
      Report(
        id: 'REP-0042',
        inspectionId: 'INS-0042',
        status: ReportStatus.draft,
        summary:
            'Recorrido preventivo en nivel 4 y zona de acopio. Se detectaron '
            '3 hallazgos de seguridad (1 crítico de protección colectiva y 2 '
            'advertencias de EPP), con evidencia fotográfica y tareas '
            'asignadas.',
        supervisorNotes: observations.first.text,
        findings: const [
          Finding(incidentId: 'INC-0101'),
          Finding(incidentId: 'INC-0102'),
          Finding(incidentId: 'INC-0103'),
        ],
        actions: actions,
        generatedAt: at(0, 8, 58),
      ),
    ];

    return MockData(
      supervisor: const Supervisor(
        id: 'SUP-2048',
        name: 'Carlos Mendoza',
        role: 'Supervisor de Obra · Prevención de Riesgos',
        email: 'c.mendoza@constructora.cl',
        credential: 'SUP-2048',
      ),
      projects: const [
        Project(
          id: _project,
          name: _projectName,
          sector: 'Sector B',
          level: 'Nivel 4',
        ),
      ],
      inspections: inspections,
      incidents: incidents,
      evidence: evidence,
      observations: observations,
      actions: actions,
      reports: reports,
      kit: HardwareKit(
        id: 'KIT-XR04',
        name: 'Casco XR-04',
        linkedAt: at(-3, 9, 0),
        devices: [
          KitDevice(
            id: 'DEV-XR04-CAM',
            role: DeviceRole.camera,
            name: 'Casco XR-04',
            model: 'ESP32-CAM',
            address: '192.168.4.12',
            state: ConnectionState.connected,
            batteryPercent: 84,
            wifiDbm: -54,
            latencyMs: 42,
            sensors: const ['Óptico'],
            lastSeenAt: now,
          ),
          KitDevice(
            id: 'DEV-XR04-S3',
            role: DeviceRole.sensors,
            name: 'Controlador de sensores',
            model: 'ESP32-S3',
            address: '192.168.4.13',
            state: ConnectionState.connected,
            wifiDbm: -58,
            latencyMs: 48,
            sensors: const ['Distancia'],
            lastSeenAt: now,
          ),
        ],
      ),
      counters: {'INS': 43, 'INC': 105, 'EVD': 5, 'OBS': 2, 'ACT': 2},
    );
  }
}
