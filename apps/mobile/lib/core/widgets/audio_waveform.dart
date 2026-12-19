import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Bar waveform. Animates only while [active]; the ticker is stopped otherwise
/// so an idle screen does not keep rendering frames.
class AudioWaveform extends StatefulWidget {
  const AudioWaveform({
    required this.active,
    this.amplitude = 1,
    this.color,
    this.height = 56,
    this.barCount = 32,
    super.key,
  });

  final bool active;

  /// Normalized input level in 0..1, e.g. from the recorder.
  final double amplitude;
  final Color? color;
  final double height;
  final int barCount;

  @override
  State<AudioWaveform> createState() => _AudioWaveformState();
}

class _AudioWaveformState extends State<AudioWaveform>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void didUpdateWidget(AudioWaveform oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  void _sync() {
    final animate = widget.active && !MediaQuery.disableAnimationsOf(context);
    if (animate && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!animate && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? Theme.of(context).colorScheme.primary;
    return Semantics(
      label: widget.active ? 'Onda de audio activa' : 'Onda de audio en reposo',
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) => CustomPaint(
              size: Size(double.infinity, widget.height),
              painter: _WavePainter(
                phase: _controller.value,
                active: widget.active,
                amplitude: widget.amplitude.clamp(0, 1),
                color: color,
                barCount: widget.barCount,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter({
    required this.phase,
    required this.active,
    required this.amplitude,
    required this.color,
    required this.barCount,
  });

  final double phase;
  final bool active;
  final double amplitude;
  final Color color;
  final int barCount;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3;
    final step = size.width / barCount;
    final mid = size.height / 2;
    for (var i = 0; i < barCount; i++) {
      final envelope = math.sin(math.pi * (i + 0.5) / barCount);
      final wave = active
          ? 0.35 +
                0.65 * ((math.sin(2 * math.pi * (phase * 2 + i / 6)) + 1) / 2)
          : 0.08;
      final level = active ? wave * envelope * (0.25 + 0.75 * amplitude) : wave;
      final half = math.max(2.0, level * mid);
      final x = step * (i + 0.5);
      canvas.drawLine(Offset(x, mid - half), Offset(x, mid + half), paint);
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.phase != phase ||
      old.active != active ||
      old.amplitude != amplitude ||
      old.color != color ||
      old.barCount != barCount;
}
