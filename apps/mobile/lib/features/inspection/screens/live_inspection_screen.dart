import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart' hide ConnectionState;
import 'package:obravision_mobile/core/config/app_config.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/core/streaming/live_video_source.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/theme/app_typography.dart';
import 'package:obravision_mobile/core/utils/clock.dart';
import 'package:obravision_mobile/core/utils/formatters.dart';
import 'package:obravision_mobile/core/widgets/async_value_view.dart';
import 'package:obravision_mobile/core/widgets/live_video_view.dart';
import 'package:obravision_mobile/core/widgets/obra_button.dart';
import 'package:obravision_mobile/core/widgets/obra_card.dart';
import 'package:obravision_mobile/core/widgets/obra_dialogs.dart';
import 'package:obravision_mobile/core/widgets/section_header.dart';
import 'package:obravision_mobile/core/widgets/simulated_badge.dart';
import 'package:obravision_mobile/core/widgets/skeleton.dart';
import 'package:obravision_mobile/core/widgets/state_views.dart';
import 'package:obravision_mobile/core/widgets/status_chip.dart';
import 'package:obravision_mobile/features/devices/models/kit_device.dart';
import 'package:obravision_mobile/features/devices/providers/device_providers.dart';
import 'package:obravision_mobile/features/incidents/widgets/incident_card.dart';
import 'package:obravision_mobile/features/inspection/models/camera_source.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';
import 'package:obravision_mobile/features/inspection/providers/inspection_providers.dart';
import 'package:obravision_mobile/features/inspection/providers/live_providers.dart';
import 'package:obravision_mobile/features/inspection/screens/live_video_zoom_screen.dart';
import 'package:obravision_mobile/features/inspection/widgets/evidence_strip.dart';
import 'package:obravision_mobile/features/inspection/widgets/detection_overlay.dart';
import 'package:obravision_mobile/features/inspection/widgets/manual_incident_sheet.dart';

class LiveInspectionScreen extends ConsumerWidget {
  const LiveInspectionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(activeInspectionProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Inspección en vivo')),
      body: SafeArea(
        top: false,
        child: AsyncValueView<Inspection?>(
          value: active,
          loading: const Padding(
            padding: EdgeInsets.all(AppSpacing.pageMargin),
            child: SkeletonCard(),
          ),
          onRetry: () => ref.invalidate(activeInspectionProvider),
          data: (inspection) => inspection == null
              ? EmptyState(
                  title: 'No hay una inspección en curso',
                  message:
                      'Inicia una para ver el video y registrar hallazgos.',
                  actionLabel: 'Nueva inspección',
                  onAction: () => context.go(AppRoutes.inspection),
                )
              : _LiveBody(inspection: inspection),
        ),
      ),
    );
  }
}

class _LiveBody extends ConsumerStatefulWidget {
  const _LiveBody({required this.inspection});

  final Inspection inspection;

  @override
  ConsumerState<_LiveBody> createState() => _LiveBodyState();
}

class _LiveBodyState extends ConsumerState<_LiveBody>
    with WidgetsBindingObserver {
  var _foreground = true;
  var _busy = false;
  LiveVideoSource? _source;

  bool get _shouldPlay =>
      _foreground && widget.inspection.status == InspectionStatus.active;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _syncSource();
  }

  @override
  void didUpdateWidget(_LiveBody old) {
    super.didUpdateWidget(old);
    _syncSource();
  }

  void _syncSource() {
    final source = _source;
    if (source == null) return;
    unawaited(_shouldPlay ? source.start() : source.stop());
  }

  void _attach(LiveVideoSource source) {
    if (identical(_source, source)) return;
    _source = source;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && identical(_source, source)) _syncSource();
    });
  }

  Future<void> _guard(Future<void> Function() action) async {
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

  Future<void> _finish() async {
    final confirmed = await showObraConfirmDialog(
      context,
      title: 'Finalizar inspección',
      message:
          'Se cierra la sesión y se prepara un borrador de informe para que '
          'lo revises.',
      confirmLabel: 'Finalizar',
    );
    if (!confirmed || !mounted) return;
    final id = widget.inspection.id;
    final router = GoRouter.of(context);
    await _guard(() async {
      await _source?.stop();
      await ref.read(inspectionActionsProvider).finish(id);
      if (mounted) unawaited(router.pushReplacement(AppRoutes.reportOf(id)));
    });
  }

  @override
  Widget build(BuildContext context) {
    final inspection = widget.inspection;
    final theme = Theme.of(context);
    final sourceValue = ref.watch(liveVideoSourceProvider);
    final incidents = ref.watch(inspectionIncidentsProvider(inspection.id));
    final paused = inspection.status == InspectionStatus.paused;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageMargin,
        AppSpacing.sm,
        AppSpacing.pageMargin,
        AppSpacing.xl,
      ),
      children: [
        Text(inspection.name, style: theme.textTheme.titleLarge),
        Text(
          '${inspection.projectName} — ${inspection.location}',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        sourceValue.when(
          loading: () =>
              const AspectRatio(aspectRatio: 16 / 9, child: SkeletonBox()),
          error: (_, _) =>
              const ErrorState(message: 'No se pudo preparar el video.'),
          data: (source) {
            _attach(source);
            return LiveVideoView(
              source: source,
              paused: paused,
              onRetry: () {
                unawaited(source.stop().then((_) => source.start()));
              },
              overlay: source.isSimulated ? const _SimulatedBoxes() : null,
              onExpand: () => LiveVideoZoomScreen.open(context, source),
            );
          },
        ),
        const SizedBox(height: AppSpacing.md),
        _StatusRow(inspection: inspection, source: sourceValue.asData?.value),
        const SizedBox(height: AppSpacing.md),
        const _DetectionPanel(),
        const SizedBox(height: AppSpacing.lg),
        _SourceSelector(inspection: inspection),
        const SizedBox(height: AppSpacing.lg),
        SectionHeader(
          title: 'Hallazgos de esta sesión',
          actionLabel: 'Registrar',
          onAction: () => showManualIncidentSheet(context, ref, inspection),
        ),
        const SizedBox(height: AppSpacing.sm),
        incidents.when(
          loading: () => const SkeletonCard(),
          error: (_, _) => const Text('No se pudieron cargar los hallazgos.'),
          data: (list) => list.isEmpty
              ? Text(
                  'Aún no hay hallazgos. Registra uno si ves un riesgo.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                )
              : Column(
                  children: [
                    for (final incident in list) ...[
                      IncidentCard(
                        incident: incident,
                        now: ref.watch(clockProvider)(),
                        onTap: () =>
                            context.push(AppRoutes.incident(incident.id)),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                  ],
                ),
        ),
        const SizedBox(height: AppSpacing.lg),
        _EvidenceSection(inspectionId: inspection.id),
        const SizedBox(height: AppSpacing.lg),
        ObraButton.primary(
          label: 'Grabar nota de voz',
          icon: LucideIcons.mic,
          onPressed: () => context.push(AppRoutes.assistant, extra: true),
        ),
        const SizedBox(height: AppSpacing.sm),
        ObraButton.secondary(
          label: ref.watch(appConfigProvider).isMock
              ? 'Agente inteligente'
              : 'Observaciones y fotos',
          icon: LucideIcons.sparkles,
          onPressed: () => context.push(AppRoutes.assistant),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: ObraButton.secondary(
                label: paused ? 'Reanudar' : 'Pausar',
                icon: paused ? LucideIcons.play : LucideIcons.pause,
                onPressed: _busy
                    ? null
                    : () => _guard(() {
                        final actions = ref.read(inspectionActionsProvider);
                        return paused
                            ? actions.resume(inspection.id)
                            : actions.pause(inspection.id);
                      }),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: ObraButton.danger(
                label: 'Finalizar',
                icon: LucideIcons.square,
                onPressed: _busy ? null : _finish,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SimulatedBoxes extends ConsumerWidget {
  const _SimulatedBoxes();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final boxes =
        ref.watch(liveDetectionsProvider).asData?.value.boxes ?? const [];
    return DetectionOverlay(boxes: boxes);
  }
}

/// Only this widget rebuilds each second.
class _Timer extends ConsumerWidget {
  const _Timer({required this.inspection});

  final Inspection inspection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now =
        ref.watch(secondTickProvider).asData?.value ??
        ref.watch(clockProvider)();
    return Text(
      formatClock(inspection.elapsed(now)),
      style: ObraMono.large,
      semanticsLabel:
          'Tiempo de inspección ${formatClock(inspection.elapsed(now))}',
    );
  }
}

class _StatusRow extends ConsumerWidget {
  const _StatusRow({required this.inspection, required this.source});

  final Inspection inspection;
  final LiveVideoSource? source;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kit = ref.watch(kitProvider).asData?.value;
    final paused = inspection.status == InspectionStatus.paused;
    final kitState = kit?.state;
    return Row(
      children: [
        _Timer(inspection: inspection),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            alignment: WrapAlignment.end,
            children: [
              if (paused)
                const StatusChip(label: 'En pausa', tone: StatusTone.warning)
              else if (source != null)
                ValueListenableBuilder(
                  valueListenable: source!.status,
                  builder: (context, status, _) => _videoChip(status),
                ),
              if (kitState != null)
                StatusChip(
                  label: switch (kitState) {
                    ConnectionState.connected => 'Casco conectado',
                    ConnectionState.connecting => 'Casco conectando',
                    ConnectionState.error => 'Casco con error',
                    ConnectionState.disconnected => 'Casco desconectado',
                  },
                  tone: kitState == ConnectionState.connected
                      ? StatusTone.safe
                      : StatusTone.neutral,
                ),
            ],
          ),
        ),
      ],
    );
  }

  StatusChip _videoChip(VideoStatus status) => switch (status) {
    VideoStatus.live => const StatusChip(
      label: 'En vivo',
      tone: StatusTone.safe,
    ),
    VideoStatus.connecting => const StatusChip(
      label: 'Conectando',
      tone: StatusTone.info,
    ),
    VideoStatus.stalled => const StatusChip(
      label: 'Conectando',
      tone: StatusTone.info,
    ),
    VideoStatus.disconnected => const StatusChip(
      label: 'Detenido',
      tone: StatusTone.neutral,
    ),
    VideoStatus.error => const StatusChip(
      label: 'Error de video',
      tone: StatusTone.danger,
    ),
  };
}

class _DetectionPanel extends ConsumerWidget {
  const _DetectionPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final detections = ref.watch(liveDetectionsProvider).asData?.value;
    final muted = theme.colorScheme.onSurfaceVariant;

    Widget stat(String label, String value) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(label, style: theme.textTheme.labelSmall),
          ),
          Text(value, style: ObraMono.large),
        ],
      ),
    );

    return ObraCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Detección', style: theme.textTheme.titleMedium),
              ),
              if (detections?.simulated ?? false) const SimulatedBadge(),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (detections == null)
            Text('Esperando datos…', style: theme.textTheme.bodySmall)
          else if (!detections.available)
            Text(
              'Las cajas de detección vienen dibujadas en el video. El '
              'Vision Worker aún no entrega contadores a la app.',
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            )
          else ...[
            Row(
              children: [
                stat('Posibles faltas', '${detections.possibleViolations}'),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Toda detección requiere revisión de una persona.',
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            ),
          ],
        ],
      ),
    );
  }
}

class _SourceSelector extends ConsumerWidget {
  const _SourceSelector({required this.inspection});

  final Inspection inspection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    // The real server does not switch cameras during an inspection.
    if (!ref.watch(appConfigProvider).isMock) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Fuente de cámara', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          Text(inspection.source.label, style: theme.textTheme.bodyLarge),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Para usar otra cámara, finaliza esta inspección y crea una '
            'nueva.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Fuente de cámara', style: theme.textTheme.titleMedium),
        const SizedBox(height: AppSpacing.sm),
        SegmentedButton<CameraSource>(
          showSelectedIcon: false,
          segments: [
            for (final source in CameraSource.values)
              ButtonSegment(value: source, label: Text(source.label)),
          ],
          selected: {inspection.source},
          onSelectionChanged: (value) => unawaited(
            ref
                .read(inspectionActionsProvider)
                .changeSource(inspection.id, value.first),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Indica de dónde llega el video al Vision Worker. La app solo '
          'muestra el video procesado y no lo envía.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _EvidenceSection extends ConsumerWidget {
  const _EvidenceSection({required this.inspectionId});

  final String inspectionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final evidence = ref.watch(inspectionEvidenceProvider(inspectionId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: 'Evidencia',
          actionLabel: 'Capturar',
          onAction: () => context.push(AppRoutes.capture),
        ),
        const SizedBox(height: AppSpacing.sm),
        evidence.when(
          loading: () => const SkeletonCard(),
          error: (_, _) => const Text('No se pudo cargar la evidencia.'),
          data: (items) => items.isEmpty
              ? Text(
                  'Aún no hay fotos ni videos en esta sesión.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                )
              : EvidenceStrip(items: items),
        ),
      ],
    );
  }
}
