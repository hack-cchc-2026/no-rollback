import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:obravision_mobile/core/streaming/live_video_source.dart';

/// Stand-in used when no stream URL is configured. It rotates bundled
/// images and must always be shown with a "SIMULADO" badge (D-013).
class SimulatedVideoSource implements LiveVideoSource {
  SimulatedVideoSource({
    this.interval = const Duration(milliseconds: 1800),
    this.assets = defaultAssets,
  });

  static const defaultAssets = [
    'assets/mock/live_preview.jpg',
    'assets/mock/incident_scaffold_edge.jpg',
    'assets/mock/incident_missing_vest.jpg',
  ];

  final Duration interval;
  final List<String> assets;

  final _status = ValueNotifier(VideoStatus.disconnected);
  final _frame = ValueNotifier<ImageProvider?>(null);
  Timer? _timer;
  var _index = 0;
  var _disposed = false;

  @override
  ValueListenable<VideoStatus> get status => _status;

  @override
  ValueListenable<ImageProvider?> get frame => _frame;

  @override
  bool get isSimulated => true;

  @override
  Future<void> start() async {
    if (_disposed || _timer != null) return;
    _status.value = VideoStatus.live;
    _show();
    _timer = Timer.periodic(interval, (_) => _show());
  }

  void _show() {
    _frame.value = AssetImage(assets[_index % assets.length]);
    _index++;
  }

  @override
  Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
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
