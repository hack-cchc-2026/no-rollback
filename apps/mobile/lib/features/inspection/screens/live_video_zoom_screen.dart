import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/streaming/live_video_source.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';

/// The live video full screen and uncropped: pinch to zoom, drag to move and
/// double tap to zoom in or back out, so small details can be seen.
class LiveVideoZoomScreen extends StatefulWidget {
  const LiveVideoZoomScreen({required this.source, super.key});

  final LiveVideoSource source;

  /// Opens the zoomable video over the current screen.
  static Future<void> open(BuildContext context, LiveVideoSource source) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => LiveVideoZoomScreen(source: source),
        ),
      );

  @override
  State<LiveVideoZoomScreen> createState() => _LiveVideoZoomScreenState();
}

class _LiveVideoZoomScreenState extends State<LiveVideoZoomScreen> {
  static const _maxScale = 8.0;
  static const _doubleTapScale = 3.0;

  final _controller = TransformationController();
  Offset _tapAt = Offset.zero;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _zoomed => _controller.value.getMaxScaleOnAxis() > 1.01;

  /// Zooms in around the tapped point, or goes back to the whole picture.
  void _toggleZoom() {
    if (_zoomed) {
      _controller.value = Matrix4.identity();
      return;
    }
    final x = _tapAt.dx * (1 - _doubleTapScale);
    final y = _tapAt.dy * (1 - _doubleTapScale);
    _controller.value = Matrix4.identity()
      ..translateByDouble(x, y, 0, 1)
      ..scaleByDouble(_doubleTapScale, _doubleTapScale, 1, 1);
  }

  @override
  Widget build(BuildContext context) {
    final source = widget.source;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Video en vivo'),
        actions: [
          IconButton(
            tooltip: 'Restablecer zoom',
            icon: const Icon(LucideIcons.minimize2),
            onPressed: () => _controller.value = Matrix4.identity(),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            onDoubleTapDown: (details) => _tapAt = details.localPosition,
            onDoubleTap: _toggleZoom,
            child: InteractiveViewer(
              transformationController: _controller,
              maxScale: _maxScale,
              child: Center(
                child: ValueListenableBuilder(
                  valueListenable: source.frame,
                  builder: (context, frame, _) => frame == null
                      ? const SizedBox.shrink()
                      : Image(
                          image: frame,
                          fit: BoxFit.contain,
                          gaplessPlayback: true,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                ),
              ),
            ),
          ),
          ValueListenableBuilder(
            valueListenable: source.status,
            builder: (context, status, _) => switch (status) {
              VideoStatus.live => const SizedBox.shrink(),
              VideoStatus.error => const Center(
                child: Text(
                  'No se pudo conectar al video',
                  style: TextStyle(color: Colors.white),
                ),
              ),
              VideoStatus.disconnected => const Center(
                child: Text(
                  'Video detenido',
                  style: TextStyle(color: Colors.white),
                ),
              ),
              _ => const Center(child: CircularProgressIndicator()),
            },
          ),
          const Positioned(
            left: AppSpacing.pageMargin,
            right: AppSpacing.pageMargin,
            bottom: AppSpacing.lg,
            child: SafeArea(
              child: Text(
                'Pellizca para acercar · arrastra para mover · doble toque '
                'para ampliar',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white70),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
