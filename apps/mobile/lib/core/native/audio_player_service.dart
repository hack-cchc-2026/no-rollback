import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

enum PlaybackStatus { idle, playing, paused }

/// Plays one local recording at a time.
abstract interface class AudioPlayerService {
  ValueListenable<PlaybackStatus> get status;

  /// The file being played or paused, if any.
  String? get currentPath;

  Future<void> play(String path);
  Future<void> pause();
  Future<void> stop();

  /// Releases the player.
  Future<void> dispose();
}

class PluginAudioPlayerService implements AudioPlayerService {
  PluginAudioPlayerService() {
    _player.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed) {
        _current = null;
        _status.value = PlaybackStatus.idle;
      }
    });
  }

  final AudioPlayer _player = AudioPlayer();
  final _status = ValueNotifier(PlaybackStatus.idle);
  String? _current;

  @override
  ValueListenable<PlaybackStatus> get status => _status;

  @override
  String? get currentPath => _current;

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
  Future<void> dispose() async {
    await _player.dispose();
    _status.dispose();
  }
}
