import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/native_providers.dart';
import 'package:obravision_mobile/core/native/audio_player_service.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/utils/formatters.dart';

/// Plays a local recording. The player is created on first use and released
/// with the widget or when the app goes to the background.
class AudioPlayButton extends ConsumerStatefulWidget {
  const AudioPlayButton({required this.path, this.duration, super.key});

  final String path;
  final Duration? duration;

  @override
  ConsumerState<AudioPlayButton> createState() => _AudioPlayButtonState();
}

class _AudioPlayButtonState extends ConsumerState<AudioPlayButton>
    with WidgetsBindingObserver {
  static final _idle = ValueNotifier(PlaybackStatus.idle);

  AudioPlayerService? _player;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final player = _player;
    _player = null;
    if (player != null) {
      // Not awaited: dispose cannot be async.
      player.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _player?.pause();
  }

  Future<void> _toggle() async {
    final player = _player ??= ref.read(audioPlayerFactoryProvider)();
    try {
      setState(() => _error = null);
      if (player.status.value == PlaybackStatus.playing) {
        await player.pause();
      } else {
        await player.play(widget.path);
      }
    } on Object {
      if (mounted) setState(() => _error = 'No se pudo reproducir el audio');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final player = _player;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ValueListenableBuilder(
          valueListenable: player?.status ?? _idle,
          builder: (context, status, _) {
            final playing = status == PlaybackStatus.playing;
            return IconButton(
              tooltip: playing ? 'Pausar audio' : 'Reproducir audio',
              constraints: const BoxConstraints(
                minWidth: AppSpacing.touchTarget,
                minHeight: AppSpacing.touchTarget,
              ),
              onPressed: _toggle,
              icon: Icon(playing ? LucideIcons.pause : LucideIcons.play),
            );
          },
        ),
        Text(
          _error ??
              (widget.duration == null
                  ? 'Audio'
                  : formatClock(widget.duration!)),
          style: theme.textTheme.bodySmall?.copyWith(
            color: _error == null
                ? theme.colorScheme.onSurfaceVariant
                : theme.colorScheme.error,
          ),
        ),
      ],
    );
  }
}
