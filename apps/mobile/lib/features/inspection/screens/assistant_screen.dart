import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/config/app_config.dart';
import 'package:obravision_mobile/app/native_providers.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/core/native/audio_recorder_service.dart';
import 'package:obravision_mobile/core/native/permission_flow.dart';
import 'package:obravision_mobile/core/native/permission_service.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/theme/app_typography.dart';
import 'package:obravision_mobile/core/theme/obra_colors.dart';
import 'package:obravision_mobile/core/utils/clock.dart';
import 'package:obravision_mobile/core/utils/formatters.dart';
import 'package:obravision_mobile/core/widgets/async_value_view.dart';
import 'package:obravision_mobile/core/widgets/audio_play_button.dart';
import 'package:obravision_mobile/core/widgets/audio_waveform.dart';
import 'package:obravision_mobile/core/widgets/obra_button.dart';
import 'package:obravision_mobile/core/widgets/obra_card.dart';
import 'package:obravision_mobile/core/widgets/obra_dialogs.dart';
import 'package:obravision_mobile/core/widgets/simulated_badge.dart';
import 'package:obravision_mobile/core/widgets/status_chip.dart';
import 'package:obravision_mobile/core/widgets/skeleton.dart';
import 'package:obravision_mobile/core/widgets/state_views.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';
import 'package:obravision_mobile/features/inspection/data/assistant_service.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';
import 'package:obravision_mobile/features/inspection/models/observation.dart';
import 'package:obravision_mobile/features/inspection/providers/assistant_providers.dart';
import 'package:obravision_mobile/features/inspection/providers/live_providers.dart';
import 'package:obravision_mobile/features/inspection/widgets/assistant_empty_state.dart';
import 'package:obravision_mobile/features/settings/providers/settings_providers.dart';

/// Shown in the text box after a recording. It is not real speech-to-text.
const simulatedTranscript =
    'En el nivel cuatro falta la baranda norte del andamio y hay un operario '
    'sin chaleco cerca del acopio.';

class AssistantScreen extends ConsumerWidget {
  const AssistantScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(activeInspectionProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Agente inteligente'),
        actions: [
          IconButton(
            tooltip: 'Grabaciones y audio',
            icon: const Icon(LucideIcons.audioLines),
            onPressed: () => context.push(AppRoutes.recordings),
          ),
        ],
      ),
      body: AsyncValueView<Inspection?>(
        value: active,
        loading: const Padding(
          padding: EdgeInsets.all(AppSpacing.pageMargin),
          child: SkeletonCard(),
        ),
        onRetry: () => ref.invalidate(activeInspectionProvider),
        data: (inspection) => inspection == null
            ? EmptyState(
                title: 'No hay una inspección en curso',
                message: 'El agente trabaja sobre una inspección activa.',
                actionLabel: 'Nueva inspección',
                onAction: () => context.go(AppRoutes.inspection),
              )
            : _AssistantBody(
                inspection: inspection,
                // The live screen's voice button opens this screen recording.
                autoRecord: GoRouterState.of(context).extra == true,
              ),
      ),
    );
  }
}

/// One observation sent to the agent, with its reply.
class _Turn {
  _Turn({required this.observation, required this.reply});

  final Observation observation;
  final AssistantReply? reply;
  final List<String> evidenceIds = [];
  final confirmed = <int>{};
}

class _AssistantBody extends ConsumerStatefulWidget {
  const _AssistantBody({required this.inspection, this.autoRecord = false});

  final Inspection inspection;
  final bool autoRecord;

  @override
  ConsumerState<_AssistantBody> createState() => _AssistantBodyState();
}

class _AssistantBodyState extends ConsumerState<_AssistantBody>
    with WidgetsBindingObserver {
  final _text = TextEditingController();
  AudioRecorderService? _recorder;
  Timer? _timer;
  Duration _elapsed = Duration.zero;
  RecordedAudio? _audio;
  bool _transcriptSimulated = false;
  bool _recording = false;
  bool _sending = false;
  String? _error;
  var _photos = <String>[];
  final _turns = <_Turn>[];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.autoRecord) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_startRecording());
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _text.dispose();
    final recorder = _recorder;
    _recorder = null;
    if (recorder != null) {
      // Releases the microphone; an unfinished recording is discarded.
      unawaited(recorder.cancel().whenComplete(recorder.dispose));
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _recording) {
      // Keep what was said, but stop listening.
      unawaited(_stopRecording());
    }
  }

  String _stamp() => ref
      .read(clockProvider)()
      .toIso8601String()
      .replaceAll(RegExp('[^0-9]'), '');

  Future<void> _startRecording() async {
    if (!await ensurePermission(context, ref, AppPermission.microphone)) {
      return;
    }
    try {
      final path = await ref
          .read(mediaStorageProvider)
          .newPath(widget.inspection.id, 'obs-${_stamp()}.m4a');
      final recorder = _recorder ??= ref.read(audioRecorderFactoryProvider)();
      await recorder.start(path);
      _elapsed = Duration.zero;
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _elapsed += const Duration(seconds: 1));
      });
      if (mounted) {
        setState(() {
          _recording = true;
          _error = null;
        });
      }
    } on Object {
      if (mounted) setState(() => _error = 'No se pudo iniciar la grabación');
    }
  }

  Future<void> _stopRecording({bool discard = false}) async {
    final recorder = _recorder;
    _timer?.cancel();
    if (recorder == null) return;
    RecordedAudio? audio;
    try {
      if (discard) {
        await recorder.cancel();
      } else {
        audio = await recorder.stop();
      }
    } on Object {
      if (mounted) setState(() => _error = 'No se pudo guardar la grabación');
    }
    if (!mounted) return;
    final autoTranscription =
        ref.read(preferencesProvider).asData?.value.autoTranscription ?? true;
    setState(() {
      _recording = false;
      if (audio != null) {
        _audio = audio;
        if (autoTranscription &&
            ref.read(appConfigProvider).isMock &&
            _text.text.trim().isEmpty) {
          _text.text = simulatedTranscript;
          _transcriptSimulated = true;
        }
      }
    });
  }

  Future<void> _attachPhoto() async {
    final ids = await context.push<List<String>>(AppRoutes.capture);
    if (ids != null && ids.isNotEmpty && mounted) {
      setState(() => _photos = [..._photos, ...ids]);
    }
  }

  Future<void> _send() async {
    final text = _text.text.trim();
    // With the real backend a recording alone is enough: the server
    // transcribes it.
    final voiceOnly =
        text.isEmpty && _audio != null && !ref.read(appConfigProvider).isMock;
    if (text.isEmpty && !voiceOnly) {
      setState(() => _error = 'Escribe o dicta la observación primero');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final actions = ref.read(assistantActionsProvider);
      final audio = _audio;
      final observation = await actions.saveObservation(
        inspectionId: widget.inspection.id,
        text: text,
        audioPath: audio?.path,
        audioDuration: audio?.duration,
        transcriptSimulated: _transcriptSimulated,
      );
      final reply = ref.read(appConfigProvider).isMock
          ? await actions.analyze(text, widget.inspection)
          : null;
      if (!mounted) return;
      setState(() {
        _turns.insert(
          0,
          _Turn(observation: observation, reply: reply)
            ..evidenceIds.addAll(_photos),
        );
        _text.clear();
        _audio = null;
        _photos = [];
        _transcriptSimulated = false;
      });
    } on AppFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _confirm(_Turn turn, int index) async {
    try {
      await ref
          .read(assistantActionsProvider)
          .confirm(
            turn.reply!.suggestions[index],
            widget.inspection,
            observationText: turn.observation.text,
            evidenceIds: turn.evidenceIds,
          );
      if (mounted) setState(() => turn.confirmed.add(index));
    } on AppFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    }
  }

  void _useExample(String example) {
    setState(() {
      _transcriptSimulated = false;
      _text.value = TextEditingValue(
        text: example,
        selection: TextSelection.collapsed(offset: example.length),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final inspection = widget.inspection;
    final now = ref.watch(clockProvider)();
    final previous = ref.watch(observationsProvider(inspection.id));
    final sentIds = {for (final t in _turns) t.observation.id};

    // A voice note that was recorded but not sent is lost when leaving.
    return PopScope(
      canPop: _audio == null && !_recording,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final leave = await showObraConfirmDialog(
          context,
          title: 'Nota de voz sin enviar',
          message:
              'Grabaste una nota de voz que todavía no enviaste. Si sales, '
              'se pierde.',
          confirmLabel: 'Salir sin enviar',
        );
        if (leave && context.mounted) context.pop();
      },
      child: _content(theme, inspection, now, previous, sentIds),
    );
  }

  Widget _content(
    ThemeData theme,
    Inspection inspection,
    DateTime now,
    AsyncValue<List<Observation>> previous,
    Set<String> sentIds,
  ) {
    return Column(
      children: [
        Expanded(
          child: ListView(
            reverse: false,
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageMargin,
              AppSpacing.sm,
              AppSpacing.pageMargin,
              AppSpacing.md,
            ),
            children: [
              Text(
                'Sesión actual · ${inspection.projectName}',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              if (_turns.isEmpty) AssistantEmptyState(onPick: _useExample),
              for (final turn in _turns) ...[
                _ObservationCard(observation: turn.observation, now: now),
                const SizedBox(height: AppSpacing.sm),
                if (turn.reply != null)
                  _ReplyCard(turn: turn, onConfirm: (i) => _confirm(turn, i)),
                const SizedBox(height: AppSpacing.lg),
              ],
              ...previous.maybeWhen(
                data: (list) {
                  final older = [
                    for (final o in list.reversed)
                      if (!sentIds.contains(o.id)) o,
                  ];
                  if (older.isEmpty) return const <Widget>[];
                  return [
                    Text(
                      'Observaciones anteriores',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    for (final o in older) ...[
                      _ObservationCard(observation: o, now: now),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                  ];
                },
                orElse: () => const <Widget>[],
              ),
            ],
          ),
        ),
        _Composer(
          controller: _text,
          recording: _recording,
          elapsed: _elapsed,
          audio: _audio,
          photoCount: _photos.length,
          transcriptSimulated: _transcriptSimulated,
          sending: _sending,
          error: _error,
          onChanged: () {
            if (_transcriptSimulated) {
              setState(() => _transcriptSimulated = false);
            }
          },
          onMic: _recording ? () => _stopRecording() : _startRecording,
          onDiscardRecording: () => _stopRecording(discard: true),
          onPhoto: _attachPhoto,
          onSend: _send,
        ),
      ],
    );
  }
}

class _ObservationCard extends StatelessWidget {
  const _ObservationCard({required this.observation, required this.now});

  final Observation observation;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ObraCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  observation.audioPath == null
                      ? 'Observación escrita'
                      : 'Observación de voz',
                  style: theme.textTheme.labelMedium,
                ),
              ),
              Text(
                formatMoment(observation.createdAt, now),
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(observation.text, style: theme.textTheme.bodyMedium),
          if (observation.transcription.inProgress) ...[
            const SizedBox(height: AppSpacing.xs),
            const StatusChip(
              label: 'Transcribiendo en el servidor',
              tone: StatusTone.info,
              icon: LucideIcons.loader,
            ),
          ] else if (observation.transcriptSimulated) ...[
            const SizedBox(height: AppSpacing.xs),
            const SimulatedBadge(label: 'Transcripción simulada'),
          ],
          if (observation.audioPath != null)
            AudioPlayButton(
              path: observation.audioPath!,
              duration: observation.audioDuration,
            ),
        ],
      ),
    );
  }
}

class _ReplyCard extends StatelessWidget {
  const _ReplyCard({required this.turn, required this.onConfirm});

  final _Turn turn;
  final ValueChanged<int> onConfirm;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.obraColors;
    final reply = turn.reply!;
    return ObraCard(
      elevated: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                LucideIcons.sparkles,
                size: 18,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text('ObraVision IA', style: theme.textTheme.labelLarge),
              ),
              if (reply.simulated) const SimulatedBadge(),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(reply.summary, style: theme.textTheme.bodyMedium),
          if (reply.suggestions.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              'Acciones correctivas sugeridas',
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: AppSpacing.sm),
            for (var i = 0; i < reply.suggestions.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            reply.suggestions[i].actionTitle,
                            style: theme.textTheme.bodyMedium,
                          ),
                          Text(
                            '${reply.suggestions[i].severity == IncidentSeverity.critical ? 'Prioridad crítica' : 'Advertencia'}'
                            ' · ${reply.suggestions[i].responsible}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    turn.confirmed.contains(i)
                        ? Chip(
                            label: const Text('Creada'),
                            backgroundColor: colors.safe,
                            labelStyle: TextStyle(color: colors.onSafe),
                          )
                        : ObraButton.secondary(
                            label: 'Confirmar',
                            expand: false,
                            onPressed: () => onConfirm(i),
                          ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.recording,
    required this.elapsed,
    required this.audio,
    required this.photoCount,
    required this.transcriptSimulated,
    required this.sending,
    required this.error,
    required this.onChanged,
    required this.onMic,
    required this.onDiscardRecording,
    required this.onPhoto,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool recording;
  final Duration elapsed;
  final RecordedAudio? audio;
  final int photoCount;
  final bool transcriptSimulated;
  final bool sending;
  final String? error;
  final VoidCallback onChanged;
  final VoidCallback onMic;
  final VoidCallback onDiscardRecording;
  final VoidCallback onPhoto;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (recording) ...[
                Row(
                  children: [
                    const Expanded(
                      child: AudioWaveform(active: true, height: 32),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      formatClock(elapsed),
                      style: ObraMono.medium,
                      semanticsLabel: 'Grabando ${formatClock(elapsed)}',
                    ),
                    IconButton(
                      tooltip: 'Descartar grabación',
                      onPressed: onDiscardRecording,
                      icon: const Icon(LucideIcons.trash2),
                    ),
                  ],
                ),
                Text(
                  'Escuchando observación en terreno…',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              if (audio != null && !recording)
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.mic,
                          size: 16,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Text(
                          'Audio grabado ${formatClock(audio!.duration)}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                    if (transcriptSimulated)
                      const SimulatedBadge(label: 'Transcripción simulada'),
                  ],
                ),
              if (photoCount > 0)
                Text(
                  '$photoCount foto${photoCount == 1 ? '' : 's'} adjunta'
                  '${photoCount == 1 ? '' : 's'}',
                  style: theme.textTheme.bodySmall,
                ),
              if (error != null)
                Text(
                  error!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconButton.filledTonal(
                    tooltip: recording ? 'Detener grabación' : 'Grabar voz',
                    onPressed: onMic,
                    icon: Icon(
                      recording ? LucideIcons.square : LucideIcons.mic,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Adjuntar foto',
                    onPressed: recording ? null : onPhoto,
                    icon: const Icon(LucideIcons.camera),
                  ),
                  Expanded(
                    child: TextField(
                      controller: controller,
                      minLines: 1,
                      maxLines: 4,
                      enabled: !recording,
                      textCapitalization: TextCapitalization.sentences,
                      onChanged: (_) => onChanged(),
                      decoration: const InputDecoration(
                        hintText: 'Observación',
                      ),
                    ),
                  ),
                  IconButton.filled(
                    tooltip: 'Enviar al agente',
                    onPressed: sending || recording ? null : onSend,
                    icon: sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(LucideIcons.send),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
