import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart' hide ConnectionState;
import 'package:obravision_mobile/core/config/app_config.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/theme/obra_colors.dart';
import 'package:obravision_mobile/core/utils/clock.dart';
import 'package:obravision_mobile/core/utils/formatters.dart';
import 'package:obravision_mobile/core/widgets/async_value_view.dart';
import 'package:obravision_mobile/core/widgets/metric_card.dart';
import 'package:obravision_mobile/core/widgets/obra_button.dart';
import 'package:obravision_mobile/core/widgets/obra_card.dart';
import 'package:obravision_mobile/core/widgets/obra_header.dart';
import 'package:obravision_mobile/core/widgets/section_header.dart';
import 'package:obravision_mobile/core/widgets/skeleton.dart';
import 'package:obravision_mobile/core/widgets/status_chip.dart';
import 'package:obravision_mobile/features/devices/models/hardware_kit.dart';
import 'package:obravision_mobile/features/devices/models/kit_device.dart';
import 'package:obravision_mobile/features/devices/providers/device_providers.dart';
import 'package:obravision_mobile/features/home/providers/home_providers.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';
import 'package:obravision_mobile/features/incidents/providers/incident_providers.dart';
import 'package:obravision_mobile/features/incidents/widgets/incident_card.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';
import 'package:obravision_mobile/features/inspection/providers/inspection_providers.dart';
import 'package:obravision_mobile/features/settings/providers/settings_providers.dart';

String _greeting(DateTime now) {
  if (now.hour < 12) return 'Buenos días';
  if (now.hour < 20) return 'Buenas tardes';
  return 'Buenas noches';
}

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(kitProvider);
    await Future.wait([
      ref.refresh(inspectionsProvider.future),
      ref.refresh(incidentsProvider.future),
    ]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = ref.watch(homeDataProvider);
    final supervisor = ref.watch(supervisorProvider).asData?.value;
    final hasCritical =
        ref
            .watch(incidentsProvider)
            .asData
            ?.value
            .any((i) => i.isOpen && i.severity == IncidentSeverity.critical) ??
        false;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageMargin,
                AppSpacing.sm,
                AppSpacing.pageMargin,
                AppSpacing.sm,
              ),
              child: ObraHeader(
                hasUnread: hasCritical,
                onNotifications: () => context.go(AppRoutes.incidents),
                avatar: supervisor == null
                    ? null
                    : ObraAvatar(
                        initials: supervisor.initials,
                        onTap: () => context.push(AppRoutes.profile),
                      ),
              ),
            ),
            Expanded(
              child: AsyncValueView<HomeData>(
                value: home,
                loading: const Padding(
                  padding: EdgeInsets.all(AppSpacing.pageMargin),
                  child: SkeletonCard(),
                ),
                onRetry: () {
                  ref
                    ..invalidate(inspectionsProvider)
                    ..invalidate(incidentsProvider);
                },
                data: (data) => RefreshIndicator(
                  onRefresh: () async => _refresh(ref),
                  child: _HomeBody(data: data),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeBody extends ConsumerWidget {
  const _HomeBody({required this.data});

  final HomeData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = context.obraColors;
    final now = ref.watch(clockProvider)();
    final supervisor = ref.watch(supervisorProvider).asData?.value;
    final project = ref.watch(activeProjectProvider).asData?.value;
    final kit = ref.watch(kitProvider);
    final active = data.activeInspection;
    final firstName = supervisor?.name.split(' ').first;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.pageMargin,
        AppSpacing.sm,
        AppSpacing.pageMargin,
        AppSpacing.bottomBarSpace(context),
      ),
      children: [
        Text(
          firstName == null ? _greeting(now) : '${_greeting(now)}, $firstName',
          style: theme.textTheme.headlineSmall,
        ),
        // The project has no endpoint: only shown with simulated data.
        if (project != null && ref.watch(appConfigProvider).isMock) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            '${project.name} — ${project.location}',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        // The kit status has no endpoint: only shown with simulated data.
        if (ref.watch(appConfigProvider).isMock) ...[
          _KitCard(kit: kit),
          const SizedBox(height: AppSpacing.md),
        ],
        _InspectionCta(active: active, now: now),
        const SizedBox(height: AppSpacing.lg),
        SectionHeader(title: 'Resumen de hoy', monoTrailing: formatDate(now)),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: MetricCard(
                label: 'Inspecciones',
                value: '${data.inspectionsToday}',
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: MetricCard(
                label: 'Detectadas',
                value: '${data.detectedToday}',
                valueColor: colors.warning,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: MetricCard(
                label: 'Resueltas',
                value: '${data.resolvedToday}',
                valueColor: colors.safe,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        SectionHeader(
          title: 'Incidencias abiertas',
          actionLabel: 'Ver todas',
          onAction: () => context.go(AppRoutes.incidents),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (data.recentIncidents.isEmpty)
          const _EmptyNote('No hay incidencias abiertas.')
        else
          for (final incident in data.recentIncidents) ...[
            IncidentCard(
              incident: incident,
              now: now,
              onTap: () => context.push(AppRoutes.incident(incident.id)),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        const SizedBox(height: AppSpacing.md),
        SectionHeader(
          title: 'Actividad reciente',
          actionLabel: 'Historial',
          onAction: () => context.go(AppRoutes.history),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (data.recentInspections.isEmpty)
          const _EmptyNote('Aún no hay inspecciones finalizadas.')
        else
          for (final inspection in data.recentInspections) ...[
            _ActivityTile(inspection: inspection, now: now),
            const SizedBox(height: AppSpacing.sm),
          ],
      ],
    );
  }
}

class _EmptyNote extends StatelessWidget {
  const _EmptyNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Text(
        text,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _KitCard extends StatelessWidget {
  const _KitCard({required this.kit});

  final AsyncValue<HardwareKit?> kit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final value = kit.asData?.value;

    final (String title, String subtitle, StatusChip? chip) = kit.when(
      loading: () => ('Kit de hardware', 'Consultando estado…', null),
      error: (_, _) => (
        'Kit de hardware',
        'No se pudo consultar el estado',
        const StatusChip(label: 'Sin datos', tone: StatusTone.neutral),
      ),
      data: (kit) {
        if (kit == null) {
          return (
            'Sin kit vinculado',
            'Vincula el casco para inspeccionar',
            null,
          );
        }
        final battery = kit.deviceWithRole(DeviceRole.camera)?.batteryPercent;
        final (label, tone) = switch (kit.state) {
          ConnectionState.connected => ('Conectado', StatusTone.safe),
          ConnectionState.connecting => ('Conectando', StatusTone.info),
          ConnectionState.error => ('Con error', StatusTone.danger),
          ConnectionState.disconnected => ('Desconectado', StatusTone.warning),
        };
        return (
          kit.name,
          battery == null ? 'Sin lectura de batería' : 'Batería $battery %',
          StatusChip(label: label, tone: tone),
        );
      },
    );

    return Semantics(
      button: true,
      label: '$title, $subtitle',
      child: ObraCard(
        onTap: () => context.push(AppRoutes.devices),
        child: Row(
          children: [
            Icon(
              LucideIcons.hardHat,
              color: value?.state == ConnectionState.connected
                  ? context.obraColors.safe
                  : muted,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleMedium),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(color: muted),
                  ),
                ],
              ),
            ),
            ?chip,
            const SizedBox(width: AppSpacing.xs),
            Icon(LucideIcons.chevronRight, size: 18, color: muted),
          ],
        ),
      ),
    );
  }
}

class _InspectionCta extends StatelessWidget {
  const _InspectionCta({required this.active, required this.now});

  final Inspection? active;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final inspection = active;
    final paused = inspection?.status == InspectionStatus.paused;
    return ObraCard(
      elevated: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            inspection == null
                ? 'Iniciar inspección'
                : paused
                ? 'Inspección en pausa'
                : 'Inspección en curso',
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            inspection == null
                ? 'Activa la visión por computador en vivo y el registro por '
                      'voz desde tu casco o tu celular.'
                : '${inspection.name} · ${inspection.location}',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          ObraButton.primary(
            label: inspection == null ? 'Iniciar inspección' : 'Continuar',
            icon: LucideIcons.play,
            onPressed: () => inspection == null
                ? context.go(AppRoutes.inspection)
                : context.push(AppRoutes.liveInspection),
          ),
        ],
      ),
    );
  }
}

class _ActivityTile extends StatelessWidget {
  const _ActivityTile({required this.inspection, required this.now});

  final Inspection inspection;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final duration = inspection.elapsed(now);
    return Semantics(
      button: true,
      label: inspection.name,
      child: ObraCard(
        onTap: () => context.go(AppRoutes.history),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(inspection.name, style: theme.textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    '${formatMoment(inspection.startedAt, now)} · '
                    '${formatDuration(duration)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              LucideIcons.chevronRight,
              size: 18,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}
