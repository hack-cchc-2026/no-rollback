import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/repository_providers.dart';
import 'package:obravision_mobile/core/config/app_config.dart';
import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/features/inspection/models/observation.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/utils/formatters.dart';
import 'package:obravision_mobile/core/widgets/async_value_view.dart';
import 'package:obravision_mobile/core/widgets/obra_button.dart';
import 'package:obravision_mobile/core/widgets/obra_card.dart';
import 'package:obravision_mobile/core/widgets/section_header.dart';
import 'package:obravision_mobile/core/widgets/simulated_badge.dart';
import 'package:obravision_mobile/core/widgets/state_views.dart';
import 'package:obravision_mobile/core/widgets/status_chip.dart';
import 'package:obravision_mobile/features/analytics/widgets/report_parts.dart';
import 'package:obravision_mobile/features/recordings/models/observation_insights.dart';
import 'package:obravision_mobile/features/recordings/models/recording.dart';
import 'package:obravision_mobile/features/recordings/providers/recording_providers.dart';
import 'package:obravision_mobile/features/recordings/widgets/recording_player.dart';

class RecordingDetailScreen extends ConsumerWidget {
  const RecordingDetailScreen({required this.recordingId, super.key});

  final String recordingId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(recordingProvider(recordingId));
    final recording = value.asData?.value;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Volver',
          icon: const Icon(LucideIcons.arrowLeft),
          onPressed: () => context.canPop()
              ? context.pop()
              : context.go(AppRoutes.recordings),
        ),
        title: const Text('Grabaciones y audio'),
        actions: [
          if (recording != null)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.pageMargin),
              child: ActionChip(
                label: const Text('Reporte día'),
                onPressed: () =>
                    context.push(AppRoutes.dayReportOf(recording.at)),
              ),
            ),
        ],
      ),
      body: AsyncValueView<Recording?>(
        value: value,
        onRetry: () => ref.invalidate(recordingProvider(recordingId)),
        data: (recording) => recording == null
            ? const EmptyState(
                title: 'Grabación no encontrada',
                message: 'Puede que se haya eliminado de este teléfono.',
                icon: LucideIcons.mic,
              )
            : _Body(recording: recording),
      ),
    );
  }
}

class _Body extends ConsumerStatefulWidget {
  const _Body({required this.recording});

  final Recording recording;

  @override
  ConsumerState<_Body> createState() => _BodyState();
}

class _BodyState extends ConsumerState<_Body> {
  final _controller = TextEditingController();
  var _editing = false;
  var _saving = false;
  final _done = <String>{};

  Recording get _recording => widget.recording;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _startEditing() async {
    try {
      _controller.text = await freshNoteText(ref, _recording.observation);
      if (mounted) setState(() => _editing = true);
    } on AppFailure catch (failure) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(failure.message)));
    }
  }

  Future<void> _retry() async {
    try {
      await ref
          .read(inspectionRepositoryProvider)
          .retryTranscription(_recording.id);
      ref.invalidate(recordingsProvider);
    } on AppFailure catch (failure) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(failure.message)));
    }
  }

  Future<void> _save() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    setState(() => _saving = true);
    try {
      if (text != _recording.transcript) {
        await saveTranscript(ref, _recording.id, text);
      }
      if (mounted) setState(() => _editing = false);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = _recording;
    final length = r.observation.audioDuration ?? Duration.zero;
    final insights = ref.watch(
      insightsProvider((transcript: r.transcript, length: length)),
    );
    final found = insights.asData?.value ?? const ObservationInsights.empty();
    final recommendation = ref
        .watch(recommendationForRecordingProvider(r.id))
        .asData
        ?.value;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.pageMargin,
        AppSpacing.pageMargin,
        AppSpacing.pageMargin,
        AppSpacing.bottomBarSpace(context),
      ),
      children: [
        ObraCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r.inspection.name.toUpperCase(),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        Text(
                          r.inspection.location,
                          style: theme.textTheme.titleMedium,
                        ),
                      ],
                    ),
                  ),
                  MonoCaption(formatTime(r.at)),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              RecordingPlayer(path: r.audioPath, length: length),
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  const Icon(LucideIcons.shieldCheck, size: 14),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      'Audio autorizado, guardado solo en este teléfono.',
                      style: theme.textTheme.labelSmall,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        _transcriptCard(theme),
        // Extraction has no endpoint: only the simulated one is shown.
        if (ref.watch(appConfigProvider).isMock) ...[
          const SizedBox(height: AppSpacing.lg),
          const SectionHeader(title: 'Observaciones extraídas'),
          const SizedBox(height: AppSpacing.sm),
          AsyncValueView<ObservationInsights>(
            value: insights,
            onRetry: () => ref.invalidate(insightsProvider),
            data: (data) => _Extracted(insights: data),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (found.actions.isNotEmpty)
            _actions(theme, found, recommendation?.id)
          else if (recommendation != null)
            _recommendationLink(recommendation.id),
        ],
      ],
    );
  }

  Widget _transcriptCard(ThemeData theme) {
    final r = _recording;
    return ObraCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Transcripción',
                  style: theme.textTheme.titleMedium,
                ),
              ),
              if (r.transcriptSimulated) const SimulatedBadge(),
              if (!_editing)
                TextButton.icon(
                  onPressed: _startEditing,
                  icon: const Icon(LucideIcons.pencil, size: 16),
                  label: const Text('Editar'),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (_editing) ...[
            TextField(
              controller: _controller,
              minLines: 3,
              maxLines: 8,
              decoration: const InputDecoration(
                labelText: 'Editar transcripción',
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: ObraButton.secondary(
                    label: 'Cancelar',
                    onPressed: () => setState(() => _editing = false),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: ObraButton.primary(
                    label: 'Guardar texto',
                    loading: _saving,
                    onPressed: _saving ? null : _save,
                  ),
                ),
              ],
            ),
          ] else if (r.observation.transcription.inProgress) ...[
            if (r.transcript.isNotEmpty) ..._written(theme, r.transcript),
            Text(
              'Transcribiendo en el servidor. Empieza cuando no hay una '
              'inspección en curso.',
              style: theme.textTheme.bodyMedium,
            ),
          ] else if (r.observation.transcription ==
              TranscriptionStatus.failed) ...[
            if (r.transcript.isNotEmpty) ..._written(theme, r.transcript),
            Text(
              r.observation.transcriptionError ??
                  'No se pudo transcribir el audio.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            ObraButton.secondary(
              label: 'Reintentar transcripción',
              icon: LucideIcons.refreshCw,
              onPressed: _retry,
            ),
          ] else if (r.transcript.isEmpty) ...[
            Text(
              'No se oyó voz en el audio.',
              style: theme.textTheme.bodyMedium,
            ),
          ] else ...[
            Text(
              '“${r.transcript}”',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (r.transcriptSimulated)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: Text(
                  'Texto de ejemplo: aún no es una transcripción real. '
                  'Corrígelo si hace falta.',
                  style: theme.textTheme.labelSmall,
                ),
              ),
          ],
        ],
      ),
    );
  }

  /// What the supervisor typed, which stays visible while the audio waits for
  /// its transcription or when that failed.
  List<Widget> _written(ThemeData theme, String text) => [
    Text(
      '“$text”',
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    ),
    const SizedBox(height: AppSpacing.sm),
  ];

  Widget _actions(ThemeData theme, ObservationInsights data, String? recId) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Acciones sugeridas'),
        const SizedBox(height: AppSpacing.sm),
        ObraCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final action in data.actions)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _done.contains(action.text),
                  onChanged: (v) => setState(
                    () => v == true
                        ? _done.add(action.text)
                        : _done.remove(action.text),
                  ),
                  title: Text(action.text, style: theme.textTheme.bodyMedium),
                ),
              Text(
                'Sugerencias para revisar: una persona decide qué se aplica.',
                style: theme.textTheme.labelSmall,
              ),
              if (recId != null) _recommendationLink(recId),
            ],
          ),
        ),
      ],
    );
  }

  Widget _recommendationLink(String id) => TextButton.icon(
    onPressed: () => context.push(AppRoutes.recommendationOf(id)),
    icon: const Icon(LucideIcons.chevronRight, size: 16),
    label: const Text('Ver recomendación IA vinculada'),
  );
}

class _Extracted extends StatelessWidget {
  const _Extracted({required this.insights});

  final ObservationInsights insights;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (insights.isEmpty) {
      return ObraCard(
        child: Text(
          'No se encontraron observaciones en el texto.',
          style: theme.textTheme.bodyMedium,
        ),
      );
    }
    return ObraCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (insights.simulated)
            const Padding(
              padding: EdgeInsets.only(bottom: AppSpacing.sm),
              child: SimulatedBadge(label: 'Extracción simulada'),
            ),
          for (var i = 0; i < insights.observations.length; i++) ...[
            if (i > 0) const Divider(height: AppSpacing.lg),
            _Item(item: insights.observations[i]),
          ],
        ],
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({required this.item});

  final ExtractedObservation item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Helmet is blue, vest is yellow, like the rest of the app.
    final tone = switch (item.kind) {
      SpokenKind.helmet => StatusTone.info,
      SpokenKind.vest => StatusTone.warning,
      SpokenKind.other => StatusTone.neutral,
    };
    final isNote = item.kind == SpokenKind.other;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                isNote
                    ? 'Nota manual secundaria (sin detección YOLO)'
                    : item.kind.label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            if (!isNote)
              StatusChip(
                label: [
                  item.summary,
                  if (item.location != null) item.location!,
                  formatClock(item.at),
                ].join(' · '),
                tone: tone,
                filled: true,
              ),
          ],
        ),
        if (isNote) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(item.summary, style: theme.textTheme.bodyMedium),
        ],
      ],
    );
  }
}
