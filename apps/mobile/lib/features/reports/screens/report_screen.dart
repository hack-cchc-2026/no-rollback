import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/utils/clock.dart';
import 'package:obravision_mobile/core/utils/formatters.dart';
import 'package:obravision_mobile/core/widgets/async_value_view.dart';
import 'package:obravision_mobile/core/widgets/metric_card.dart';
import 'package:obravision_mobile/core/widgets/obra_button.dart';
import 'package:obravision_mobile/core/widgets/obra_card.dart';
import 'package:obravision_mobile/core/widgets/simulated_badge.dart';
import 'package:obravision_mobile/core/widgets/skeleton.dart';
import 'package:obravision_mobile/core/widgets/state_views.dart';
import 'package:obravision_mobile/core/widgets/status_chip.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';
import 'package:obravision_mobile/features/incidents/providers/incident_providers.dart';
import 'package:obravision_mobile/features/incidents/widgets/incident_card.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';
import 'package:obravision_mobile/features/inspection/models/evidence.dart';
import 'package:obravision_mobile/features/inspection/providers/inspection_providers.dart';
import 'package:obravision_mobile/features/inspection/widgets/evidence_strip.dart';
import 'package:obravision_mobile/features/reports/models/report.dart';
import 'package:obravision_mobile/features/reports/providers/report_providers.dart';

/// Read-only view of the report of one inspection. Editing and approval
/// arrive with the report flow.
class ReportScreen extends ConsumerWidget {
  const ReportScreen({required this.inspectionId, super.key});

  final String inspectionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inspection = ref.watch(inspectionProvider(inspectionId));
    final report = ref.watch(reportOfInspectionProvider(inspectionId));
    final incidents = ref.watch(incidentsProvider);

    void retry() {
      ref
        ..invalidate(inspectionProvider(inspectionId))
        ..invalidate(reportOfInspectionProvider(inspectionId))
        ..invalidate(incidentsProvider);
    }

    Widget body() {
      for (final source in [inspection, report, incidents]) {
        if (source.hasError) {
          return AsyncValueView<Object?>(
            value: AsyncError(source.error!, source.stackTrace!),
            data: (_) => const SizedBox.shrink(),
            onRetry: retry,
          );
        }
      }
      if (!inspection.hasValue || !report.hasValue || !incidents.hasValue) {
        return const Padding(
          padding: EdgeInsets.all(AppSpacing.pageMargin),
          child: SkeletonCard(),
        );
      }
      final found = inspection.requireValue;
      if (found == null) {
        return const EmptyState(
          title: 'Inspección no encontrada',
          message: 'Puede que haya sido eliminada al restablecer los datos.',
        );
      }
      final current = report.requireValue;
      if (current == null) return _NoReport(inspection: found);
      return _ReportBody(
        report: current,
        inspection: found,
        incidents: incidents.requireValue,
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Informe de inspección')),
      body: body(),
    );
  }
}

class _NoReport extends ConsumerStatefulWidget {
  const _NoReport({required this.inspection});

  final Inspection inspection;

  @override
  ConsumerState<_NoReport> createState() => _NoReportState();
}

class _NoReportState extends ConsumerState<_NoReport> {
  bool _generating = false;
  String? _error;

  Future<void> _generate() async {
    setState(() {
      _generating = true;
      _error = null;
    });
    try {
      await ref.read(reportActionsProvider).generateDraft(widget.inspection.id);
    } on AppFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.pageMargin),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              LucideIcons.fileText,
              size: 40,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'Aún no hay informe',
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Genera un borrador a partir de ${widget.inspection.name}. '
              'Una persona debe revisarlo antes de aprobarlo.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                _error!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
                textAlign: TextAlign.center,
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            ObraButton.primary(
              label: 'Generar borrador',
              icon: LucideIcons.sparkles,
              loading: _generating,
              onPressed: _generating ? null : _generate,
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportBody extends ConsumerWidget {
  const _ReportBody({
    required this.report,
    required this.inspection,
    required this.incidents,
  });

  final Report report;
  final Inspection inspection;
  final List<Incident> incidents;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final now = ref.watch(clockProvider)();
    final byId = {for (final i in incidents) i.id: i};
    // Phone videos have no face protection and stay out of reports (D-020).
    final photos = [
      for (final e
          in ref
                  .watch(inspectionEvidenceProvider(inspection.id))
                  .asData
                  ?.value ??
              const <Evidence>[])
        if (e.kind == EvidenceKind.photo) e,
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageMargin,
        AppSpacing.sm,
        AppSpacing.pageMargin,
        AppSpacing.xl,
      ),
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            StatusChip(
              label: report.isApproved ? 'Aprobado' : 'Borrador',
              tone: report.isApproved ? StatusTone.safe : StatusTone.warning,
            ),
            if (report.simulated)
              const SimulatedBadge(label: 'Resumen simulado'),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(inspection.name, style: theme.textTheme.headlineSmall),
        const SizedBox(height: AppSpacing.xs),
        Text(
          '${inspection.projectName} — ${inspection.location}',
          style: theme.textTheme.bodyMedium?.copyWith(color: muted),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text('Resumen ejecutivo', style: theme.textTheme.titleMedium),
        const SizedBox(height: AppSpacing.xs),
        Text(report.summary, style: theme.textTheme.bodyMedium),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Expanded(
              child: MetricCard(
                label: 'Duración',
                value: formatDuration(inspection.elapsed(now)),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: MetricCard(
                label: 'Hallazgos',
                value: '${report.activeFindings.length}',
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: MetricCard(
                label: 'Sin hallazgo',
                value: '${inspection.ppeChecks}',
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        Text('Riesgos y evidencia', style: theme.textTheme.titleMedium),
        const SizedBox(height: AppSpacing.sm),
        if (report.findings.isEmpty)
          Text(
            'No se registraron hallazgos en esta inspección.',
            style: theme.textTheme.bodyMedium?.copyWith(color: muted),
          )
        else
          for (final finding in report.findings) ...[
            _FindingTile(finding: finding, incident: byId[finding.incidentId]),
            const SizedBox(height: AppSpacing.sm),
          ],
        if (photos.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          Text('Fotos de la sesión', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          EvidenceStrip(items: photos),
        ],
        if (report.supervisorNotes.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          Text(
            'Observaciones del supervisor',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            report.supervisorNotes,
            style: theme.textTheme.bodyMedium?.copyWith(color: muted),
          ),
        ],
        if (report.actions.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          Text('Acciones correctivas', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          for (final action in report.actions)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: ObraCard(
                child: Row(
                  children: [
                    Icon(
                      action.completed
                          ? LucideIcons.circleCheck
                          : LucideIcons.circle,
                      size: 20,
                      color: muted,
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(action.title, style: theme.textTheme.titleSmall),
                          Text(
                            action.responsible,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      action.completed
                          ? 'Completada'
                          : action.dueAt == null
                          ? 'Sin plazo'
                          : formatMoment(action.dueAt!, now),
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                  ],
                ),
              ),
            ),
        ],
        const SizedBox(height: AppSpacing.md),
        Text(
          report.isApproved
              ? 'Aprobado el ${formatMoment(report.approvedAt!, now)}.'
              : 'Borrador pendiente de revisión humana.',
          style: theme.textTheme.bodySmall?.copyWith(color: muted),
        ),
      ],
    );
  }
}

class _FindingTile extends StatelessWidget {
  const _FindingTile({required this.finding, required this.incident});

  final Finding finding;
  final Incident? incident;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final found = incident;
    final (String label, StatusTone tone) = switch (finding.decision) {
      FindingDecision.pending => ('Por revisar', StatusTone.neutral),
      FindingDecision.confirmed => ('Confirmado', StatusTone.info),
      FindingDecision.discarded => ('Descartado', StatusTone.neutral),
    };
    return ObraCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (found != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                    child: StatusChip(
                      label: severityLabel(found.severity),
                      tone: severityTone(found),
                    ),
                  ),
                Text(
                  found?.title ?? finding.incidentId,
                  style: theme.textTheme.titleSmall,
                ),
                if (found != null)
                  Text(
                    found.location,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          StatusChip(label: label, tone: tone),
        ],
      ),
    );
  }
}
