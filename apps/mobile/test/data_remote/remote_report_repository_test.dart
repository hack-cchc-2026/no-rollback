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
  _S(this.repo, this.calls, this.requests);
  final RemoteReportRepository repo;
  final List<String> calls;
  final List<http.Request> requests;
}

Future<_S> _setup(
  List<Map<String, dynamic>> postThenGets, {
  http.Response? Function(http.Request)? extra,
}) async {
  final calls = <String>[];
  final requests = <http.Request>[];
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
      requests.add(request);
      final path = request.url.path;
      final custom = extra?.call(request);
      if (custom != null) return custom;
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
  return _S(repo, calls, requests);
}

void main() {
  test('polls until the draft is ready and maps it', () async {
    final s = await _setup([
      _state('PENDING'),
      _state('RUNNING'),
      _state('DONE'),
    ]);

    final report = await s.repo.generateDraft(_ins);

    // The first GET looks for a report that already exists.
    expect(s.calls.where((c) => c.endsWith('/report')), [
      'GET /api/inspections/$_ins/report',
      'POST /api/inspections/$_ins/report',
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

  test(
    'a report the server already has is opened without generating',
    () async {
      final s = await _setup([_state('DONE')]);
      final report = await s.repo.generateDraft(_ins);
      expect(report.id, 'rep-1');
      expect(
        s.calls.where((c) => c.startsWith('POST') && c.endsWith('/report')),
        isEmpty,
      );
    },
  );

  test('regenerating asks the server for a new report', () async {
    final s = await _setup([_state('DONE')]);
    await s.repo.generateDraft(_ins);

    final report = await s.repo.regenerate(_ins);

    expect(report.id, 'rep-1');
    expect(
      s.calls.where((c) => c.startsWith('POST') && c.endsWith('/report')),
      hasLength(1),
    );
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

  Map<String, dynamic> after({
    int version = 2,
    String status = 'DRAFT',
    List<Map<String, dynamic>>? items,
  }) => {
    'generation': 'DONE',
    'error': null,
    'report': {
      'id': 'rep-1',
      'title': 'Informe',
      'summary': 'Resumen corregido',
      'status': status,
      'version': version,
      'approvedAt': status == 'APPROVED' ? '2026-12-19T12:00:00Z' : null,
      'items':
          items ??
          [
            {
              'id': 'it-1',
              'incidentId': _inc,
              'position': 1,
              'description': 'Sin casco',
              'recommendation': 'Reforzar el uso del casco',
              'source': 'AI',
            },
          ],
    },
  };

  test('saving sends the review, then the full corrected report', () async {
    final s = await _setup(
      [_state('DONE')],
      extra: (r) {
        if (r.method == 'PATCH') return http.Response('{}', 200);
        if (r.method == 'PUT') {
          return http.Response(jsonEncode(after()), 200);
        }
        return null;
      },
    );
    final draft = await s.repo.generateDraft(_ins);
    s.requests.clear();

    final saved = await s.repo.save(
      draft.copyWith(
        summary: 'Resumen corregido',
        findings: [
          draft.findings.single.withDecision(FindingDecision.confirmed),
        ],
      ),
    );

    final patch = s.requests.firstWhere((r) => r.method == 'PATCH');
    expect(patch.url.path, '/api/incidents/$_inc');
    expect(jsonDecode(patch.body), {'reviewStatus': 'CONFIRMED'});
    final put = s.requests.firstWhere((r) => r.method == 'PUT');
    expect(put.url.path, '/api/inspections/$_ins/report');
    final body = jsonDecode(put.body) as Map<String, dynamic>;
    expect(body['version'], 1);
    expect(body['summary'], 'Resumen corregido');
    final items = body['items'] as List;
    expect(items, hasLength(2));
    final item = items.first as Map<String, dynamic>;
    expect(item['id'], 'it-1');
    expect((items.last as Map)['severity'], 'WARNING');
    expect(item['recommendation'], 'Reforzar el uso del casco');
    expect(item['severity'], 'CRITICAL');
    // The server's new version is kept for the next call.
    expect(saved.remote!.version, 2);
    expect(saved.findings.single.decision, FindingDecision.confirmed);
  });

  test('a discarded finding is dismissed and left out of the list', () async {
    final s = await _setup(
      [_state('DONE')],
      extra: (r) {
        if (r.method == 'PATCH') return http.Response('{}', 200);
        if (r.method == 'PUT') {
          return http.Response(jsonEncode(after(items: [])), 200);
        }
        return null;
      },
    );
    final draft = await s.repo.generateDraft(_ins);
    s.requests.clear();
    await s.repo.save(
      draft.copyWith(
        findings: [
          draft.findings.single.withDecision(FindingDecision.discarded),
        ],
      ),
    );
    final patch = s.requests.firstWhere((r) => r.method == 'PATCH');
    expect(jsonDecode(patch.body), {'reviewStatus': 'DISMISSED'});
    final put = s.requests.firstWhere((r) => r.method == 'PUT');
    final ids = [
      for (final i in (jsonDecode(put.body) as Map)['items'] as List)
        (i as Map)['id'],
    ];
    expect(ids, ['it-2']);
  });

  test('a removed suggested action is sent without recommendation', () async {
    final s = await _setup(
      [_state('DONE')],
      extra: (r) =>
          r.method == 'PUT' ? http.Response(jsonEncode(after()), 200) : null,
    );
    final draft = await s.repo.generateDraft(_ins);
    s.requests.clear();
    await s.repo.save(draft.copyWith(actions: []));
    final put = s.requests.firstWhere((r) => r.method == 'PUT');
    final item = ((jsonDecode(put.body) as Map)['items'] as List).first as Map;
    expect(item['recommendation'], isNull);
  });

  test(
    'approving saves first and sends the version the server returned',
    () async {
      final s = await _setup(
        [_state('DONE')],
        extra: (r) {
          if (r.method == 'PATCH') return http.Response('{}', 200);
          if (r.method == 'PUT') {
            return http.Response(jsonEncode(after(version: 4)), 200);
          }
          if (r.url.path.endsWith('/approve')) {
            return http.Response(
              jsonEncode(after(version: 5, status: 'APPROVED')),
              200,
            );
          }
          return null;
        },
      );
      final draft = await s.repo.generateDraft(_ins);
      await s.repo.save(
        draft.copyWith(
          findings: [
            draft.findings.single.withDecision(FindingDecision.confirmed),
          ],
        ),
      );
      s.requests.clear();

      final approved = await s.repo.approve(draft.id);

      final order = s.requests.map((r) => '${r.method} ${r.url.path}').toList();
      expect(order.last, 'POST /api/inspections/$_ins/report/approve');
      expect(order, contains('PUT /api/inspections/$_ins/report'));
      expect(jsonDecode(s.requests.last.body), {'version': 4});
      expect(approved.isApproved, isTrue);
      expect(approved.approvedAt, isNotNull);
      expect(
        await s.repo.get(draft.id),
        isA<Report>().having((r) => r.isApproved, 'approved', isTrue),
      );
    },
  );

  test(
    'approving with findings still pending never calls the server',
    () async {
      final s = await _setup([_state('DONE')]);
      final draft = await s.repo.generateDraft(_ins);
      s.requests.clear();
      await expectLater(s.repo.approve(draft.id), throwsA(isA<AppFailure>()));
      expect(s.requests, isEmpty);
    },
  );

  test('a 409 on save explains that the report changed', () async {
    final s = await _setup([
      _state('DONE'),
    ], extra: (r) => r.method == 'PUT' ? http.Response('{}', 409) : null);
    final draft = await s.repo.generateDraft(_ins);
    await expectLater(
      s.repo.save(draft),
      throwsA(
        isA<AppFailure>().having((e) => e.message, 'm', contains('cambió')),
      ),
    );
  });

  test('a report without server data is saved on the phone only', () async {
    final s = await _setup([_state('DONE')]);
    final draft = await s.repo.generateDraft(_ins);
    final local = Report(
      id: 'REP-x',
      inspectionId: draft.inspectionId,
      status: ReportStatus.draft,
      summary: 's',
      supervisorNotes: '',
      findings: const [],
      actions: const [],
      generatedAt: _now,
    );
    await expectLater(s.repo.save(local), throwsA(isA<AppFailure>()));
    expect(
      s.requests.where((r) => r.method != 'GET' && r.method != 'POST'),
      isEmpty,
    );
  });
}
