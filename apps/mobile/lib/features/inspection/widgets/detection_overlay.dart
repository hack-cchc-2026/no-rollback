import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/theme/obra_colors.dart';
import 'package:obravision_mobile/features/inspection/models/live_detection.dart';

/// Boxes drawn by the app. Only used with the simulated source: the real
/// worker already draws its boxes inside the video.
class DetectionOverlay extends StatelessWidget {
  const DetectionOverlay({required this.boxes, super.key});

  final List<DetectionBox> boxes;

  @override
  Widget build(BuildContext context) {
    final colors = context.obraColors;
    return IgnorePointer(
      child: CustomPaint(
        painter: _BoxPainter(
          boxes: boxes,
          safe: colors.safe,
          danger: colors.warning,
          textStyle: Theme.of(context).textTheme.labelSmall!,
        ),
      ),
    );
  }
}

class _BoxPainter extends CustomPainter {
  _BoxPainter({
    required this.boxes,
    required this.safe,
    required this.danger,
    required this.textStyle,
  });

  final List<DetectionBox> boxes;
  final Color safe;
  final Color danger;
  final TextStyle textStyle;

  @override
  void paint(Canvas canvas, Size size) {
    for (final box in boxes) {
      final color = box.isViolation ? danger : safe;
      final rect = Rect.fromLTWH(
        box.rect.left * size.width,
        box.rect.top * size.height,
        box.rect.width * size.width,
        box.rect.height * size.height,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(6)),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      final text = TextPainter(
        text: TextSpan(
          text: box.label,
          style: textStyle.copyWith(color: Colors.black),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: rect.width);
      final tag = Rect.fromLTWH(
        rect.left,
        rect.top - text.height - 4,
        text.width + 8,
        text.height + 4,
      );
      canvas
        ..drawRect(tag, Paint()..color = color)
        ..save()
        ..clipRect(tag);
      text.paint(canvas, tag.topLeft + const Offset(4, 2));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_BoxPainter old) => old.boxes != boxes;
}
