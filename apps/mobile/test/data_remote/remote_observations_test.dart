import 'dart:convert';
import 'dart:io';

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
import 'package:obravision_mobile/features/inspection/models/evidence.dart';
import 'package:obravision_mobile/features/inspection/models/observation.dart';

const _id = '11111111-1111-1111-1111-111111111111';
const _obs = '22222222-2222-2222-2222-222222222222';

Map<String, dynamic> _inspection() => {
  'id': _id,
  'kitId': 'OV-KIT-001',
  'project': 'Edificio A',
  'sector': 'Piso 2',
  'supervisor': 'Carla',
  'status': 'ACTIVE',
  'createdAt': '2026-12-19T10:00:00Z',
  'startedAt': '2026-12-19T10:01:00Z',
  'endedAt': null,
};

Map<String, dynamic> _observation({
  String? text,
  String? transcription,
  String? error,
  int? audioMs,
}) => {
  'id': _obs,
  'inspectionId': _id,
  'text': text,
  'createdAt': '2026-12-19T10:04:00-03:00',
  'audioUrl': audioMs == null ? null : 'http://host:8000/api/audio/$_obs',
  'audioDurationMs': audioMs,
  'transcription': transcription,
  'transcriptionError': error,
};

class _Env {
  _Env(this.repo, this.calls, this.bodies, this.db);

  final RemoteInspectionRepository repo;
  final List<http.Request> calls;
  final List<String> bodies;
  final MockDatabase db;
}

Future<_Env> _setup(http.Response Function(http.Request) reply) async {
  final calls = <http.Request>[];
  final bodies = <String>[];
  final db = await MockDatabase.open(
    MemoryJsonStore(),
    now: () => DateTime(2026, 12, 19, 11),
  );
  final api = ApiClient(
    baseUrl: 'http://host:8000',
    client: MockClient.streaming((request, stream) async {
      final body = await stream.bytesToString();
      final copy = http.Request(request.method, request.url)..body = body;
      calls.add(copy);
      bodies.add(body);
      final response = reply(copy);
      return http.StreamedResponse(
        Stream.value(response.bodyBytes),
        response.statusCode,
      );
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
  );
  return _Env(repo, calls, bodies, db);
}

http.Response _json(Object body, [int code = 200]) => http.Response(
  jsonEncode(body),
  code,
  headers: {'content-type': 'application/json'},
);

void main() {
  late Directory dir;
  late File audio;
  late File photo;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('obra_test');
    audio = File('${dir.path}/obs.m4a')..writeAsBytesSync([1, 2, 3]);
    photo = File('${dir.path}/foto.jpg')..writeAsBytesSync([9, 9, 9]);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<_Env> env(http.Response Function(http.Request) reply) async {
    final e = await _setup((r) {
      if (r.url.path == '/api/inspections/$_id') return _json(_inspection());
      return reply(r);
    });
    await e.repo.get(_id);
    e.calls.clear();
    e.bodies.clear();
    return e;
  }

  group('observations', () {
    test('a typed note goes up as text and is kept locally', () async {
      final e = await env((_) => _json(_observation(text: 'Falta baranda')));
      final saved = await e.repo.addObservation(
        inspectionId: _id,
        text: '  Falta baranda ',
      );
      expect(e.calls.single.method, 'POST');
      expect(e.calls.single.url.path, '/api/inspections/$_id/observations');
      expect(e.bodies.single, contains('Falta baranda'));
      expect(e.bodies.single, isNot(contains('name="audio"')));
      expect(saved.id, _obs);
      expect(saved.text, 'Falta baranda');
      expect(saved.transcription, TranscriptionStatus.none);
      expect(e.db.data.observations.map((o) => o.id), contains(_obs));
    });

    test('a voice note sends only the audio, never the placeholder', () async {
      final e = await env(
        (_) => _json(_observation(transcription: 'PENDING', audioMs: 4200)),
      );
      final saved = await e.repo.addObservation(
        inspectionId: _id,
        text: 'Texto de ejemplo del teléfono',
        audioPath: audio.path,
        audioDuration: const Duration(milliseconds: 4200),
        transcriptSimulated: true,
      );
      final body = e.bodies.single;
      expect(body, contains('name="audio"'));
      expect(body, contains('name="durationMs"'));
      expect(body, contains('4200'));
      expect(body, isNot(contains('Texto de ejemplo')));
      expect(body, isNot(contains('name="text"')));
      // The agent still gets words; storage keeps the server's empty text.
      expect(saved.text, 'Texto de ejemplo del teléfono');
      expect(saved.transcription.inProgress, isTrue);
      final stored = e.db.data.observations.firstWhere((o) => o.id == _obs);
      expect(stored.text, isEmpty);
      expect(stored.audioPath, audio.path);
    });

    test('refuses an empty observation without calling the server', () async {
      final e = await env((_) => _json({}));
      await expectLater(
        e.repo.addObservation(inspectionId: _id, text: '  '),
        throwsA(isA<AppFailure>()),
      );
      expect(e.calls, isEmpty);
    });

    test('listing merges the server state and keeps the local audio', () async {
      final e = await env((r) {
        if (r.method == 'POST') {
          return _json(_observation(transcription: 'PENDING', audioMs: 1000));
        }
        return _json([
          _observation(
            text: 'Hay un operario sin casco',
            transcription: 'DONE',
          ),
        ]);
      });
      await e.repo.addObservation(
        inspectionId: _id,
        text: '',
        audioPath: audio.path,
        audioDuration: const Duration(seconds: 1),
        transcriptSimulated: true,
      );
      final list = await e.repo.observations(_id);
      expect(list.single.text, 'Hay un operario sin casco');
      expect(list.single.transcription, TranscriptionStatus.done);
      expect(list.single.audioPath, audio.path);
    });

    test('without connection it shows what the phone already has', () async {
      var offline = false;
      final e = await env((r) {
        if (offline) throw http.ClientException('sin red');
        return _json(_observation(text: 'Nota'));
      });
      await e.repo.addObservation(inspectionId: _id, text: 'Nota');
      offline = true;
      final list = await e.repo.observations(_id);
      expect(list.single.text, 'Nota');
    });

    test('correcting the text sends a PATCH', () async {
      final e = await env((r) {
        if (r.method == 'PATCH') return _json(_observation(text: 'Corregido'));
        return _json(_observation(text: 'Original'));
      });
      await e.repo.addObservation(inspectionId: _id, text: 'Original');
      e.calls.clear();
      final edited = await e.repo.editObservation(_obs, 'Corregido');
      expect(e.calls.single.method, 'PATCH');
      expect(e.calls.single.url.path, '/api/observations/$_obs');
      expect(jsonDecode(e.calls.single.body), {'text': 'Corregido'});
      expect(edited.text, 'Corregido');
    });

    test('a failed transcription can be retried', () async {
      final e = await env((r) {
        if (r.url.path.endsWith('/transcription')) {
          return _json(_observation(transcription: 'PENDING'), 202);
        }
        return _json(
          _observation(
            transcription: 'FAILED',
            error: 'No se pudo',
            audioMs: 5,
          ),
        );
      });
      final first = await e.repo.addObservation(
        inspectionId: _id,
        text: '',
        audioPath: audio.path,
        audioDuration: const Duration(milliseconds: 5),
        transcriptSimulated: true,
      );
      expect(first.transcription, TranscriptionStatus.failed);
      expect(first.transcriptionError, 'No se pudo');
      final retried = await e.repo.retryTranscription(_obs);
      expect(e.calls.last.url.path, '/api/observations/$_obs/transcription');
      expect(retried.transcription, TranscriptionStatus.pending);
    });

    test('records of a local inspection never reach the network', () async {
      final e = await env((_) => _json({}));
      final seeded = e.db.data.inspections.first.id;
      expect(seeded, startsWith('INS-'));
      await e.repo.addObservation(inspectionId: seeded, text: 'Local');
      expect(e.calls, isEmpty);
    });
  });

  group('photos', () {
    test('a phone photo is uploaded and marked as sent', () async {
      final e = await env((_) => _json({'id': 'p1'}, 201));
      final item = await e.repo.addEvidence(
        inspectionId: _id,
        kind: EvidenceKind.photo,
        path: photo.path,
        incidentId: '33333333-3333-3333-3333-333333333333',
      );
      expect(e.calls.single.url.path, '/api/inspections/$_id/photos');
      expect(e.bodies.single, contains('name="photo"'));
      expect(e.bodies.single, contains('name="incidentId"'));
      expect(item.uploaded, isTrue);
    });

    test('with a 503 the photo stays and goes up on the next read', () async {
      var up = false;
      final e = await env(
        (_) => up ? _json({'id': 'p1'}, 201) : _json({}, 503),
      );
      final item = await e.repo.addEvidence(
        inspectionId: _id,
        kind: EvidenceKind.photo,
        path: photo.path,
      );
      expect(item.uploaded, isFalse);
      expect(
        e.db.data.evidence.firstWhere((x) => x.inspectionId == _id).uploaded,
        isFalse,
      );

      up = true;
      final again = await e.repo.evidence(_id);
      expect(again.single.uploaded, isTrue);
      expect(
        e.db.data.evidence.firstWhere((x) => x.inspectionId == _id).uploaded,
        isTrue,
      );
    });

    test('videos and missing files are not uploaded', () async {
      final e = await env((_) => _json({}, 201));
      await e.repo.addEvidence(
        inspectionId: _id,
        kind: EvidenceKind.video,
        path: photo.path,
        unprotectedFaces: true,
      );
      await e.repo.addEvidence(
        inspectionId: _id,
        kind: EvidenceKind.photo,
        path: '${dir.path}/no-existe.jpg',
      );
      expect(e.calls, isEmpty);
    });
  });
}
