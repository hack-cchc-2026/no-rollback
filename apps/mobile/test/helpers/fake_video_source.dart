import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:obravision_mobile/core/streaming/live_video_source.dart';

/// A controllable source that records its lifecycle calls.
class FakeVideoSource implements LiveVideoSource {
  FakeVideoSource({this.isSimulated = false});

  @override
  final bool isSimulated;

  final statusNotifier = ValueNotifier(VideoStatus.disconnected);
  final frameNotifier = ValueNotifier<ImageProvider?>(null);
  var starts = 0;
  var stops = 0;
  var disposed = false;

  @override
  ValueListenable<VideoStatus> get status => statusNotifier;

  @override
  ValueListenable<ImageProvider?> get frame => frameNotifier;

  @override
  Future<void> start() async {
    starts++;
    statusNotifier.value = VideoStatus.connecting;
  }

  @override
  Future<void> stop() async {
    stops++;
    frameNotifier.value = null;
    statusNotifier.value = VideoStatus.disconnected;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}
