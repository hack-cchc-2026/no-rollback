import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/native_providers.dart';
import 'package:obravision_mobile/core/native/audio_player_service.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/theme/app_typography.dart';
import 'package:obravision_mobile/core/utils/formatters.dart';
import 'package:obravision_mobile/features/recordings/providers/recording_providers.dart';

const playbackSpeeds = [0.75, 1.0, 1.25, 1.5, 2.0];

String speedLabel(double speed) => '${speed}x';

/// Player of one authorized recording: play/pause, seek and speed.
///
/// When the file is not on this phone (simulated recordings) it says so
/// instead of failing.
class RecordingPlayer extends ConsumerStatefulWidget {
  const RecordingPlayer({required this.path, required this.length, super.key});

  final String path;

  /// Length known from the observation; used until the player reports it.
  final Duration length;

  @override
  ConsumerState<RecordingPlayer> createState() => _RecordingPlayerState();
}

class _RecordingPlayerState extends ConsumerState<RecordingPlayer>
    with WidgetsBindingObserver {
  static final _idleStatus = ValueNotifier(PlaybackStatus.idle);
  static final _zero = ValueNotifier(Duration.zero);

  AudioPlayerService? _player;
  var _speedIndex = 1;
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
    // Not awaited: dispose cannot be async.
    player?.dispose();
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
        await player.setSpeed(playbackSpeeds[_speedIndex]);
      }
    } on Object {
      if (mounted) setState(() => _error = 'No se pudo reproducir el audio');
    }
  }

  Future<void> _cycleSpeed() async {
    final next = (_speedIndex + 1) % playbackSpeeds.length;
    setState(() => _speedIndex = next);
    await _player?.setSpeed(playbackSpeeds[next]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final available = ref.watch(audioFileExistsProvider)(widget.path);
    final player = _player;
    return ValueListenableBuilder(
      valueListenable: player?.status ?? _idleStatus,
      builder: (context, status, _) {
        final playing = status == PlaybackStatus.playing;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconButton.filled(
                  tooltip: playing ? 'Pausar audio' : 'Reproducir audio',
                  constraints: const BoxConstraints(
                    minWidth: AppSpacing.touchTarget,
                    minHeight: AppSpacing.touchTarget,
                  ),
                  onPressed: available ? _toggle : null,
                  icon: Icon(playing ? LucideIcons.pause : LucideIcons.play),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(child: _progress(available)),
              ],
            ),
            if (!available)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: Text(
                  'El archivo de audio no está en este teléfono: es una '
                  'grabación de ejemplo.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: Text(
                  _error!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _progress(bool available) {
    final theme = Theme.of(context);
    final player = _player;
    return ValueListenableBuilder(
      valueListenable: player?.position ?? _zero,
      builder: (context, position, _) {
        return ValueListenableBuilder(
          valueListenable: player?.duration ?? _zero,
          builder: (context, reported, _) {
            final total = reported > Duration.zero ? reported : widget.length;
            final max = total.inMilliseconds.clamp(1, 1 << 31).toDouble();
            final value = position.inMilliseconds.clamp(0, max.toInt());
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 4,
                    overlayShape: SliderComponentShape.noOverlay,
                  ),
                  child: Slider(
                    value: value.toDouble(),
                    max: max,
                    onChanged: available && player != null
                        ? (v) => player.seek(Duration(milliseconds: v.round()))
                        : null,
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${formatClock(position)} / ${formatClock(total)}',
                      style: ObraMono.small.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    TextButton(
                      onPressed: available ? _cycleSpeed : null,
                      child: Semantics(
                        label: 'Velocidad de reproducción',
                        child: Text(
                          speedLabel(playbackSpeeds[_speedIndex]),
                          style: ObraMono.small,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        );
      },
    );
  }
}
