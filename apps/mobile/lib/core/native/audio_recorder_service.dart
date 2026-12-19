import 'package:record/record.dart';

class RecordedAudio {
  const RecordedAudio({required this.path, required this.duration});

  final String path;
  final Duration duration;
}

/// Explicit voice recording: it only captures between [start] and [stop].
abstract interface class AudioRecorderService {
  bool get isRecording;

  Future<void> start(String path);

  /// Returns null when nothing was being recorded.
  Future<RecordedAudio?> stop();

  /// Stops and discards the recording.
  Future<void> cancel();

  /// Releases the microphone.
  Future<void> dispose();
}

class PluginAudioRecorderService implements AudioRecorderService {
  final AudioRecorder _recorder = AudioRecorder();
  final Stopwatch _clock = Stopwatch();
  bool _recording = false;

  @override
  bool get isRecording => _recording;

  @override
  Future<void> start(String path) async {
    if (_recording) return;
    // Voice does not need stereo or a high bitrate.
    await _recorder.start(
      const RecordConfig(numChannels: 1, bitRate: 64000, sampleRate: 22050),
      path: path,
    );
    _recording = true;
    _clock
      ..reset()
      ..start();
  }

  @override
  Future<RecordedAudio?> stop() async {
    if (!_recording) return null;
    _recording = false;
    _clock.stop();
    final path = await _recorder.stop();
    if (path == null) return null;
    return RecordedAudio(path: path, duration: _clock.elapsed);
  }

  @override
  Future<void> cancel() async {
    if (!_recording) return;
    _recording = false;
    _clock.stop();
    await _recorder.cancel();
  }

  @override
  Future<void> dispose() async {
    _recording = false;
    await _recorder.dispose();
  }
}
