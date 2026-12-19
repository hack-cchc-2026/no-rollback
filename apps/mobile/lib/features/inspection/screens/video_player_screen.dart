import 'dart:io';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/utils/formatters.dart';
import 'package:obravision_mobile/core/widgets/state_views.dart';
import 'package:obravision_mobile/features/inspection/models/evidence.dart';
import 'package:video_player/video_player.dart';

/// Plays a video evidence: a local one never leaves the phone, a server one
/// already has the faces covered.
class VideoPlayerScreen extends StatefulWidget {
  const VideoPlayerScreen({
    required this.evidence,
    this.startAt = Duration.zero,
    super.key,
  });

  final Evidence evidence;

  /// Where playback begins; anything but zero also starts playing.
  final Duration startAt;

  @override
  State<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen>
    with WidgetsBindingObserver {
  late VideoPlayerController _controller;
  Future<void>? _initialization;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _open();
  }

  void _open() {
    final evidence = widget.evidence;
    _controller = switch (evidence.storage) {
      EvidenceStorage.asset => VideoPlayerController.asset(evidence.path),
      EvidenceStorage.file => VideoPlayerController.file(File(evidence.path)),
      EvidenceStorage.network => VideoPlayerController.networkUrl(
        Uri.parse(evidence.path),
      ),
    };
    _initialization = _controller.initialize().then((_) async {
      if (widget.startAt == Duration.zero) return;
      await _controller.seekTo(widget.startAt);
      await _controller.play();
    });
  }

  Future<void> _retry() async {
    await _controller.dispose();
    setState(_open);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _controller.pause();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Video de evidencia')),
      body: SafeArea(
        top: false,
        child: FutureBuilder<void>(
          future: _initialization,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return ErrorState(
                title: 'No se pudo reproducir',
                message: widget.evidence.storage == EvidenceStorage.network
                    ? 'No se pudo cargar el video desde el servidor.'
                    : 'El archivo no está disponible en este teléfono.',
                onRetry: _retry,
              );
            }
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            return _Player(
              controller: _controller,
              unprotectedFaces: widget.evidence.unprotectedFaces,
            );
          },
        ),
      ),
    );
  }
}

class _Player extends StatelessWidget {
  const _Player({required this.controller, required this.unprotectedFaces});

  final VideoPlayerController controller;
  final bool unprotectedFaces;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.pageMargin),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.card),
                child: ColoredBox(
                  color: Colors.black,
                  child: AspectRatio(
                    aspectRatio: controller.value.aspectRatio,
                    child: VideoPlayer(controller),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          VideoProgressIndicator(
            controller,
            allowScrubbing: true,
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            colors: VideoProgressColors(
              playedColor: theme.colorScheme.primary,
              bufferedColor: theme.colorScheme.surfaceContainerHighest,
              backgroundColor: theme.colorScheme.outlineVariant,
            ),
          ),
          ValueListenableBuilder<VideoPlayerValue>(
            valueListenable: controller,
            builder: (context, value, _) {
              final isEnd =
                  value.duration > Duration.zero &&
                  value.position >= value.duration;
              return Row(
                children: [
                  IconButton.filled(
                    tooltip: value.isPlaying
                        ? 'Pausar video'
                        : 'Reproducir video',
                    onPressed: () async {
                      if (value.isPlaying) {
                        await controller.pause();
                      } else {
                        if (isEnd) await controller.seekTo(Duration.zero);
                        await controller.play();
                      }
                    },
                    icon: Icon(
                      value.isPlaying ? LucideIcons.pause : LucideIcons.play,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Text(
                    '${formatClock(value.position)} / '
                    '${formatClock(value.duration)}',
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
              );
            },
          ),
          if (unprotectedFaces) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              'Sin protección de rostros. Este video está solo en este teléfono '
              'y no se usa en informes.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Route argument to open the player at a given moment.
class VideoPlayerArgs {
  const VideoPlayerArgs(this.evidence, {this.startAt = Duration.zero});

  final Evidence evidence;
  final Duration startAt;
}
