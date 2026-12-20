import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:obravision_mobile/app/native_providers.dart';
import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/core/native/audio_player_service.dart';
import 'package:obravision_mobile/core/native/audio_recorder_service.dart';
import 'package:obravision_mobile/core/native/camera_gateway.dart';
import 'package:obravision_mobile/core/native/media_storage.dart';
import 'package:obravision_mobile/core/native/permission_service.dart';

class FakePermissions implements PermissionService {
  FakePermissions({
    this.camera = PermissionResult.granted,
    this.microphone = PermissionResult.granted,
    this.cameraAfterRequest,
    this.microphoneAfterRequest,
  });

  PermissionResult camera;
  PermissionResult microphone;

  /// What a system prompt would answer; null keeps the current value.
  PermissionResult? cameraAfterRequest;
  PermissionResult? microphoneAfterRequest;

  final requests = <AppPermission>[];
  var settingsOpened = 0;

  @override
  Future<PermissionResult> status(AppPermission permission) async =>
      permission == AppPermission.camera ? camera : microphone;

  @override
  Future<PermissionResult> request(AppPermission permission) async {
    requests.add(permission);
    if (permission == AppPermission.camera) {
      camera = cameraAfterRequest ?? camera;
      return camera;
    }
    microphone = microphoneAfterRequest ?? microphone;
    return microphone;
  }

  @override
  Future<bool> openSettings() async {
    settingsOpened++;
    return true;
  }
}

class FakeCameraSession implements CameraSession {
  FakeCameraSession({required this.withAudio});

  final bool withAudio;
  var photos = 0;
  var videosStarted = 0;
  var disposed = false;
  bool _recording = false;

  @override
  Widget buildPreview() => const Center(child: Text('VISTA PREVIA'));

  @override
  bool get isRecordingVideo => _recording;

  @override
  Future<String> takePicture() async => '/tmp/temp-${++photos}.jpg';

  @override
  Future<void> startVideoRecording() async {
    videosStarted++;
    _recording = true;
  }

  @override
  Future<String> stopVideoRecording() async {
    _recording = false;
    return '/tmp/temp-video-$videosStarted.mp4';
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    _recording = false;
  }
}

class FakeCameraGateway implements CameraGateway {
  final sessions = <FakeCameraSession>[];
  String? failure;

  FakeCameraSession get current => sessions.last;

  int get openSessions => sessions.where((s) => !s.disposed).length;

  @override
  Future<CameraSession> open({required bool withAudio}) async {
    if (failure != null) throw AppFailure(failure!);
    final session = FakeCameraSession(withAudio: withAudio);
    sessions.add(session);
    return session;
  }
}

class FakeMediaStorage implements MediaStorage {
  final adopted = <String>[];

  @override
  Future<String> adopt(
    String inspectionId,
    String tempPath,
    String name,
  ) async {
    final path = 'inspections/$inspectionId/media/$name';
    adopted.add(path);
    return path;
  }

  @override
  Future<String> newPath(String inspectionId, String name) async =>
      'inspections/$inspectionId/media/$name';

  @override
  Future<void> delete(String path) async {}
}

class FakeAudioRecorder implements AudioRecorderService {
  var _recording = false;
  var disposed = false;
  var started = 0;
  String? lastPath;
  Duration duration = const Duration(seconds: 12);

  @override
  bool get isRecording => _recording;

  @override
  Future<void> start(String path) async {
    started++;
    lastPath = path;
    _recording = true;
  }

  @override
  Future<RecordedAudio?> stop() async {
    if (!_recording) return null;
    _recording = false;
    return RecordedAudio(path: lastPath!, duration: duration);
  }

  @override
  Future<void> cancel() async => _recording = false;

  @override
  Future<void> dispose() async {
    _recording = false;
    disposed = true;
  }
}

class FakeAudioPlayer implements AudioPlayerService {
  final _status = ValueNotifier(PlaybackStatus.idle);
  final _position = ValueNotifier(Duration.zero);
  final _duration = ValueNotifier(const Duration(seconds: 42));
  String? _path;
  var disposed = false;
  var _speed = 1.0;

  @override
  ValueListenable<PlaybackStatus> get status => _status;

  @override
  ValueListenable<Duration> get position => _position;

  @override
  ValueListenable<Duration> get duration => _duration;

  @override
  double get speed => _speed;

  @override
  Future<void> seek(Duration position) async => _position.value = position;

  @override
  Future<void> setSpeed(double speed) async => _speed = speed;

  @override
  String? get currentPath => _path;

  @override
  Future<void> play(String path) async {
    _path = path;
    _status.value = PlaybackStatus.playing;
  }

  @override
  Future<void> pause() async => _status.value = PlaybackStatus.paused;

  @override
  Future<void> stop() async {
    _path = null;
    _status.value = PlaybackStatus.idle;
  }

  @override
  Future<void> dispose() async => disposed = true;
}

/// All device capabilities replaced by in-memory fakes.
class NativeFakes {
  NativeFakes({FakePermissions? permissions})
    : permissions = permissions ?? FakePermissions();

  final FakePermissions permissions;
  final camera = FakeCameraGateway();
  final storage = FakeMediaStorage();
  final recorders = <FakeAudioRecorder>[];
  final players = <FakeAudioPlayer>[];

  List<Override> get overrides => [
    permissionServiceProvider.overrideWithValue(permissions),
    cameraGatewayProvider.overrideWithValue(camera),
    mediaStorageProvider.overrideWithValue(storage),
    audioRecorderFactoryProvider.overrideWithValue(() {
      final recorder = FakeAudioRecorder();
      recorders.add(recorder);
      return recorder;
    }),
    audioPlayerFactoryProvider.overrideWithValue(() {
      final player = FakeAudioPlayer();
      players.add(player);
      return player;
    }),
  ];
}
