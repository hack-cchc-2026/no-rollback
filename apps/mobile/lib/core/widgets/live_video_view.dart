import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/streaming/live_video_source.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/widgets/obra_button.dart';
import 'package:obravision_mobile/core/widgets/simulated_badge.dart';

/// Shows a [LiveVideoSource]. Only the frame and the status overlay listen to
/// the source, so a new frame never rebuilds the screen around it.
class LiveVideoView extends StatelessWidget {
  const LiveVideoView({
    required this.source,
    this.paused = false,
    this.overlay,
    this.onRetry,
    this.onExpand,
    super.key,
  });

  final LiveVideoSource source;

  /// The inspection is paused: the video is intentionally stopped.
  final bool paused;

  /// Drawn over the frame only while there is live signal.
  final Widget? overlay;
  final VoidCallback? onRetry;

  /// Opens the video larger, where it can be zoomed.
  final VoidCallback? onExpand;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: GestureDetector(
          onTap: onExpand,
          child: ColoredBox(
            color: Colors.black,
            child: Stack(
              fit: StackFit.expand,
              children: [
                RepaintBoundary(
                  child: ValueListenableBuilder(
                    valueListenable: source.frame,
                    builder: (context, frame, _) => frame == null
                        ? const SizedBox.shrink()
                        : Image(
                            image: frame,
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                  ),
                ),
                ValueListenableBuilder(
                  valueListenable: source.status,
                  builder: (context, status, _) => _StatusLayer(
                    status: status,
                    paused: paused,
                    simulated: source.isSimulated,
                    overlay: overlay,
                    onRetry: onRetry,
                  ),
                ),
                if (onExpand != null)
                  Positioned(
                    top: AppSpacing.xs,
                    right: AppSpacing.xs,
                    child: IconButton.filledTonal(
                      tooltip: 'Ampliar video',
                      icon: const Icon(LucideIcons.maximize2, size: 18),
                      onPressed: onExpand,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusLayer extends StatelessWidget {
  const _StatusLayer({
    required this.status,
    required this.paused,
    required this.simulated,
    required this.overlay,
    required this.onRetry,
  });

  final VideoStatus status;
  final bool paused;
  final bool simulated;
  final Widget? overlay;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final live = status == VideoStatus.live && !paused;
    final message = paused
        ? ('Inspección en pausa', LucideIcons.pause, false)
        : switch (status) {
            VideoStatus.live => null,
            VideoStatus.connecting => (
              'Conectando…',
              LucideIcons.loader,
              false,
            ),
            // Reconnecting is automatic: only a spinner, no message.
            VideoStatus.stalled => null,
            VideoStatus.disconnected => (
              'Video detenido',
              LucideIcons.videoOff,
              false,
            ),
            VideoStatus.error => (
              'No se pudo conectar al video',
              LucideIcons.circleAlert,
              true,
            ),
          };

    return Stack(
      fit: StackFit.expand,
      children: [
        if (live && overlay != null) overlay!,
        if (!paused && status == VideoStatus.stalled)
          ColoredBox(
            color: Colors.black.withValues(alpha: 0.72),
            child: Center(
              child: Semantics(
                label: 'Cargando',
                child: const CircularProgressIndicator(),
              ),
            ),
          ),
        if (message != null)
          ColoredBox(
            color: Colors.black.withValues(alpha: 0.72),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(message.$2, color: Colors.white70),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    message.$1,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: Colors.white),
                  ),
                  if (message.$3 && onRetry != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    ObraButton.secondary(
                      label: 'Reintentar',
                      expand: false,
                      onPressed: onRetry,
                    ),
                  ],
                ],
              ),
            ),
          ),
        Positioned(
          top: AppSpacing.sm,
          left: AppSpacing.sm,
          child: simulated
              ? const SimulatedBadge(label: 'SIMULADO')
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}
