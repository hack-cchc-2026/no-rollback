import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/utils/clock.dart';
import 'package:obravision_mobile/core/widgets/async_value_view.dart';
import 'package:obravision_mobile/core/widgets/metric_card.dart';
import 'package:obravision_mobile/core/theme/obra_colors.dart';
import 'package:obravision_mobile/features/incidents/providers/incident_providers.dart';
import 'package:obravision_mobile/features/incidents/widgets/incident_card.dart';

class IncidentsScreen extends ConsumerWidget {
  const IncidentsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(incidentsProvider);
    final filtered = ref.watch(filteredIncidentsProvider);
    final filter = ref.watch(incidentFilterProvider);
    final now = ref.watch(clockProvider)();
    final colors = context.obraColors;
    final summary = all.asData == null
        ? null
        : IncidentSummary.of(all.requireValue);

    return Scaffold(
      appBar: AppBar(title: const Text('Incidencias')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageMargin,
              AppSpacing.sm,
              AppSpacing.pageMargin,
              AppSpacing.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (summary != null) _Summary(summary: summary, colors: colors),
                const SizedBox(height: AppSpacing.md),
                const _FilterBar(),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => ref.refresh(incidentsProvider.future),
              child: AsyncValueView(
                value: filtered,
                onRetry: () => ref.invalidate(incidentsProvider),
                isEmpty: (list) => list.isEmpty,
                emptyTitle: 'Sin incidencias',
                emptyMessage: filter == IncidentFilter.all
                    ? 'Aún no hay incidencias registradas.'
                    : 'No hay incidencias con este filtro.',
                data: (list) => ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.pageMargin,
                    0,
                    AppSpacing.pageMargin,
                    AppSpacing.bottomBarClearance,
                  ),
                  itemCount: list.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.md),
                  itemBuilder: (context, index) => IncidentCard(
                    incident: list[index],
                    now: now,
                    onTap: () =>
                        context.push(AppRoutes.incident(list[index].id)),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.summary, required this.colors});

  final IncidentSummary summary;
  final ObraColors colors;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: MetricCard(
            label: 'Críticas',
            value: '${summary.critical}',
            valueColor: colors.danger,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: MetricCard(
            label: 'Advertencias',
            value: '${summary.warning}',
            valueColor: colors.warning,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: MetricCard(
            label: 'Resueltas',
            value: '${summary.resolved}',
            valueColor: colors.safe,
          ),
        ),
      ],
    );
  }
}

class _FilterBar extends ConsumerWidget {
  const _FilterBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(incidentFilterProvider);
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        for (final filter in IncidentFilter.values)
          ChoiceChip(
            label: Text(filter.label),
            selected: filter == selected,
            onSelected: (_) =>
                ref.read(incidentFilterProvider.notifier).select(filter),
          ),
      ],
    );
  }
}
