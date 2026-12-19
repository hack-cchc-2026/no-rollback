import 'package:flutter/painting.dart';
import 'package:flutter/foundation.dart';

enum VideoStatus { connecting, live, stalled, disconnected, error }

/// A source of live video frames. The UI only depends on this contract, so an
/// MJPEG client can later be replaced by WebRTC without touching screens.
abstract interface class LiveVideoSource {
  ValueListenable<VideoStatus> get status;

  /// The latest frame, or null when there is no live signal. A stale frame is
  /// never kept: when the signal is lost this goes back to null.
  ValueListenable<ImageProvider?> get frame;

  /// True when frames are not coming from the Vision Worker.
  bool get isSimulated;

  /// Opens the connection. Safe to call again after [stop].
  Future<void> start();

  /// Closes the connection and releases the network client.
  Future<void> stop();

  /// Stops and frees the listenables. The source cannot be used afterwards.
  Future<void> dispose();
}
