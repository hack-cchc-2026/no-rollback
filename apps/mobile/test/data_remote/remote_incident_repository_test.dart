import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:obravision_mobile/core/network/api_client.dart';
import 'package:obravision_mobile/core/persistence/json_store.dart';
import 'package:obravision_mobile/data_mock/mock_database.dart';
import 'package:obravision_mobile/data_mock/mock_incident_repository.dart';
import 'package:obravision_mobile/data_mock/mock_inspection_repository.dart';
import 'package:obravision_mobile/data_mock/mock_simulation.dart';
import 'package:obravision_mobile/data_remote/remote_incident_repository.dart';
import 'package:obravision_mobile/data_remote/remote_inspection_repository.dart';
import 'package:obravision_mobile/features/incidents/data/incident_repository.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';

const _ins = '11111111-1111-1111-1111-111111111111';
const _inc = '22222222-2222-2222-2222-222222222222';
final _now = DateTime(2026, 12, 19, 11);

Map<String, dynamic> _inspection() => {
  'id': _ins,
  'kitId': 'OV-KIT-001',
  'project': 'Edificio A',
  'sector': 'Piso 2',
  'supervisor': 'Carla',
  'status': 'ACTIVE',
  'createdAt': '2026-12-19T10:00:00Z',
  'startedAt': '2026-12-19T10:00:00Z',
  'endedAt': null,
};

Map<String, dynamic> _incident({
  String review = 'PENDING',
  String type = 'POSSIBLE_MISSING_HELMET',
}) => {
  'id': _inc,
  'inspectionId': _ins,
  'type': type,
  'typeName': 'x',
  'trackId': 7,
  'startedMs': 90000,
  'endedMs': null,
  'confidence': 0.91,
  'reviewStatus': review,
  'reviewedAt': null,
  'photoUrls': [
    'http://host:8000/api/photos/a',
    'http://host:8000/api/photos/b',
  ],
};

class _Setup {
  _Setup(this.repo, this.calls, this.review);
  final RemoteIncidentRepository repo;
  final List<String> calls;
  final List<String> review;
}

Future<_Setup> _setup() async {
  final calls = <String>[];
  final reviews = <String>[];
  var current = 'PENDING';
  final db = await MockDatabase.open(
    MemoryJsonStore(),
    now: () => _now,
    withActivity: false,
  );
  final api = ApiClient(
    baseUrl: 'http://host:8000',
    client: MockClient((request) async {
      calls.add('${request.method} ${request.url.path}');
      final path = request.url.path;
      http.Response ok(Object body) => http.Response(jsonEncode(body), 200);
      if (path == '/api/inspections') return ok([_inspection()]);
      if (path == '/api/inspections/$_ins') return ok(_inspection());
      if (path.endsWith('/incidents')) return ok([_incident(review: current)]);
      if (request.method == 'PATCH') {
        current = (jsonDecode(request.body) as Map)['reviewStatus'] as String;
        reviews.add(current);
        return ok(_incident(review: current));
      }
      return http.Response('{}', 404);
    }),
  );
  final inspections = RemoteInspectionRepository(
    api,
    db,
    MockInspectionRepository(db, MockSimulation.instant(), () => _now),
    (_) async => (kitId: 'K', supervisor: 'S', projectName: 'P'),
  );
  final repo = RemoteIncidentRepository(
    api,
    db,
    MockIncidentRepository(db, MockSimulation.instant(), () => _now),
    inspections,
  );
  return _Setup(repo, calls, reviews);
}

void main() {
  test('maps a vision incident from the API', () async {
    final s = await _setup();

    final incident = (await s.repo.list(inspectionId: _ins)).single;

    expect(incident.type, IncidentType.missingHelmet);
    expect(incident.severity, IncidentSeverity.critical);
    expect(incident.status, IncidentStatus.pending);
    expect(incident.isVision, isTrue);
    expect(incident.confidence, 0.91);
    expect(incident.detectedAt.toUtc(), DateTime.utc(2026, 12, 19, 10, 1, 30));
    expect(incident.location, 'Piso 2');
  });

  test('keeps the photos and the moment in the video', () async {
    final s = await _setup();

    final incident = (await s.repo.list(inspectionId: _ins)).single;

    expect(incident.photoUrls, [
      'http://host:8000/api/photos/a',
      'http://host:8000/api/photos/b',
    ]);
    expect(incident.startedMs, 90000);
  });

  test('dismissing sends DISMISSED and marks it as dismissed', () async {
    final s = await _setup();
    await s.repo.list(inspectionId: _ins);

    final updated = await s.repo.dismiss(_inc);

    expect(s.review, ['DISMISSED']);
    expect(updated.isDismissed, isTrue);
  });

  test('a missing vest is a warning', () {
    final inspection = inspectionFromApi(_inspection());
    final incident = incidentFromApi(
      _incident(type: 'POSSIBLE_MISSING_VEST'),
      inspection,
    );
    expect(incident.type, IncidentType.missingVest);
    expect(incident.severity, IncidentSeverity.warning);
  });

  test('a missing helmet and vest keeps the title of the server', () {
    final inspection = inspectionFromApi(_inspection());
    final incident = incidentFromApi({
      ..._incident(type: 'POSSIBLE_MISSING_HELMET_AND_VEST'),
      'typeName': 'Posible falta de casco y chaleco',
    }, inspection);

    expect(incident.type, IncidentType.missingHelmetAndVest);
    expect(incident.title, 'Posible falta de casco y chaleco');
    expect(incident.severity, IncidentSeverity.critical);
  });

  test('the global list reads the recent inspections', () async {
    final s = await _setup();
    expect(await s.repo.list(), hasLength(1));
    expect(s.calls, contains('GET /api/inspections/$_ins/incidents'));
  });

  test('marking in progress confirms the review on the server', () async {
    final s = await _setup();
    await s.repo.list(inspectionId: _ins);

    final updated = await s.repo.setStatus(_inc, IncidentStatus.inProgress);

    expect(s.review, ['CONFIRMED']);
    expect(updated.status, IncidentStatus.inProgress);
  });

  test('reopening sends PENDING', () async {
    final s = await _setup();
    await s.repo.list(inspectionId: _ins);
    await s.repo.setStatus(_inc, IncidentStatus.inProgress);

    await s.repo.setStatus(_inc, IncidentStatus.pending);

    expect(s.review, ['CONFIRMED', 'PENDING']);
  });

  test('resolving confirms once and survives a refresh', () async {
    final s = await _setup();
    await s.repo.list(inspectionId: _ins);

    final resolved = await s.repo.resolve(_inc, note: 'Casco entregado');
    expect(s.review, ['CONFIRMED']);
    expect(resolved.status, IncidentStatus.resolved);

    final again = (await s.repo.list(inspectionId: _ins)).single;
    expect(again.status, IncidentStatus.resolved);
    expect(again.resolutionNote, 'Casco entregado');
  });

  test('manual findings stay on the phone', () async {
    final s = await _setup();
    await s.repo.list(inspectionId: _ins);

    final manual = await s.repo.add(
      const NewIncident(
        inspectionId: _ins,
        type: IncidentType.missingGuardrail,
        severity: IncidentSeverity.critical,
        source: IncidentSource.manual,
        location: 'Piso 2',
      ),
    );
    s.calls.clear();
    await s.repo.setStatus(manual.id, IncidentStatus.inProgress);

    expect(s.calls, isEmpty);
    expect(await s.repo.list(inspectionId: _ins), hasLength(2));
  });
}
