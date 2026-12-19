import 'dart:ui';

/// A detection box in normalized coordinates (0 to 1) of the video frame.
class DetectionBox {
  const DetectionBox({
    required this.rect,
    required this.label,
    required this.isViolation,
  });

  final Rect rect;
  final String label;
  final bool isViolation;
}

/// What the detector reports about the current frame.
class LiveDetections {
  const LiveDetections({
    this.boxes = const [],
    this.available = true,
    this.simulated = false,
  });

  /// There is no detection event channel with the real worker yet.
  static const unavailable = LiveDetections(available: false);

  final List<DetectionBox> boxes;
  final bool available;
  final bool simulated;

  int get people => boxes.length;
  int get possibleViolations => boxes.where((b) => b.isViolation).length;
  int get withoutFinding => people - possibleViolations;
}
