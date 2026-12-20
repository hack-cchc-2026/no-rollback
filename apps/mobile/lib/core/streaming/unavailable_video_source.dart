import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:obravision_mobile/core/streaming/live_video_source.dart';

/// Used with the real backend when there is no stream URL: shows that there
/// is no video instead of a simulated picture.
class UnavailableVideoSource implements LiveVideoSource {
  final _status = ValueNotifier(VideoStatus.disconnected);
  final _frame = ValueNotifier<ImageProvider?>(null);

  @override
  ValueListenable<VideoStatus> get status => _status;

  @override
  ValueListenable<ImageProvider?> get frame => _frame;

  @override
  bool get isSimulated => false;

  @override
  Future<void> start() async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {
    _status.dispose();
    _frame.dispose();
  }
}
