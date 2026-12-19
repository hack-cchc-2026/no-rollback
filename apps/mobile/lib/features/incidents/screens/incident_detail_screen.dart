import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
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

class IncidentDetailScreen extends ConsumerWidget {
  const IncidentDetailScreen({required this.incidentId, super.key});

  final String incidentId;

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
              : _Body(incident: incident),
        ),
      ),
    );
  }
}

class _Body extends ConsumerStatefulWidget {
  const _Body({required this.incident});

  final Incident incident;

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

  @override
  Widget build(BuildContext context) {
    final incident = widget.incident;
    final theme = Theme.of(context);
    final now = ref.watch(clockProvider)();
    final evidence = ref.watch(incidentEvidenceProvider(incident.id));
    final muted = theme.colorScheme.onSurfaceVariant;
    final photos = evidence.asData?.value.where((e) => e.kind.name == 'photo');
    final photo = photos == null || photos.isEmpty ? null : photos.first;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageMargin,
        AppSpacing.sm,
        AppSpacing.pageMargin,
        AppSpacing.xl,
      ),
      children: [
        if (photo != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.card),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: EvidenceImage(evidence: photo),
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
        else ...[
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
