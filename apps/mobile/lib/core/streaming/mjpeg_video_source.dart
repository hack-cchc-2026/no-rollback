import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:http/http.dart' as http;
import 'package:obravision_mobile/core/streaming/live_video_source.dart';
import 'package:obravision_mobile/core/streaming/mjpeg_frame_parser.dart';

/// Reads the processed MJPEG stream of the Vision Worker
/// (`http://<ip>:8001/streams/<sessionId>/processed`).
class MjpegVideoSource implements LiveVideoSource {
  MjpegVideoSource(
    this.url, {
    http.Client Function()? clientFactory,
    this.stallAfter = const Duration(seconds: 4),
    this.connectTimeout = const Duration(seconds: 6),
    this.baseRetryDelay = const Duration(seconds: 1),
    this.maxRetryDelay = const Duration(seconds: 16),
  }) : _clientFactory = clientFactory ?? http.Client.new;

  final Uri url;
  final Duration stallAfter;
  final Duration connectTimeout;
  final Duration baseRetryDelay;
  final Duration maxRetryDelay;
  final http.Client Function() _clientFactory;

  final _status = ValueNotifier(VideoStatus.disconnected);
  final _frame = ValueNotifier<ImageProvider?>(null);
  final _parser = MjpegFrameParser();

  http.Client? _client;
  StreamSubscription<List<int>>? _subscription;
  Timer? _stallTimer;
  Timer? _retryTimer;
  var _attempt = 0;
  var _running = false;
  var _disposed = false;

  @override
  ValueListenable<VideoStatus> get status => _status;

  @override
  ValueListenable<ImageProvider?> get frame => _frame;

  @override
  bool get isSimulated => false;

  @override
  Future<void> start() async {
    if (_disposed || _running) return;
    _running = true;
    _attempt = 0;
    await _connect();
  }

  Future<void> _connect() async {
    if (!_running || _disposed) return;
    _closeConnection();
    _status.value = VideoStatus.connecting;
    _armStallTimer();
    final client = _clientFactory();
    _client = client;
    try {
      final response = await client
          .send(http.Request('GET', url))
          .timeout(connectTimeout);
      if (!_running || _client != client) return;
      if (response.statusCode != 200) {
        _fail(VideoStatus.error);
        return;
      }
      _parser.reset();
      _subscription = response.stream.listen(
        _onChunk,
        onError: (_) => _fail(VideoStatus.error),
        onDone: () => _fail(VideoStatus.disconnected),
        cancelOnError: true,
      );
    } on Object {
      if (_running && _client == client) _fail(VideoStatus.error);
    }
  }

  void _onChunk(List<int> chunk) {
    final frames = _parser.add(chunk);
    if (frames.isEmpty) return;
    _attempt = 0;
    _replaceFrame(MemoryImage(frames.last));
    _status.value = VideoStatus.live;
    _armStallTimer();
  }

  void _replaceFrame(ImageProvider next) {
    final previous = _frame.value;
    _frame.value = next;
    if (previous != null) PaintingBinding.instance.imageCache.evict(previous);
  }

  void _armStallTimer() {
    _stallTimer?.cancel();
    _stallTimer = Timer(stallAfter, () {
      if (!_running) return;
      _fail(VideoStatus.stalled);
    });
  }

  /// Drops the signal (never keeps the last frame) and retries with a growing
  /// delay.
  void _fail(VideoStatus reason) {
    if (!_running || _disposed) return;
    _closeConnection();
    _stallTimer?.cancel();
    _frame.value = null;
    _status.value = reason;
    final seconds = baseRetryDelay.inMilliseconds * pow(2, _attempt);
    final delay = Duration(
      milliseconds: min(seconds.toInt(), maxRetryDelay.inMilliseconds),
    );
    _attempt++;
    _retryTimer?.cancel();
    _retryTimer = Timer(delay, _connect);
  }

  void _closeConnection() {
    unawaited(_subscription?.cancel());
    _subscription = null;
    _client?.close();
    _client = null;
  }

  @override
  Future<void> stop() async {
    _running = false;
    _retryTimer?.cancel();
    _stallTimer?.cancel();
    _closeConnection();
    _parser.reset();
    if (_disposed) return;
    _frame.value = null;
    _status.value = VideoStatus.disconnected;
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    await stop();
    _disposed = true;
    _status.dispose();
    _frame.dispose();
  }
}
