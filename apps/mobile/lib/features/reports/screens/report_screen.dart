import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/config/app_config.dart';
import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/utils/clock.dart';
import 'package:obravision_mobile/core/utils/formatters.dart';
import 'package:obravision_mobile/core/widgets/async_value_view.dart';
import 'package:obravision_mobile/core/widgets/metric_card.dart';
import 'package:obravision_mobile/core/widgets/obra_button.dart';
import 'package:obravision_mobile/core/widgets/obra_card.dart';
import 'package:obravision_mobile/core/widgets/obra_dialogs.dart';
import 'package:obravision_mobile/core/widgets/simulated_badge.dart';
import 'package:obravision_mobile/core/widgets/skeleton.dart';
import 'package:obravision_mobile/core/widgets/state_views.dart';
import 'package:obravision_mobile/core/widgets/status_chip.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';
import 'package:obravision_mobile/features/incidents/providers/incident_providers.dart';
import 'package:obravision_mobile/features/incidents/widgets/incident_card.dart';
import 'package:obravision_mobile/features/inspection/models/evidence.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';
import 'package:obravision_mobile/features/inspection/models/observation.dart';
import 'package:obravision_mobile/features/inspection/models/recorded_video.dart';
import 'package:obravision_mobile/features/inspection/providers/assistant_providers.dart';
import 'package:obravision_mobile/features/inspection/providers/inspection_providers.dart';
import 'package:obravision_mobile/features/inspection/widgets/evidence_strip.dart';
import 'package:obravision_mobile/features/reports/models/report.dart';
import 'package:obravision_mobile/features/reports/models/report_staleness.dart';
import 'package:obravision_mobile/features/reports/providers/report_providers.dart';
import 'package:obravision_mobile/features/recordings/providers/recording_providers.dart';
import 'package:obravision_mobile/features/reports/widgets/note_text_sheet.dart';
import 'package:obravision_mobile/features/reports/widgets/report_text_sheet.dart';
import 'package:obravision_mobile/features/settings/providers/settings_providers.dart';

/// Report of one inspection: a draft a person edits, reviews finding by
/// finding and approves; once approved it is read-only.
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
      if (current == null) {
        return _NoReport(
          inspection: found,
          incidents: [
            for (final i in incidents.requireValue)
              if (i.inspectionId == found.id) i,
          ],
        );
      }
      return _ReportBody(
        report: current,
        inspection: found,
        incidents: incidents.requireValue,
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Informe de observación preventiva')),
      body: SafeArea(top: false, child: body()),
    );
  }
}

class _NoReport extends ConsumerStatefulWidget {
  const _NoReport({required this.inspection, required this.incidents});

  final Inspection inspection;
  final List<Incident> incidents;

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
    final now = ref.watch(clockProvider)();
    final toReview = widget.incidents.where((i) => i.needsReview).length;
    // The server writes the report from the reviews, so they come first.
    final mustReview = !ref.watch(appConfigProvider).isMock && toReview > 0;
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
              'Primero revisa las incidencias de ${widget.inspection.name}: '
              'confirma o descarta cada una. Después genera el borrador, que '
              'una persona debe revisar antes de aprobarlo.',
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
            if (widget.incidents.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              for (final incident in widget.incidents)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: IncidentCard(
                    incident: incident,
                    now: now,
                    onTap: () => context.push(AppRoutes.incident(incident.id)),
                  ),
                ),
            ],
            const SizedBox(height: AppSpacing.md),
            if (mustReview)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Text(
                  toReview == 1
                      ? 'Falta revisar 1 incidencia.'
                      : 'Faltan por revisar $toReview incidencias.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ObraButton.primary(
              label: 'Generar borrador',
              icon: LucideIcons.sparkles,
              loading: _generating,
              onPressed: _generating || mustReview ? null : _generate,
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportBody extends ConsumerStatefulWidget {
  const _ReportBody({
    required this.report,
    required this.inspection,
    required this.incidents,
  });

  final Report report;
  final Inspection inspection;
  final List<Incident> incidents;

  @override
  ConsumerState<_ReportBody> createState() => _ReportBodyState();
}

class _ReportBodyState extends ConsumerState<_ReportBody> {
  bool _busy = false;
  String? _error;

  Report get report => widget.report;

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on AppFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit() async {
    final texts = await showReportTextSheet(
      context,
      summary: report.summary,
      notes: report.supervisorNotes,
    );
    if (texts == null) return;
    final summaryChanged = texts.summary != report.summary;
    await _run(
      () => ref
          .read(reportActionsProvider)
          .save(
            report.copyWith(
              summary: texts.summary,
              supervisorNotes: texts.notes,
              // A person rewrote it: it is no longer the simulated text.
              simulated: summaryChanged ? false : null,
            ),
          ),
    );
  }

  Future<void> _decide(Finding finding, FindingDecision decision) => _run(
    () => ref
        .read(reportActionsProvider)
        .save(
          report.copyWith(
            findings: [
              for (final f in report.findings)
                f.incidentId == finding.incidentId
                    ? f.withDecision(decision)
                    : f,
            ],
          ),
        ),
  );

  Future<void> _regenerate() async {
    final confirmed = await showObraConfirmDialog(
      context,
      title: 'Generar el informe de nuevo',
      message:
          'Se crea un informe nuevo con tus revisiones actuales. Se borran '
          'las correcciones que hiciste a este borrador (resumen, notas y '
          'textos de los hallazgos).',
      confirmLabel: 'Generar de nuevo',
    );
    if (!confirmed) return;
    await _run(
      () => ref.read(reportActionsProvider).regenerate(report.inspectionId),
    );
  }

  Future<void> _approve() async {
    final confirmed = await showObraConfirmDialog(
      context,
      title: 'Aprobar informe',
      message:
          'Después de aprobarlo no podrás editarlo. Confirma que revisaste '
          'los hallazgos y el resumen.',
      confirmLabel: 'Aprobar',
    );
    if (!confirmed) return;
    await _run(() => ref.read(reportActionsProvider).approve(report));
  }

  @override
  Widget build(BuildContext context) {
    final inspection = widget.inspection;
    final incidents = widget.incidents;
    final editable = !report.isApproved;
    final pending = report.findings
        .where((f) => f.decision == FindingDecision.pending)
        .length;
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
        if (reportIsOutdated(report, incidents)) ...[
          _OutdatedBanner(busy: _busy, onRegenerate: _regenerate),
          const SizedBox(height: AppSpacing.md),
        ],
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
            if (editable)
              const StatusChip(
                label: 'Requiere revisión humana',
                tone: StatusTone.info,
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(inspection.name, style: theme.textTheme.headlineSmall),
        const SizedBox(height: AppSpacing.xs),
        Text(
          '${inspection.projectName} — ${inspection.location}',
          style: theme.textTheme.bodyMedium?.copyWith(color: muted),
        ),
        const SizedBox(height: AppSpacing.md),
        _TourCard(
          inspection: inspection,
          professional: ref.watch(supervisorProvider).asData?.value.name,
        ),
        const SizedBox(height: AppSpacing.lg),
        Row(
          children: [
            Expanded(
              child: Text(
                'Resumen ejecutivo',
                style: theme.textTheme.titleMedium,
              ),
            ),
            if (editable)
              TextButton.icon(
                onPressed: _busy ? null : _edit,
                icon: const Icon(LucideIcons.pencil, size: 16),
                label: const Text('Editar'),
              ),
          ],
        ),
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
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Son posibles faltas observadas. La causa y las medidas '
          'preventivas las determina el profesional.',
          style: theme.textTheme.bodySmall?.copyWith(color: muted),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (report.findings.isEmpty)
          Text(
            'No se registraron hallazgos en esta inspección.',
            style: theme.textTheme.bodyMedium?.copyWith(color: muted),
          )
        else
          for (final finding in report.findings) ...[
            _FindingTile(
              finding: finding,
              incident: byId[finding.incidentId],
              editable: editable && !_busy,
              onDecide: (decision) => _decide(finding, decision),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        const SizedBox(height: AppSpacing.md),
        _Observations(inspectionId: inspection.id, editable: editable),
        if (inspection.videoUrl != null) ...[
          const SizedBox(height: AppSpacing.md),
          Text('Video de la inspección', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          ObraCard(
            onTap: () => context.push(
              AppRoutes.videoPlayer,
              extra: recordedVideoOf(inspection),
            ),
            child: Row(
              children: [
                const Icon(LucideIcons.circlePlay),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    'Ver el video grabado (rostros cubiertos)',
                    style: theme.textTheme.bodyLarge,
                  ),
                ),
                Icon(LucideIcons.chevronRight, size: 18, color: muted),
              ],
            ),
          ),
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
            'Observaciones del profesional',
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
        if (_error != null) ...[
          Text(
            _error!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (editable) ...[
          if (pending > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Text(
                pending == 1
                    ? 'Falta revisar 1 hallazgo para poder aprobar.'
                    : 'Faltan revisar $pending hallazgos para poder aprobar.',
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
            ),
          ObraButton.primary(
            label: 'Aprobar informe',
            icon: LucideIcons.badgeCheck,
            loading: _busy,
            onPressed: _busy || pending > 0 ? null : _approve,
          ),
        ] else
          Text(
            'Aprobado el ${formatMoment(report.approvedAt!, now)}. '
            'Ya no se puede editar.',
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          ),
      ],
    );
  }
}

class _FindingTile extends StatelessWidget {
  const _FindingTile({
    required this.finding,
    required this.incident,
    required this.editable,
    required this.onDecide,
  });

  final Finding finding;
  final Incident? incident;
  final bool editable;
  final ValueChanged<FindingDecision> onDecide;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final found = incident;
    final discarded = finding.decision == FindingDecision.discarded;
    final (String label, StatusTone tone) = switch (finding.decision) {
      FindingDecision.pending => ('Pendiente de revisión', StatusTone.neutral),
      FindingDecision.confirmed => ('Confirmado', StatusTone.info),
      FindingDecision.discarded => ('Descartado', StatusTone.neutral),
    };
    final title = found?.title ?? finding.incidentId;
    return ObraCard(
      onTap: found == null
          ? null
          : () => context.push(AppRoutes.incident(found.id), extra: true),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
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
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        decoration: discarded
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                    if (found != null)
                      Text(
                        '${found.location} · ${formatTime(found.detectedAt)}',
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
          if (editable) ...[
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                if (finding.decision != FindingDecision.confirmed)
                  Expanded(
                    child: ObraButton.secondary(
                      label: 'Confirmar',
                      onPressed: () => onDecide(FindingDecision.confirmed),
                    ),
                  ),
                if (finding.decision == FindingDecision.pending)
                  const SizedBox(width: AppSpacing.sm),
                if (finding.decision != FindingDecision.discarded)
                  Expanded(
                    child: ObraButton.secondary(
                      label: 'Descartar',
                      onPressed: () => onDecide(FindingDecision.discarded),
                    ),
                  ),
                if (finding.decision != FindingDecision.pending) ...[
                  const SizedBox(width: AppSpacing.sm),
                  TextButton(
                    onPressed: () => onDecide(FindingDecision.pending),
                    child: const Text('Deshacer'),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Warns that incident reviews changed after the report was written.
class _OutdatedBanner extends StatelessWidget {
  const _OutdatedBanner({required this.busy, required this.onRegenerate});

  final bool busy;
  final VoidCallback onRegenerate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ObraCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.triangleAlert, color: theme.colorScheme.error),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'El informe quedó desactualizado',
                  style: theme.textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Cambiaste la revisión de alguna incidencia después de generarlo. '
            'Si lo generas de nuevo se borran las correcciones que hiciste.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          ObraButton.secondary(
            label: 'Generar de nuevo',
            icon: LucideIcons.refreshCw,
            onPressed: busy ? null : onRegenerate,
          ),
        ],
      ),
    );
  }
}

/// Who, where and when: the identification of the walk-through.
class _TourCard extends StatelessWidget {
  const _TourCard({required this.inspection, required this.professional});

  final Inspection inspection;
  final String? professional;

  @override
  Widget build(BuildContext context) {
    final started = inspection.startedAt;
    final ended = inspection.endedAt;
    final rows = [
      ('Obra', inspection.projectName),
      ('Sector', inspection.location),
      if (professional != null) ('Profesional', professional!),
      ('Fecha', formatDate(started)),
      (
        'Horario',
        ended == null
            ? 'Desde las ${formatTime(started)}'
            : '${formatTime(started)} a ${formatTime(ended)}',
      ),
    ];
    final theme = Theme.of(context);
    return ObraCard(
      child: Column(
        children: [
          for (final (label, value) in rows)
            Padding(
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
                  Expanded(
                    child: Text(value, style: theme.textTheme.bodyMedium),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The voice and text notes of the walk-through, with their transcription.
/// While the server is still transcribing the list refreshes by itself.
class _Observations extends ConsumerStatefulWidget {
  const _Observations({required this.inspectionId, required this.editable});

  final String inspectionId;
  final bool editable;

  @override
  ConsumerState<_Observations> createState() => _ObservationsState();
}

class _ObservationsState extends ConsumerState<_Observations> {
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _followTranscription(List<Observation> notes) {
    final waiting = notes.any((o) => o.transcription.inProgress);
    if (waiting && _timer == null) {
      _timer = Timer.periodic(
        const Duration(seconds: 5),
        (_) => ref.invalidate(observationsProvider(widget.inspectionId)),
      );
    } else if (!waiting) {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final notes =
        ref.watch(observationsProvider(widget.inspectionId)).asData?.value ??
        const <Observation>[];
    _followTranscription(notes);
    final sorted = [...notes]
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Observaciones del recorrido', style: theme.textTheme.titleMedium),
        const SizedBox(height: AppSpacing.xs),
        if (sorted.isEmpty)
          Text(
            'No se registraron notas de voz ni de texto.',
            style: theme.textTheme.bodyMedium?.copyWith(color: muted),
          )
        else ...[
          if (widget.editable)
            Text(
              'Toca una nota para corregir su texto antes de aprobar el '
              'informe.',
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            ),
          const SizedBox(height: AppSpacing.sm),
          for (final note in sorted) ...[
            ObraCard(
              onTap: widget.editable ? () => _correct(note) : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        note.audioPath != null
                            ? LucideIcons.mic
                            : LucideIcons.fileText,
                        size: 16,
                        color: muted,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Text(
                        formatTime(note.createdAt),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: muted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(_text(note), style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ],
      ],
    );
  }

  Future<void> _correct(Observation note) async {
    if (note.transcription.inProgress) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('El servidor aún está transcribiendo esta nota.'),
        ),
      );
      return;
    }
    try {
      final current = await freshNoteText(ref, note);
      if (!mounted) return;
      final text = await showNoteTextSheet(context, text: current);
      if (text == null || text == current || !mounted) return;
      await saveTranscript(ref, note.id, text);
    } on AppFailure catch (failure) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(failure.message)));
    }
  }

  /// The note as written, with the state of its transcription after it.
  String _text(Observation note) {
    final status = switch (note.transcription) {
      TranscriptionStatus.pending ||
      TranscriptionStatus.running => 'Transcribiendo en el servidor…',
      TranscriptionStatus.failed =>
        note.transcriptionError ?? 'No se pudo transcribir el audio.',
      _ => null,
    };
    return [
      if (note.text.isNotEmpty) note.text,
      ?status,
      if (note.text.isEmpty && status == null) 'Sin texto.',
    ].join('\n\n');
  }
}
