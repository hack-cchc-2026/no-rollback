import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/core/network/api_client.dart';
import 'package:obravision_mobile/core/persistence/json_store.dart';
import 'package:obravision_mobile/data_mock/mock_database.dart';
import 'package:obravision_mobile/data_mock/mock_inspection_repository.dart';
import 'package:obravision_mobile/data_mock/mock_simulation.dart';
import 'package:obravision_mobile/data_remote/remote_inspection_repository.dart';
import 'package:obravision_mobile/features/inspection/data/inspection_repository.dart';
import 'package:obravision_mobile/features/inspection/models/camera_source.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';

const _id = '11111111-1111-1111-1111-111111111111';

Map<String, dynamic> _out(String status, {String? endedAt}) => {
  'id': _id,
  'kitId': 'OV-KIT-001',
  'project': 'Edificio A',
  'sector': 'Piso 2',
  'supervisor': 'Carla',
  'status': status,
  'createdAt': '2026-12-19T10:00:00Z',
  'startedAt': '2026-12-19T10:01:00Z',
  'endedAt': endedAt,
  'streamUrl': null,
  'videoUrl': null,
};

Future<
  ({RemoteInspectionRepository repo, List<http.Request> calls, MockDatabase db})
>
_setup(http.Response Function(http.Request) reply) async {
  final calls = <http.Request>[];
  final db = await MockDatabase.open(
    MemoryJsonStore(),
    now: () => DateTime(2026, 12, 19, 11),
  );
  final api = ApiClient(
    baseUrl: 'http://host:8000',
    client: MockClient((request) async {
      calls.add(request);
      return reply(request);
    }),
  );
  final local = MockInspectionRepository(
    db,
    MockSimulation.instant(),
    () => DateTime(2026, 12, 19, 11),
  );
  final repo = RemoteInspectionRepository(
    api,
    db,
    local,
    (_) async =>
        (kitId: 'OV-KIT-001', supervisor: 'Carla', projectName: 'Edificio A'),
    wait: (_) async {},
  );
  return (repo: repo, calls: calls, db: db);
}

http.Response _json(Object body, [int code = 200]) =>
    http.Response(jsonEncode(body), code);

void main() {
  test('create posts the kit data, then starts the inspection', () async {
    final s = await _setup((request) {
      if (request.url.path.endsWith('/start')) return _json(_out('ACTIVE'));
      return _json(_out('CREATED'), 201);
    });

    final created = await s.repo.create(
      const NewInspection(
        name: 'Ronda',
        projectId: 'p1',
        sector: 'Piso 2',
        source: CameraSource.helmet,
      ),
    );

    expect(s.calls.map((c) => '${c.method} ${c.url.path}'), [
      'POST /api/inspections',
      'POST /api/inspections/$_id/start',
    ]);
    expect(jsonDecode(s.calls.first.body), {
      'kitId': 'OV-KIT-001',
      'project': 'Edificio A',
      'sector': 'Piso 2',
      'supervisor': 'Carla',
    });
    expect(created.id, _id);
    expect(created.status, InspectionStatus.active);
    expect(created.name, 'Edificio A · Piso 2');
  });

  test('a lost answer to stop is confirmed against the server', () async {
    var reads = 0;
    final s = await _setup((request) {
      if (request.url.path.endsWith('/stop')) {
        throw http.ClientException('connection closed');
      }
      reads++;
      return _json(_out(reads < 3 ? 'FINALIZING' : 'FINISHED'));
    });

    final finished = await s.repo.finish(_id);

    expect(finished.status, InspectionStatus.finished);
    expect(reads, 3);
  });

  test('finish gives up when the server never closes it', () async {
    final s = await _setup((request) {
      if (request.url.path.endsWith('/stop')) {
        throw http.ClientException('connection closed');
      }
      return _json(_out('FINALIZING'));
    });

    await expectLater(s.repo.finish(_id), throwsA(isA<AppFailure>()));
  });

  test('a failed start is reported and not hidden', () async {
    final s = await _setup((request) {
      if (request.url.path.endsWith('/start')) return http.Response('{}', 503);
      return _json(_out('CREATED'), 201);
    });

    await expectLater(
      s.repo.create(
        const NewInspection(
          name: 'x',
          projectId: 'p1',
          sector: 'Piso 2',
          source: CameraSource.helmet,
        ),
      ),
      throwsA(isA<AppFailure>()),
    );
  });

  NewInspection draft(CameraSource source, {String? retryOf}) => NewInspection(
    name: 'Ronda',
    projectId: 'p1',
    sector: 'Piso 2',
    source: source,
    retryOf: retryOf,
  );

  test('start tells the server which camera was chosen', () async {
    for (final (source, expected) in [
      (CameraSource.helmet, 'esp32'),
      (CameraSource.phone, 'push'),
    ]) {
      final s = await _setup((request) {
        if (request.url.path.endsWith('/start')) return _json(_out('ACTIVE'));
        return _json(_out('CREATED'), 201);
      });

      await s.repo.create(draft(source));

      expect(jsonDecode(s.calls.last.body), {'source': expected});
    }
  });

  test('the chosen camera is kept when the inspection is read again', () async {
    final s = await _setup((request) {
      if (request.url.path.endsWith('/start')) return _json(_out('ACTIVE'));
      if (request.method == 'POST') return _json(_out('CREATED'), 201);
      // The list answers with an array, a single read with one object.
      return request.url.path == '/api/inspections'
          ? _json([_out('ACTIVE')])
          : _json(_out('ACTIVE'));
    });

    final created = await s.repo.create(draft(CameraSource.phone));
    final read = await s.repo.get(_id);
    final listed = await s.repo.list();

    expect(created.source, CameraSource.phone);
    expect(read!.source, CameraSource.phone);
    expect(listed.single.source, CameraSource.phone);
    expect((await s.repo.findActive())!.source, CameraSource.phone);
  });

  test('a start the server cannot make allows another camera', () async {
    var phoneStarts = 0;
    final s = await _setup((request) {
      if (request.url.path.endsWith('/start')) {
        final source = jsonDecode(request.body)['source'];
        if (source == 'esp32') return http.Response('{}', 503);
        phoneStarts++;
        return _json(_out('ACTIVE'));
      }
      return _json(_out('FAILED', endedAt: null), 201);
    });

    final failure = await s.repo
        .create(draft(CameraSource.helmet))
        .then<StartFailure?>((_) => null, onError: (e) => e as StartFailure);

    expect(failure, isNotNull);
    expect(failure!.message, 'No se pudo abrir la cámara del casco');
    expect(failure.inspectionId, _id);
    expect(failure.source, CameraSource.helmet);

    s.calls.clear();
    final started = await s.repo.create(
      draft(CameraSource.phone, retryOf: failure.inspectionId),
    );

    // The same inspection is started again: nothing new is created.
    expect(s.calls.map((c) => '${c.method} ${c.url.path}'), [
      'POST /api/inspections/$_id/start',
    ]);
    expect(phoneStarts, 1);
    expect(started.id, _id);
    expect(started.status, InspectionStatus.active);
    expect(started.source, CameraSource.phone);
  });

  test('a lost connection at start is not blamed on the camera', () async {
    final s = await _setup((request) {
      if (request.url.path.endsWith('/start')) {
        throw http.ClientException('no route');
      }
      return _json(_out('CREATED'), 201);
    });

    await expectLater(
      s.repo.create(draft(CameraSource.helmet)),
      throwsA(
        isA<AppFailure>().having(
          (e) => e is StartFailure,
          'is a start failure',
          false,
        ),
      ),
    );
  });

  test('the server does not switch cameras during an inspection', () async {
    final s = await _setup((_) => _json(_out('ACTIVE')));

    await expectLater(
      s.repo.changeSource(_id, CameraSource.phone),
      throwsA(isA<AppFailure>()),
    );
  });

  test('list maps statuses and orders newest first', () async {
    final older = {..._out('FINISHED', endedAt: '2026-12-19T10:30:00Z')}
      ..['id'] = 'old'
      ..['startedAt'] = '2026-12-18T09:00:00Z';
    final s = await _setup((_) => _json([older, _out('ACTIVE')]));

    final all = await s.repo.list();

    expect(all.map((i) => i.id), [_id, 'old']);
    expect(all.first.status, InspectionStatus.active);
    expect(all.last.isFinished, isTrue);
    expect((await s.repo.findActive())!.id, _id);
    expect(s.calls.first.url.queryParameters['limit'], '100');
  });

  test('get returns null for an unknown id', () async {
    final s = await _setup((_) => http.Response('{}', 404));
    expect(await s.repo.get('nope'), isNull);
  });

  test('finish stops the inspection', () async {
    final s = await _setup(
      (_) => _json(_out('FINISHED', endedAt: '2026-12-19T10:30:00Z')),
    );
    final done = await s.repo.finish(_id);
    expect(s.calls.single.url.path, '/api/inspections/$_id/stop');
    expect(done.isFinished, isTrue);
    expect(done.endedAt, isNotNull);
  });

  test('pause is not offered by the server and says so', () async {
    final s = await _setup((_) => _json(_out('ACTIVE')));
    await expectLater(s.repo.pause(_id), throwsA(isA<AppFailure>()));
    expect(s.calls, isEmpty);
  });

  test('local records attach to a server inspection', () async {
    final observation = {
      'id': '22222222-2222-2222-2222-222222222222',
      'inspectionId': _id,
      'text': 'Falta baranda',
      'createdAt': '2026-12-19T10:04:00Z',
      'transcription': null,
    };
    final s = await _setup((request) {
      if (request.url.path.endsWith('/observations')) {
        return _json(request.method == 'POST' ? observation : [observation]);
      }
      return _json(_out('ACTIVE'));
    });
    await s.repo.get(_id);

    final note = await s.repo.addObservation(
      inspectionId: _id,
      text: 'Falta baranda',
    );

    expect((await s.repo.observations(_id)).single.id, note.id);
  });
}
