import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/core/network/api_client.dart';
import 'package:obravision_mobile/core/persistence/json_store.dart';
import 'package:obravision_mobile/data_mock/mock_database.dart';
import 'package:obravision_mobile/data_mock/mock_incident_repository.dart';
import 'package:obravision_mobile/data_mock/mock_inspection_repository.dart';
import 'package:obravision_mobile/data_mock/mock_report_repository.dart';
import 'package:obravision_mobile/data_mock/mock_simulation.dart';
import 'package:obravision_mobile/data_remote/remote_incident_repository.dart';
import 'package:obravision_mobile/data_remote/remote_inspection_repository.dart';
import 'package:obravision_mobile/data_remote/remote_report_repository.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';
import 'package:obravision_mobile/features/reports/models/report.dart';

const _ins = '11111111-1111-1111-1111-111111111111';
const _inc = '22222222-2222-2222-2222-222222222222';
final _now = DateTime(2026, 12, 19, 11);

Map<String, dynamic> _inspection() => {
  'id': _ins,
  'kitId': 'K',
  'project': 'Edificio A',
  'sector': 'Piso 2',
  'supervisor': 'Carla',
  'status': 'FINISHED',
  'createdAt': '2026-12-19T10:00:00Z',
  'startedAt': '2026-12-19T10:00:00Z',
  'endedAt': '2026-12-19T10:30:00Z',
};

Map<String, dynamic> _incident() => {
  'id': _inc,
  'inspectionId': _ins,
  'type': 'POSSIBLE_MISSING_HELMET',
  'typeName': 'x',
  'trackId': 1,
  'startedMs': 1000,
  'endedMs': null,
  'confidence': 0.9,
  'reviewStatus': 'PENDING',
  'reviewedAt': null,
  'photoUrls': <String>[],
};

Map<String, dynamic> _state(String generation, {String? error}) => {
  'generation': generation,
  'error': error,
  'report': generation == 'DONE'
      ? {
          'id': 'rep-1',
          'title': 'Informe',
          'summary': 'Se detectó una posible falta de casco.',
          'status': 'DRAFT',
          'version': 1,
          'approvedAt': null,
          'items': [
            {
              'id': 'it-1',
              'incidentId': _inc,
              'position': 1,
              'description': 'Sin casco',
              'recommendation': 'Reforzar el uso del casco',
              'source': 'AI',
            },
            {
              'id': 'it-2',
              'incidentId': null,
              'position': 2,
              'description': 'Nota general',
              'recommendation': null,
              'source': 'AI',
            },
          ],
        }
      : null,
};

class _S {
  _S(this.repo, this.calls);
  final RemoteReportRepository repo;
  final List<String> calls;
}

Future<_S> _setup(List<Map<String, dynamic>> postThenGets) async {
  final calls = <String>[];
  var next = 0;
  final db = await MockDatabase.open(
    MemoryJsonStore(),
    now: () => _now,
    withActivity: false,
  );
  final sim = MockSimulation.instant();
  final api = ApiClient(
    baseUrl: 'http://host:8000',
    client: MockClient((request) async {
      calls.add('${request.method} ${request.url.path}');
      final path = request.url.path;
      http.Response ok(Object body, [int code = 200]) =>
          http.Response.bytes(utf8.encode(jsonEncode(body)), code);
      if (path == '/api/inspections') return ok([_inspection()]);
      if (path == '/api/inspections/$_ins') return ok(_inspection());
      if (path.endsWith('/incidents')) return ok([_incident()]);
      if (path.endsWith('/observations')) return ok(<Object>[]);
      if (path.endsWith('/report')) {
        if (postThenGets.isEmpty) return http.Response('{}', 404);
        final body = postThenGets[min(next, postThenGets.length - 1)];
        next++;
        return ok(body, request.method == 'POST' ? 202 : 200);
      }
      return http.Response('{}', 404);
    }),
  );
  final inspectionsLocal = MockInspectionRepository(db, sim, () => _now);
  final inspections = RemoteInspectionRepository(
    api,
    db,
    inspectionsLocal,
    (_) async => (kitId: 'K', supervisor: 'S', projectName: 'P'),
  );
  final incidents = RemoteIncidentRepository(
    api,
    db,
    MockIncidentRepository(db, sim, () => _now),
    inspections,
  );
  final repo = RemoteReportRepository(
    api,
    db,
    MockReportRepository(db, sim, () => _now),
    incidents,
    inspections,
    () => _now,
    wait: (_) async {},
  );
  return _S(repo, calls);
}

void main() {
  test('polls until the draft is ready and maps it', () async {
    final s = await _setup([
      _state('PENDING'),
      _state('RUNNING'),
      _state('DONE'),
    ]);

    final report = await s.repo.generateDraft(_ins);

    expect(s.calls.where((c) => c.endsWith('/report')), [
      'POST /api/inspections/$_ins/report',
      'GET /api/inspections/$_ins/report',
      'GET /api/inspections/$_ins/report',
    ]);
    expect(report.id, 'rep-1');
    expect(report.status, ReportStatus.draft);
    expect(report.simulated, isFalse);
    expect(report.findings.single.incidentId, _inc);
    expect(report.findings.single.decision, FindingDecision.pending);
    final action = report.actions.single;
    expect(action.title, 'Reforzar el uso del casco');
    expect(action.confirmed, isFalse);
    expect(action.severity, IncidentSeverity.critical);
  });

  test('a failed generation surfaces the server message', () async {
    final s = await _setup([_state('FAILED', error: 'Sin crédito')]);
    await expectLater(
      s.repo.generateDraft(_ins),
      throwsA(isA<AppFailure>().having((e) => e.message, 'm', 'Sin crédito')),
    );
  });

  test('gives up when the draft never finishes', () async {
    final s = await _setup([_state('RUNNING')]);
    await expectLater(s.repo.generateDraft(_ins), throwsA(isA<AppFailure>()));
  });

  test('a saved draft is returned without asking the server again', () async {
    final s = await _setup([_state('DONE')]);
    await s.repo.generateDraft(_ins);
    s.calls.clear();

    expect((await s.repo.generateDraft(_ins)).id, 'rep-1');
    expect((await s.repo.forInspection(_ins))!.id, 'rep-1');
    expect(s.calls, isEmpty);
  });

  test('forInspection returns null while there is no report', () async {
    final s = await _setup([]);
    expect(await s.repo.forInspection(_ins), isNull);
  });

  test('reviewing and approving happen on the phone', () async {
    final s = await _setup([_state('DONE')]);
    final draft = await s.repo.generateDraft(_ins);
    s.calls.clear();

    await s.repo.save(
      draft.copyWith(
        findings: [
          draft.findings.single.withDecision(FindingDecision.confirmed),
        ],
      ),
    );
    final approved = await s.repo.approve(draft.id);

    expect(approved.isApproved, isTrue);
    expect(s.calls, isEmpty);
  });
}
