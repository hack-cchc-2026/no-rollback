import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/utils/clock.dart';
import 'package:obravision_mobile/core/utils/formatters.dart';
import 'package:obravision_mobile/core/widgets/async_value_view.dart';
import 'package:obravision_mobile/core/widgets/evidence_image.dart';
import 'package:obravision_mobile/core/widgets/obra_button.dart';
import 'package:obravision_mobile/core/widgets/obra_card.dart';
import 'package:obravision_mobile/core/widgets/obra_dialogs.dart';
import 'package:obravision_mobile/core/widgets/skeleton.dart';
import 'package:obravision_mobile/core/widgets/state_views.dart';
import 'package:obravision_mobile/core/widgets/status_chip.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';
import 'package:obravision_mobile/features/incidents/providers/incident_providers.dart';
import 'package:obravision_mobile/features/incidents/widgets/incident_card.dart';
import 'package:obravision_mobile/features/inspection/models/evidence.dart';
import 'package:obravision_mobile/features/inspection/models/recorded_video.dart';
import 'package:obravision_mobile/features/inspection/providers/inspection_providers.dart';
import 'package:obravision_mobile/features/inspection/screens/photo_viewer_screen.dart';
import 'package:obravision_mobile/features/inspection/screens/video_player_screen.dart';

class IncidentDetailScreen extends ConsumerWidget {
  const IncidentDetailScreen({
    required this.incidentId,
    this.fromReport = false,
    super.key,
  });

  final String incidentId;

  /// Opened from a report: its findings are reviewed there, so the review
  /// buttons stay out.
  final bool fromReport;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(incidentProvider(incidentId));
    return Scaffold(
      appBar: AppBar(title: const Text('Detalle de incidencia')),
      body: SafeArea(
        top: false,
        child: AsyncValueView<Incident?>(
          value: value,
          loading: const Padding(
            padding: EdgeInsets.all(AppSpacing.pageMargin),
            child: SkeletonCard(),
          ),
          onRetry: () => ref.invalidate(incidentProvider(incidentId)),
          data: (incident) => incident == null
              ? const EmptyState(
                  title: 'Incidencia no encontrada',
                  message:
                      'Puede que haya sido eliminada al restablecer los datos.',
                )
              : _Body(incident: incident, fromReport: fromReport),
        ),
      ),
    );
  }
}

class _Body extends ConsumerStatefulWidget {
  const _Body({required this.incident, required this.fromReport});

  final Incident incident;
  final bool fromReport;

  @override
  ConsumerState<_Body> createState() => _BodyState();
}

class _BodyState extends ConsumerState<_Body> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } on AppFailure catch (failure) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(failure.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resolve() async {
    final confirmed = await showObraConfirmDialog(
      context,
      title: 'Marcar como resuelta',
      message:
          'Confirmas que "${widget.incident.title}" ya fue corregida en terreno.',
      confirmLabel: 'Marcar resuelta',
    );
    if (!confirmed) return;
    await _run(
      () => ref.read(incidentActionsProvider).resolve(widget.incident.id),
    );
  }

  Future<void> _dismiss() async {
    final confirmed = await showObraConfirmDialog(
      context,
      title: 'Descartar incidencia',
      message:
          'Indicas que "${widget.incident.title}" no fue una falta real. '
          'No aparecerá en el informe.',
      confirmLabel: 'Descartar',
    );
    if (!confirmed) return;
    await _run(
      () => ref.read(incidentActionsProvider).dismiss(widget.incident.id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final incident = widget.incident;
    final theme = Theme.of(context);
    final now = ref.watch(clockProvider)();
    final evidence = ref.watch(incidentEvidenceProvider(incident.id));
    final muted = theme.colorScheme.onSurfaceVariant;
    final photos = [
      for (final url in incident.photoUrls) _serverPhoto(incident, url),
      ...?evidence.asData?.value.where((e) => e.kind == EvidenceKind.photo),
    ];
    final inspection = ref
        .watch(inspectionProvider(incident.inspectionId))
        .asData
        ?.value;
    final video = inspection == null ? null : recordedVideoOf(inspection);

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageMargin,
        AppSpacing.sm,
        AppSpacing.pageMargin,
        AppSpacing.xl,
      ),
      children: [
        if (photos.isNotEmpty) ...[
          _PhotoGallery(photos: photos),
          const SizedBox(height: AppSpacing.md),
        ],
        if (photos.isEmpty && incident.isVision) ...[
          ObraCard(
            child: Row(
              children: [
                Icon(LucideIcons.imageOff, color: muted),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    video == null
                        ? 'Esta incidencia no tiene fotos. Cuando termine la '
                              'inspección podrás decidir con el video.'
                        : 'Esta incidencia no tiene fotos. Decide con el '
                              'video.',
                    style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (video != null && incident.startedMs != null) ...[
          ObraButton.secondary(
            label: 'Ver en el video',
            icon: LucideIcons.circlePlay,
            onPressed: () => context.push(
              AppRoutes.videoPlayer,
              extra: VideoPlayerArgs(
                video,
                startAt: videoStartFor(incident.startedMs!),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            StatusChip(
              label: severityLabel(incident.severity),
              tone: severityTone(incident),
              filled: !incident.isResolved,
            ),
            StatusChip(
              label: statusLabel(incident.status),
              tone: incident.isResolved ? StatusTone.safe : StatusTone.neutral,
            ),
            StatusChip(
              label: incident.isVision
                  ? 'Detección por visión'
                  : 'Registro manual',
              tone: StatusTone.info,
              icon: incident.isVision
                  ? LucideIcons.scanEye
                  : LucideIcons.pencil,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(incident.title, style: theme.textTheme.headlineSmall),
        const SizedBox(height: AppSpacing.md),
        ObraCard(
          child: Column(
            children: [
              _InfoRow(label: 'Ubicación', value: incident.location),
              _InfoRow(
                label: 'Detectada',
                value: formatMoment(incident.detectedAt, now),
              ),
              _InfoRow(label: 'Categoría', value: incident.category),
              _InfoRow(label: 'Inspección', value: incident.inspectionId),
              if (incident.confidence != null)
                _InfoRow(
                  label: 'Confianza',
                  value: '${(incident.confidence! * 100).round()} %',
                ),
              if (incident.resolvedAt != null)
                _InfoRow(
                  label: 'Resuelta',
                  value: formatMoment(incident.resolvedAt!, now),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Text('Descripción', style: theme.textTheme.titleMedium),
        const SizedBox(height: AppSpacing.xs),
        Text(
          incident.description,
          style: theme.textTheme.bodyMedium?.copyWith(color: muted),
        ),
        if (incident.requiresHumanReview) ...[
          const SizedBox(height: AppSpacing.md),
          Text(
            'Posible falta detectada por el sistema: requiere confirmación de '
            'una persona. No es una sanción automática.',
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          ),
        ],
        if (incident.correctiveAction != null) ...[
          const SizedBox(height: AppSpacing.md),
          Text('Acción correctiva', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.xs),
          Text(
            incident.correctiveAction!,
            style: theme.textTheme.bodyMedium?.copyWith(color: muted),
          ),
        ],
        if (incident.resolutionNote != null) ...[
          const SizedBox(height: AppSpacing.md),
          Text('Nota de cierre', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.xs),
          Text(
            incident.resolutionNote!,
            style: theme.textTheme.bodyMedium?.copyWith(color: muted),
          ),
        ],
        if (!widget.fromReport || !incident.needsReview) ...[
          const SizedBox(height: AppSpacing.lg),
          if (incident.isResolved)
            ObraButton.secondary(
              label: 'Reabrir incidencia',
              icon: LucideIcons.rotateCcw,
              onPressed: _busy
                  ? null
                  : () => _run(
                      () => ref
                          .read(incidentActionsProvider)
                          .setStatus(incident.id, IncidentStatus.pending),
                    ),
            )
          else if (incident.needsReview) ...[
            ObraButton.primary(
              label: 'Confirmar incidencia',
              icon: LucideIcons.check,
              loading: _busy,
              onPressed: _busy
                  ? null
                  : () => _run(
                      () => ref
                          .read(incidentActionsProvider)
                          .setStatus(incident.id, IncidentStatus.inProgress),
                    ),
            ),
            const SizedBox(height: AppSpacing.sm),
            ObraButton.secondary(
              label: 'Descartar',
              icon: LucideIcons.x,
              onPressed: _busy ? null : _dismiss,
            ),
          ] else ...[
            ObraButton.primary(
              label: 'Marcar resuelta',
              icon: LucideIcons.check,
              loading: _busy,
              onPressed: _busy ? null : _resolve,
            ),
            if (incident.status == IncidentStatus.pending) ...[
              const SizedBox(height: AppSpacing.sm),
              ObraButton.secondary(
                label: 'Marcar en curso',
                icon: LucideIcons.hardHat,
                onPressed: _busy
                    ? null
                    : () => _run(
                        () => ref
                            .read(incidentActionsProvider)
                            .setStatus(incident.id, IncidentStatus.inProgress),
                      ),
              ),
            ],
          ],
        ],
      ],
    );
  }
}

Evidence _serverPhoto(Incident incident, String url) => Evidence(
  id: url,
  inspectionId: incident.inspectionId,
  kind: EvidenceKind.photo,
  storage: EvidenceStorage.network,
  path: url,
  capturedAt: incident.detectedAt,
  incidentId: incident.id,
  uploaded: true,
);

/// The first photo big and the rest as thumbnails; any of them opens the
/// full-screen viewer, where they can be zoomed and swiped.
class _PhotoGallery extends StatelessWidget {
  const _PhotoGallery({required this.photos});

  final List<Evidence> photos;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: () => PhotoViewerScreen.open(context, photos, 0),
          child: Semantics(
            label: 'Foto de evidencia, toca para ampliar',
            image: true,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.card),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: EvidenceImage(evidence: photos.first),
              ),
            ),
          ),
        ),
        if (photos.length > 1) ...[
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            height: 64,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: photos.length,
              separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
              itemBuilder: (context, i) => GestureDetector(
                onTap: () => PhotoViewerScreen.open(context, photos, i),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: EvidenceImage(evidence: photos[i]),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 104,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(child: Text(value, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}
