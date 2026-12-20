import 'dart:io';

import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/core/network/api_client.dart';
import 'package:obravision_mobile/data_mock/mock_database.dart';
import 'package:obravision_mobile/data_mock/mock_inspection_repository.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';
import 'package:obravision_mobile/features/inspection/data/inspection_repository.dart';
import 'package:obravision_mobile/features/inspection/models/camera_source.dart';
import 'package:obravision_mobile/features/inspection/models/corrective_action.dart';
import 'package:obravision_mobile/features/inspection/models/evidence.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';
import 'package:obravision_mobile/features/inspection/models/observation.dart';

/// Who runs the inspection. The backend needs these on creation.
typedef InspectionContext =
    Future<({String kitId, String supervisor, String projectName})> Function(
      String projectId,
    );

/// Inspections come from the API. Observations, evidence and actions have no
/// endpoint yet, so they stay on the phone: every inspection read from the
/// API is mirrored into the local database so those records can attach to it.
class RemoteInspectionRepository implements InspectionRepository {
  RemoteInspectionRepository(
    this._api,
    this._db,
    this._local,
    this._context, {
    Future<void> Function(Duration) wait = _delay,
    // A named parameter cannot be private.
    // ignore: prefer_initializing_formals
  }) : _wait = wait;

  /// Closing an inspection makes the server finish the video, recover the
  /// incidents and queue the transcriptions before it answers.
  static const finishTimeout = Duration(seconds: 90);
  static const closePollEvery = Duration(seconds: 2);
  static const closePolls = 30;

  static Future<void> _delay(Duration d) => Future<void>.delayed(d);

  final Future<void> Function(Duration) _wait;

  final ApiClient _api;
  final MockDatabase _db;
  final MockInspectionRepository _local;
  final InspectionContext _context;

  @override
  Future<List<Inspection>> list() async {
    final json = await _api.get('/api/inspections', query: {'limit': '100'});
    final fetched = [
      for (final item in json! as List<dynamic>)
        inspectionFromApi(item as Map<String, dynamic>),
    ];
    // Mirrored ones carry the camera chosen when each was created.
    final items = [for (final i in fetched) await _mirror(i)]
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return items;
  }

  @override
  Future<Inspection?> get(String id) async {
    try {
      final json = await _api.get('/api/inspections/$id');
      return await _mirror(inspectionFromApi(json! as Map<String, dynamic>));
    } on AppFailure catch (e) {
      if (e.kind == FailureKind.notFound) return null;
      rethrow;
    }
  }

  @override
  Future<Inspection?> findActive() async {
    for (final inspection in await list()) {
      if (!inspection.isFinished) return inspection;
    }
    return null;
  }

  @override
  Future<Inspection> create(NewInspection draft) async {
    final id = draft.retryOf ?? await _createOnServer(draft);
    final Object? started;
    try {
      started = await _api.post(
        '/api/inspections/$id/start',
        body: {'source': draft.source.apiValue},
      );
    } on AppFailure catch (failure) {
      if (failure.kind != FailureKind.server) rethrow;
      throw StartFailure(
        'No se pudo abrir la ${draft.source.label.toLowerCase()}',
        inspectionId: id,
        source: draft.source,
      );
    }
    return _mirror(
      inspectionFromApi(started! as Map<String, dynamic>),
      source: draft.source,
    );
  }

  Future<String> _createOnServer(NewInspection draft) async {
    final who = await _context(draft.projectId);
    final created = await _api.post(
      '/api/inspections',
      body: {
        'kitId': who.kitId,
        'project': who.projectName,
        'sector': draft.sector,
        'supervisor': who.supervisor,
      },
    );
    return (created! as Map<String, dynamic>)['id'] as String;
  }

  @override
  Future<Inspection> finish(String id) async {
    try {
      final json = await _api.post(
        '/api/inspections/$id/stop',
        wait: finishTimeout,
      );
      return await _mirror(inspectionFromApi(json! as Map<String, dynamic>));
    } on AppFailure catch (failure) {
      if (failure.kind != FailureKind.offline) rethrow;
      // The answer may have been lost after the server closed it.
      final closed = await _awaitClosed(id);
      if (closed != null) return closed;
      rethrow;
    }
  }

  Future<Inspection?> _awaitClosed(String id) async {
    for (var i = 0; i < closePolls; i++) {
      try {
        final current = await get(id);
        if (current != null && current.isFinished) return current;
      } on AppFailure {
        // Still unreachable: keep trying until the limit.
      }
      await _wait(closePollEvery);
    }
    return null;
  }

  @override
  Future<Inspection> pause(String id) async => throw const AppFailure(
    'La pausa todavía no está disponible en el servidor',
  );

  @override
  Future<Inspection> resume(String id) => pause(id);

  @override
  Future<Inspection> changeSource(String id, CameraSource source) async =>
      throw const AppFailure(
        'El servidor no cambia de cámara con la inspección en curso: '
        'finalízala y crea otra',
      );

  /// The API does not say which camera an inspection uses, so the one chosen
  /// when it was created is kept across every later read.
  Future<Inspection> _mirror(Inspection fetched, {CameraSource? source}) async {
    var kept = source == null ? fetched : fetched.withSource(source);
    await _db.mutate((data) {
      final index = data.inspections.indexWhere((i) => i.id == fetched.id);
      if (index == -1) {
        data.inspections.add(kept);
      } else {
        if (source == null) {
          kept = fetched.withSource(data.inspections[index].source);
        }
        data.inspections[index] = kept;
      }
    });
    return kept;
  }

  /// Local records of an inspection created on this phone use `INS-` ids;
  /// everything read from the API has a UUID.
  bool _onServer(String id) => !id.startsWith('INS-') && !id.startsWith('OBS-');

  @override
  Future<List<Observation>> observations(String inspectionId) async {
    if (!_onServer(inspectionId)) return _local.observations(inspectionId);
    try {
      final json = await _api.get(
        '/api/inspections/$inspectionId/observations',
      );
      final saved = {
        for (final o in await _local.observations(inspectionId)) o.id: o,
      };
      final fromServer = [
        for (final item in json! as List<dynamic>)
          observationFromApi(
            item as Map<String, dynamic>,
            audioPath: saved[item['id']]?.audioPath,
          ),
      ];
      await _db.mutate((data) {
        data.observations
          ..removeWhere((o) => fromServer.any((f) => f.id == o.id))
          ..addAll(fromServer);
      });
      return await _local.observations(inspectionId);
    } on AppFailure catch (e) {
      // Without a connection the phone shows what it already has.
      if (e.kind == FailureKind.notFound) rethrow;
      return await _local.observations(inspectionId);
    }
  }

  @override
  Future<Observation> addObservation({
    required String inspectionId,
    required String text,
    String? audioPath,
    Duration? audioDuration,
    bool transcriptSimulated = false,
  }) async {
    if (!_onServer(inspectionId)) {
      return _local.addObservation(
        inspectionId: inspectionId,
        text: text,
        audioPath: audioPath,
        audioDuration: audioDuration,
        transcriptSimulated: transcriptSimulated,
      );
    }
    // A placeholder transcript is not what the supervisor wrote: only the
    // audio goes up and the server transcribes it.
    final typed = transcriptSimulated ? '' : text.trim();
    final audio = audioPath != null && File(audioPath).existsSync()
        ? audioPath
        : null;
    if (typed.isEmpty && audio == null) {
      throw const AppFailure('Escribe o graba la observación primero');
    }
    final json = await _api.postMultipart(
      '/api/inspections/$inspectionId/observations',
      fields: {
        if (typed.isNotEmpty) 'text': typed,
        if (audio != null && audioDuration != null)
          'durationMs': '${audioDuration.inMilliseconds}',
      },
      files: [if (audio != null) UploadFile('audio', audio)],
    );
    final saved = observationFromApi(
      json! as Map<String, dynamic>,
      audioPath: audio,
      audioDuration: audioDuration,
    );
    await _db.mutate((data) => data.observations.add(saved));
    // The agent still needs words to work with while the server transcribes.
    return saved.text.isEmpty && transcriptSimulated
        ? saved.withPlaceholder(text)
        : saved;
  }

  @override
  Future<Observation> editObservation(String id, String text) async {
    if (_onServer(id)) {
      final json = await _api.patch(
        '/api/observations/$id',
        body: {'text': text},
      );
      final index = _db.data.observations.indexWhere((o) => o.id == id);
      final updated = observationFromApi(
        json! as Map<String, dynamic>,
        audioPath: index < 0 ? null : _db.data.observations[index].audioPath,
      );
      await _db.mutate((data) {
        if (index < 0) {
          data.observations.add(updated);
        } else {
          data.observations[index] = updated;
        }
      });
      return updated;
    }
    return _local.editObservation(id, text);
  }

  @override
  Future<Observation> retryTranscription(String id) async {
    if (!_onServer(id)) return _local.retryTranscription(id);
    await _api.post('/api/observations/$id/transcription');
    final index = _db.data.observations.indexWhere((o) => o.id == id);
    if (index < 0) throw const AppFailure('Observación no encontrada');
    final pending = _db.data.observations[index].asPending();
    await _db.mutate((data) => data.observations[index] = pending);
    return pending;
  }

  @override
  Future<List<Evidence>> evidence(String inspectionId) async {
    final items = await _local.evidence(inspectionId);
    if (!_onServer(inspectionId)) return items;
    // Photos that could not go up earlier get another try.
    return [for (final item in items) await _upload(item)];
  }

  @override
  Future<Evidence> addEvidence({
    required String inspectionId,
    required EvidenceKind kind,
    required String path,
    String? incidentId,
    bool unprotectedFaces = false,
  }) async {
    final saved = await _local.addEvidence(
      inspectionId: inspectionId,
      kind: kind,
      path: path,
      incidentId: incidentId,
      unprotectedFaces: unprotectedFaces,
    );
    return _onServer(inspectionId) ? _upload(saved) : saved;
  }

  /// Sends a phone photo; the server covers faces before keeping it. When
  /// that fails the photo stays on the phone and goes up on a later read.
  Future<Evidence> _upload(Evidence item) async {
    if (item.kind != EvidenceKind.photo ||
        item.uploaded ||
        item.storage != EvidenceStorage.file ||
        !File(item.path).existsSync()) {
      return item;
    }
    try {
      await _api.postMultipart(
        '/api/inspections/${item.inspectionId}/photos',
        fields: {
          if (item.incidentId != null && _onServer(item.incidentId!))
            'incidentId': item.incidentId!,
        },
        files: [UploadFile('photo', item.path)],
      );
    } on AppFailure {
      return item;
    }
    final done = item.asUploaded();
    await _db.mutate((data) {
      final index = data.evidence.indexWhere((e) => e.id == item.id);
      if (index >= 0) data.evidence[index] = done;
    });
    return done;
  }

  @override
  Future<List<CorrectiveAction>> actions(String inspectionId) =>
      _local.actions(inspectionId);

  @override
  Future<CorrectiveAction> addAction({
    required String inspectionId,
    required String title,
    required String responsible,
    required IncidentSeverity severity,
    String? incidentId,
    DateTime? dueAt,
    bool confirmed = false,
  }) => _local.addAction(
    inspectionId: inspectionId,
    title: title,
    responsible: responsible,
    severity: severity,
    incidentId: incidentId,
    dueAt: dueAt,
    confirmed: confirmed,
  );

  @override
  Future<CorrectiveAction> confirmAction(String id) => _local.confirmAction(id);

  @override
  Future<CorrectiveAction> setActionCompleted(
    String id, {
    required bool value,
  }) => _local.setActionCompleted(id, value: value);
}

/// Maps `ObservationOut`. `text` is null while the audio is transcribed.
Observation observationFromApi(
  Map<String, dynamic> json, {
  String? audioPath,
  Duration? audioDuration,
}) {
  final length = json['audioDurationMs'] as int?;
  return Observation(
    id: json['id'] as String,
    inspectionId: json['inspectionId'] as String,
    text: (json['text'] as String?) ?? '',
    createdAt: DateTime.parse(json['createdAt'] as String).toLocal(),
    audioPath: audioPath,
    audioDuration: length == null
        ? audioDuration
        : Duration(milliseconds: length),
    transcription: switch (json['transcription'] as String?) {
      'PENDING' => TranscriptionStatus.pending,
      'RUNNING' => TranscriptionStatus.running,
      'DONE' => TranscriptionStatus.done,
      'FAILED' => TranscriptionStatus.failed,
      _ => TranscriptionStatus.none,
    },
    transcriptionError: json['transcriptionError'] as String?,
  );
}

/// Maps `InspectionOut` to the app model. The backend has no inspection name,
/// level or camera source, so the name is built from project and sector.
Inspection inspectionFromApi(Map<String, dynamic> json) {
  final project = json['project'] as String;
  final sector = json['sector'] as String;
  final status = switch (json['status'] as String) {
    'STARTING' ||
    'ACTIVE' ||
    'DEGRADED' ||
    'FINALIZING' => InspectionStatus.active,
    _ => InspectionStatus.finished,
  };
  final startedAt = DateTime.parse(
    (json['startedAt'] ?? json['createdAt']) as String,
  ).toLocal();
  final endedAt = json['endedAt'] as String?;
  return Inspection(
    id: json['id'] as String,
    name: '$project · $sector',
    projectId: project,
    projectName: project,
    sector: sector,
    source: CameraSource.helmet,
    status: status,
    startedAt: startedAt,
    endedAt: endedAt == null ? null : DateTime.parse(endedAt).toLocal(),
    streamUrl: json['streamUrl'] as String?,
    videoUrl: json['videoUrl'] as String?,
  );
}
