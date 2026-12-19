import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/utils/formatters.dart';
import 'package:obravision_mobile/core/widgets/async_value_view.dart';
import 'package:obravision_mobile/core/widgets/evidence_image.dart';
import 'package:obravision_mobile/core/widgets/obra_button.dart';
import 'package:obravision_mobile/core/widgets/obra_card.dart';
import 'package:obravision_mobile/core/widgets/obra_dialogs.dart';
import 'package:obravision_mobile/core/widgets/section_header.dart';
import 'package:obravision_mobile/core/widgets/simulated_badge.dart';
import 'package:obravision_mobile/core/widgets/state_views.dart';
import 'package:obravision_mobile/core/widgets/status_chip.dart';
import 'package:obravision_mobile/features/analytics/widgets/report_parts.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';
import 'package:obravision_mobile/features/incidents/providers/incident_providers.dart';
import 'package:obravision_mobile/features/inspection/providers/inspection_providers.dart';
import 'package:obravision_mobile/features/recommendations/models/recommendation.dart';
import 'package:obravision_mobile/features/recommendations/providers/recommendation_providers.dart';

StatusTone statusTone(RecommendationStatus status) => switch (status) {
  RecommendationStatus.pending => StatusTone.warning,
  RecommendationStatus.validated => StatusTone.safe,
  RecommendationStatus.discarded => StatusTone.neutral,
};

class RecommendationDetailScreen extends ConsumerWidget {
  const RecommendationDetailScreen({required this.recommendationId, super.key});

  final String recommendationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(recommendationProvider(recommendationId));
    final rec = value.asData?.value;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Volver',
          icon: const Icon(LucideIcons.arrowLeft),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go(AppRoutes.history),
        ),
        title: Text(
          rec == null ? 'Recomendación' : 'Recomendación #${rec.code}',
        ),
        actions: [
          if (rec != null)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.pageMargin),
              child: Center(
                child: StatusChip(
                  label: rec.status.label,
                  tone: statusTone(rec.status),
                  filled: rec.status == RecommendationStatus.pending,
                ),
              ),
            ),
        ],
      ),
      body: AsyncValueView<Recommendation?>(
        value: value,
        onRetry: () => ref.invalidate(recommendationProvider(recommendationId)),
        data: (rec) => rec == null
            ? const EmptyState(
                title: 'Recomendación no encontrada',
                message: 'Puede que ya no exista.',
              )
            : _Body(rec: rec),
      ),
    );
  }
}

class _Body extends ConsumerStatefulWidget {
  const _Body({required this.rec});

  final Recommendation rec;

  @override
  ConsumerState<_Body> createState() => _BodyState();
}

class _BodyState extends ConsumerState<_Body> {
  bool _editing = false;
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.rec.text);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _saveText() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    await updateRecommendation(ref, widget.rec.id, text: text);
    if (mounted) setState(() => _editing = false);
  }

  Future<void> _setStatus(RecommendationStatus status) async {
    if (status == RecommendationStatus.discarded) {
      final ok = await showObraConfirmDialog(
        context,
        title: 'Descartar recomendación',
        message: 'Quedará marcada como descartada. Podrás restaurarla.',
        confirmLabel: 'Descartar',
        destructive: true,
      );
      if (!ok) return;
    }
    await updateRecommendation(ref, widget.rec.id, status: status);
  }

  @override
  Widget build(BuildContext context) {
    final rec = widget.rec;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final incidents = [
      for (final s in rec.sourcesOf(SourceKind.incident))
        ref.watch(incidentProvider(s.id)).asData?.value,
    ].whereType<Incident>().toList();
    return ListView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.pageMargin,
        AppSpacing.md,
        AppSpacing.pageMargin,
        AppSpacing.bottomBarSpace(context),
      ),
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            StatusChip(
              label: rec.priority.label,
              tone: rec.priority == RecommendationPriority.high
                  ? StatusTone.warning
                  : StatusTone.info,
            ),
            StatusChip(
              label: rec.origin == RecommendationOrigin.ai
                  ? 'Generada por IA'
                  : 'Editada por una persona',
              tone: StatusTone.neutral,
              icon: rec.origin == RecommendationOrigin.ai
                  ? LucideIcons.sparkles
                  : LucideIcons.pencil,
            ),
            if (rec.simulated) const SimulatedBadge(),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        _TextCard(
          rec: rec,
          editing: _editing,
          controller: _controller,
          onEdit: () => setState(() => _editing = true),
          onCancel: () => setState(() {
            _controller.text = rec.text;
            _editing = false;
          }),
          onSave: _saveText,
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Sugerencia para revisar: una persona decide si se aplica.',
          style: theme.textTheme.bodySmall?.copyWith(color: muted),
        ),
        const SizedBox(height: AppSpacing.lg),
        MetricPair(
          leftLabel: 'Sin chaleco',
          leftValue: '${rec.stats.counts.vest}',
          rightLabel: 'Sin casco',
          rightValue: '${rec.stats.counts.helmet}',
        ),
        const SizedBox(height: AppSpacing.sm),
        MonoCaption('${rec.stats.inspections} inspecciones consideradas'),
        const SizedBox(height: AppSpacing.lg),
        _Origins(rec: rec, incidents: incidents),
        _RelatedInspections(rec: rec),
        _Photos(rec: rec),
        _VideoAndAudio(rec: rec),
        _Actions(rec: rec, onStatus: _setStatus),
      ],
    );
  }
}

class _TextCard extends StatelessWidget {
  const _TextCard({
    required this.rec,
    required this.editing,
    required this.controller,
    required this.onEdit,
    required this.onCancel,
    required this.onSave,
  });

  final Recommendation rec;
  final bool editing;
  final TextEditingController controller;
  final VoidCallback onEdit;
  final VoidCallback onCancel;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ObraCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.shieldCheck, size: 16),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  'Basada en registros',
                  style: theme.textTheme.labelSmall,
                ),
              ),
              if (!editing)
                TextButton.icon(
                  onPressed: onEdit,
                  icon: const Icon(LucideIcons.pencil, size: 16),
                  label: const Text('Editar'),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (editing) ...[
            TextField(
              controller: controller,
              minLines: 3,
              maxLines: 8,
              decoration: const InputDecoration(
                labelText: 'Editar recomendación',
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: ObraButton.secondary(
                    label: 'Cancelar',
                    onPressed: onCancel,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: ObraButton.primary(
                    label: 'Guardar',
                    onPressed: onSave,
                  ),
                ),
              ],
            ),
          ] else
            Text(rec.text, style: theme.textTheme.bodyLarge),
        ],
      ),
    );
  }
}

class _Origins extends StatelessWidget {
  const _Origins({required this.rec, required this.incidents});

  final Recommendation rec;
  final List<Incident> incidents;

  @override
  Widget build(BuildContext context) {
    final vision = incidents
        .where((i) => i.source == IncidentSource.vision)
        .toList();
    final manual = [
      for (final i in incidents)
        if (i.source == IncidentSource.manual) i.description,
      for (final s in rec.sourcesOf(SourceKind.transcriptFragment))
        if (s.excerpt != null) s.excerpt!,
    ];
    if (vision.isEmpty && manual.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return _Section(
      title: 'Origen de hallazgos',
      children: [
        if (vision.isNotEmpty)
          ObraCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const StatusChip(
                  label: 'Visión IA · Cascos y chalecos',
                  tone: StatusTone.info,
                  icon: LucideIcons.scan,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  '${vision.length} posibles faltas detectadas automáticamente '
                  'y revisadas por una persona.',
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        for (final text in manual)
          ObraCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const StatusChip(
                  label: 'Observación manual del supervisor',
                  tone: StatusTone.neutral,
                  icon: LucideIcons.mic,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(text, style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
      ],
    );
  }
}

class _RelatedInspections extends ConsumerWidget {
  const _RelatedInspections({required this.rec});

  final Recommendation rec;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ids = rec.sourcesOf(SourceKind.inspection).map((s) => s.id);
    final inspections = [
      for (final id in ids) ref.watch(inspectionProvider(id)).asData?.value,
    ].nonNulls.toList();
    if (inspections.isEmpty) return const SizedBox.shrink();
    return _Section(
      title: 'Inspecciones relacionadas',
      children: [
        for (final i in inspections)
          ObraCard(
            onTap: () => context.push(AppRoutes.reportOf(i.id)),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        i.name,
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      MonoCaption(
                        '${i.id} · ${formatDate(i.startedAt)} · '
                        '${formatTime(i.startedAt)}',
                      ),
                    ],
                  ),
                ),
                const Icon(LucideIcons.chevronRight, size: 18),
              ],
            ),
          ),
      ],
    );
  }
}

class _Photos extends ConsumerWidget {
  const _Photos({required this.rec});

  final Recommendation rec;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tiles = <Widget>[];
    for (final s in rec.sourcesOf(SourceKind.photo)) {
      final all = ref
          .watch(inspectionEvidenceProvider(s.inspectionId ?? ''))
          .asData
          ?.value;
      final evidence = all?.where((e) => e.id == s.id).firstOrNull;
      if (evidence == null) continue;
      final incident = evidence.incidentId == null
          ? null
          : ref.watch(incidentProvider(evidence.incidentId!)).asData?.value;
      tiles.add(
        _PhotoTile(
          image: EvidenceImage(evidence: evidence),
          title: incident?.title ?? 'Evidencia',
          caption: incident == null
              ? evidence.id
              : '${incident.id}'
                    '${incident.confidence == null ? '' : ' · ${(incident.confidence! * 100).round()}%'}',
          onTap: incident == null
              ? null
              : () => context.push(AppRoutes.incident(incident.id)),
        ),
      );
    }
    if (tiles.isEmpty) return const SizedBox.shrink();
    return _Section(
      title: 'Evidencia fotográfica',
      trailing: 'Identidad protegida',
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final width = (box.maxWidth - AppSpacing.sm) / 2;
            return Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final t in tiles) SizedBox(width: width, child: t),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({
    required this.image,
    required this.title,
    required this.caption,
    this.onTap,
  });

  final Widget image;
  final String title;
  final String caption;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ObraCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(height: 96, width: double.infinity, child: image),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(title, style: theme.textTheme.labelMedium, maxLines: 2),
          const SizedBox(height: AppSpacing.xs),
          MonoCaption(caption),
        ],
      ),
    );
  }
}

class _VideoAndAudio extends ConsumerWidget {
  const _VideoAndAudio({required this.rec});

  final Recommendation rec;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final videos = rec.sourcesOf(SourceKind.videoMoment).toList();
    final fragments = rec
        .sourcesOf(SourceKind.transcriptFragment)
        .where((s) => s.excerpt != null)
        .toList();
    if (videos.isEmpty && fragments.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return _Section(
      title: 'Video y audio',
      children: [
        for (final v in videos)
          ObraCard(
            child: Row(
              children: [
                const Icon(LucideIcons.video, size: 18),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: MonoCaption(
                    '${ref.watch(inspectionProvider(v.id)).asData?.value?.name ?? v.id} · '
                    '${formatClock(v.at ?? Duration.zero)}',
                  ),
                ),
                Text(
                  'Sin video en la simulación',
                  style: theme.textTheme.labelSmall,
                ),
              ],
            ),
          ),
        for (final f in fragments)
          ObraCard(
            onTap: () => context.push(AppRoutes.recordingOf(f.id)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(LucideIcons.mic, size: 18),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: MonoCaption(
                        '${f.id} · ${formatClock(f.at ?? Duration.zero)}',
                      ),
                    ),
                    const SimulatedBadge(label: 'Transcripción simulada'),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Text('“${f.excerpt}”', style: theme.textTheme.bodyMedium),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Abrir audio y transcripción',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({required this.rec, required this.onStatus});

  final Recommendation rec;
  final ValueChanged<RecommendationStatus> onStatus;

  @override
  Widget build(BuildContext context) {
    final status = rec.status;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.lg),
      child: Column(
        children: [
          if (status == RecommendationStatus.pending) ...[
            ObraButton.primary(
              label: 'Validar',
              icon: LucideIcons.circleCheck,
              onPressed: () => onStatus(RecommendationStatus.validated),
            ),
            const SizedBox(height: AppSpacing.sm),
            ObraButton.secondary(
              label: 'Descartar',
              icon: LucideIcons.x,
              onPressed: () => onStatus(RecommendationStatus.discarded),
            ),
          ] else
            ObraButton.secondary(
              label: 'Volver a Por validar',
              icon: LucideIcons.undo2,
              onPressed: () => onStatus(RecommendationStatus.pending),
            ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children, this.trailing});

  final String title;
  final String? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(title: title, monoTrailing: trailing),
          const SizedBox(height: AppSpacing.sm),
          for (final c in children) ...[
            c,
            const SizedBox(height: AppSpacing.sm),
          ],
        ],
      ),
    );
  }
}
