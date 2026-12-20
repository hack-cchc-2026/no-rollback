import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/utils/clock.dart';
import 'package:obravision_mobile/core/utils/formatters.dart';
import 'package:obravision_mobile/core/widgets/async_value_view.dart';
import 'package:obravision_mobile/core/widgets/obra_button.dart';
import 'package:obravision_mobile/core/widgets/obra_card.dart';
import 'package:obravision_mobile/core/widgets/simulated_badge.dart';
import 'package:obravision_mobile/core/widgets/state_views.dart';
import 'package:obravision_mobile/features/analytics/widgets/report_parts.dart';
import 'package:obravision_mobile/features/inspection/providers/live_providers.dart';
import 'package:obravision_mobile/features/recordings/models/recording.dart';
import 'package:obravision_mobile/features/recordings/providers/recording_providers.dart';

/// Voice observations of every inspection, newest first.
class RecordingsScreen extends ConsumerWidget {
  const RecordingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(recordingsProvider);
    final active = ref.watch(activeInspectionProvider).asData?.value;
    final now = ref.watch(clockProvider)();
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Volver',
          icon: const Icon(LucideIcons.arrowLeft),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go(AppRoutes.history),
        ),
        title: const Text('Grabaciones y audio'),
      ),
      body: AsyncValueView<List<Recording>>(
        value: value,
        onRetry: () => ref.invalidate(recordingsProvider),
        data: (items) => ListView(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.pageMargin,
            AppSpacing.pageMargin,
            AppSpacing.pageMargin,
            AppSpacing.bottomBarSpace(context),
          ),
          children: [
            const MonoCaption('AUDIO AUTORIZADO · SOLO EN ESTE TELÉFONO'),
            const SizedBox(height: AppSpacing.md),
            if (items.isEmpty)
              const EmptyState(
                title: 'Aún no hay grabaciones',
                message:
                    'Las observaciones de voz que dictes en el agente '
                    'inteligente aparecerán aquí.',
                icon: LucideIcons.mic,
              ),
            for (final r in items)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: _RecordingTile(recording: r, now: now),
              ),
            if (active != null)
              ObraButton.secondary(
                label: 'Grabar una observación',
                icon: LucideIcons.mic,
                onPressed: () => context.push(AppRoutes.assistant),
              ),
          ],
        ),
      ),
    );
  }
}

class _RecordingTile extends StatelessWidget {
  const _RecordingTile({required this.recording, required this.now});

  final Recording recording;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = recording;
    final length = r.observation.audioDuration;
    return ObraCard(
      onTap: () => context.push(AppRoutes.recordingOf(r.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.mic, size: 18),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  r.inspection.location,
                  style: theme.textTheme.titleSmall,
                ),
              ),
              if (length != null) MonoCaption(formatClock(length)),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          MonoCaption(formatMoment(r.at, now)),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '“${r.transcript}”',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium,
          ),
          if (r.transcriptSimulated)
            const Padding(
              padding: EdgeInsets.only(top: AppSpacing.sm),
              child: SimulatedBadge(label: 'Transcripción simulada'),
            ),
        ],
      ),
    );
  }
}
