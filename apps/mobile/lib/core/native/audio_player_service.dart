import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

enum PlaybackStatus { idle, playing, paused }

/// Plays one local recording at a time.
abstract interface class AudioPlayerService {
  ValueListenable<PlaybackStatus> get status;

  /// The file being played or paused, if any.
  String? get currentPath;

  /// Playback position of [currentPath].
  ValueListenable<Duration> get position;

  /// Length of [currentPath]; zero until it is known.
  ValueListenable<Duration> get duration;

  double get speed;

  Future<void> play(String path);
  Future<void> pause();
  Future<void> stop();

  /// Jumps inside the loaded file; ignored when nothing is loaded.
  Future<void> seek(Duration position);

  /// 1.0 is normal speed.
  Future<void> setSpeed(double speed);

  /// Releases the player.
  Future<void> dispose();
}

class PluginAudioPlayerService implements AudioPlayerService {
  PluginAudioPlayerService() {
    _player.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed) {
        _current = null;
        _status.value = PlaybackStatus.idle;
        _position.value = Duration.zero;
        unawaited(_player.pause());
        unawaited(_player.seek(Duration.zero));
      }
    });
    _player.positionStream.listen((value) => _position.value = value);
    _player.durationStream.listen((value) {
      if (value != null) _duration.value = value;
    });
  }

  final AudioPlayer _player = AudioPlayer();
  final _status = ValueNotifier(PlaybackStatus.idle);
  final _position = ValueNotifier(Duration.zero);
  final _duration = ValueNotifier(Duration.zero);
  String? _current;

  @override
  ValueListenable<PlaybackStatus> get status => _status;

  @override
  String? get currentPath => _current;

  @override
  ValueListenable<Duration> get position => _position;

  @override
  ValueListenable<Duration> get duration => _duration;

  @override
  double get speed => _player.speed;

  @override
  Future<void> play(String path) async {
    if (_current != path) {
      await _player.setFilePath(path);
      _current = path;
    }
    _status.value = PlaybackStatus.playing;
    await _player.play();
  }

  @override
  Future<void> pause() async {
    await _player.pause();
    if (_current != null) _status.value = PlaybackStatus.paused;
  }

  @override
  Future<void> stop() async {
    await _player.stop();
    _current = null;
    _status.value = PlaybackStatus.idle;
  }

  @override
  Future<void> seek(Duration position) async {
    if (_current != null) await _player.seek(position);
  }

  @override
  Future<void> setSpeed(double speed) => _player.setSpeed(speed);

  @override
  Future<void> dispose() async {
    await _player.dispose();
    _status.dispose();
    _position.dispose();
    _duration.dispose();
  }
}
