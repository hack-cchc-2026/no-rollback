import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/core/config/app_config.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/utils/formatters.dart';
import 'package:obravision_mobile/core/widgets/async_value_view.dart';
import 'package:obravision_mobile/core/widgets/filter_chip_row.dart';
import 'package:obravision_mobile/core/widgets/obra_card.dart';
import 'package:obravision_mobile/core/widgets/section_header.dart';
import 'package:obravision_mobile/core/widgets/simulated_badge.dart';
import 'package:obravision_mobile/core/widgets/status_chip.dart';
import 'package:obravision_mobile/features/analytics/models/ppe_kind.dart';
import 'package:obravision_mobile/features/analytics/models/safety_patterns.dart';
import 'package:obravision_mobile/features/analytics/providers/analytics_providers.dart';
import 'package:obravision_mobile/features/analytics/widgets/ppe_heatmap.dart';
import 'package:obravision_mobile/features/analytics/widgets/report_parts.dart';
import 'package:obravision_mobile/features/recommendations/providers/recommendation_providers.dart';

/// Recurring PPE cases by weekday, hour and sector. Describes places and
/// times; there is no ranking of people.
class PatternsScreen extends ConsumerWidget {
  const PatternsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(filteredPatternsProvider);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Volver al historial',
          icon: const Icon(LucideIcons.arrowLeft),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go(AppRoutes.history),
        ),
        title: const Text('Patrones de seguridad'),
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(filteredPatternsProvider.future),
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.pageMargin,
            AppSpacing.md,
            AppSpacing.pageMargin,
            AppSpacing.bottomBarSpace(context),
          ),
          children: [
            const Align(
              alignment: Alignment.centerLeft,
              child: StatusChip(
                label: 'Por sector y horario · sin ranking personal',
                tone: StatusTone.neutral,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            const _Filters(),
            const SizedBox(height: AppSpacing.lg),
            AsyncValueView(
              value: data,
              loading: const Padding(
                padding: EdgeInsets.all(AppSpacing.xl),
                child: Center(child: CircularProgressIndicator()),
              ),
              onRetry: () => ref.invalidate(filteredPatternsProvider),
              data: (patterns) => _Results(patterns: patterns),
            ),
          ],
        ),
      ),
    );
  }
}

class _Filters extends ConsumerWidget {
  const _Filters();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filters = ref.watch(patternFiltersProvider);
    final notifier = ref.read(patternFiltersProvider.notifier);
    final sectors = ref.watch(patternSectorsProvider).asData?.value ?? [];
    final sector = sectors.contains(filters.sector) ? filters.sector : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FilterChipRow<PpeKind?>(
          options: const [null, ...PpeKind.values],
          selected: filters.ppe,
          labelOf: (k) => switch (k) {
            null => 'Todos',
            PpeKind.helmet => 'Cascos',
            PpeKind.vest => 'Chalecos',
          },
          onSelected: notifier.setPpe,
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              flex: 3,
              child: DropdownButtonFormField<String?>(
                isExpanded: true,
                initialValue: sector,
                key: ValueKey('sector-$sector-${sectors.length}'),
                decoration: const InputDecoration(labelText: 'Sector'),
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text('Todos los sectores'),
                  ),
                  for (final s in sectors)
                    DropdownMenuItem(
                      value: s,
                      child: Text(s, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: notifier.setSector,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              flex: 2,
              child: DropdownButtonFormField<PatternRange>(
                isExpanded: true,
                initialValue: filters.range,
                decoration: const InputDecoration(labelText: 'Período'),
                items: [
                  for (final r in PatternRange.values)
                    DropdownMenuItem(value: r, child: Text(r.label)),
                ],
                onChanged: (r) {
                  if (r != null) notifier.setRange(r);
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Results extends ConsumerStatefulWidget {
  const _Results({required this.patterns});

  final SafetyPatterns patterns;

  @override
  ConsumerState<_Results> createState() => _ResultsState();
}

class _ResultsState extends ConsumerState<_Results> {
  ({int weekday, int hour})? _selected;

  HeatSlot _slot(({int weekday, int hour}) key) => HeatSlot(
    weekday: key.weekday,
    hour: key.hour,
    cells: [
      for (final c in widget.patterns.heatmap)
        if (c.weekday == key.weekday && c.hour == key.hour) c,
    ],
  );

  ({int weekday, int hour})? get _busiest {
    final totals = <(int, int), int>{};
    for (final c in widget.patterns.heatmap) {
      totals[(c.weekday, c.hour)] =
          (totals[(c.weekday, c.hour)] ?? 0) + c.count;
    }
    if (totals.isEmpty) return null;
    final best = totals.entries.reduce((a, b) => b.value > a.value ? b : a);
    return (weekday: best.key.$1, hour: best.key.$2);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final patterns = widget.patterns;
    final filters = ref.watch(patternFiltersProvider);
    final simulated = ref.watch(appConfigProvider).isMock;
    final selected = _selected ?? _busiest;
    final ppeLabel = switch (filters.ppe) {
      null => 'Todos',
      PpeKind.helmet => 'Cascos',
      PpeKind.vest => 'Chalecos',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ChartCard(
          title: 'Mapa de calor EPP',
          footer: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                selected == null
                    ? 'Sin casos en este filtro.'
                    : slotReadout(_slot(selected)),
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Un cuadro vacío no significa que no haya riesgo: puede que '
                'ese horario no se haya inspeccionado.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MonoCaption(
                '$ppeLabel · ${filters.sector ?? 'Todos los sectores'} · '
                'últimos ${filters.range.label}',
              ),
              const SizedBox(height: AppSpacing.sm),
              if (patterns.heatmap.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
                  child: Text(
                    'No hay casos en este período.',
                    style: theme.textTheme.bodyMedium,
                  ),
                )
              else
                PpeHeatmap(
                  cells: patterns.heatmap,
                  selected: selected,
                  onSelected: (s) => setState(() => _selected = s),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Row(
          children: [
            const Expanded(child: SectionHeader(title: 'Patrones detectados')),
            if (simulated) const SimulatedBadge(),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        MonoCaption(
          'Mínimo ${patterns.thresholds.minCases} casos en '
          '${patterns.thresholds.minDays} días, en una ventana de '
          '${patterns.thresholds.windowMinutes} min.',
        ),
        const SizedBox(height: AppSpacing.sm),
        if (patterns.patterns.isEmpty)
          ObraCard(
            child: Text(
              'Todavía no hay casos repetidos que formen un patrón.',
              style: theme.textTheme.bodyMedium,
            ),
          )
        else
          for (final p in patterns.patterns) ...[
            PatternTile(pattern: p),
            const SizedBox(height: AppSpacing.sm),
          ],
      ],
    );
  }
}

/// One recurring pattern: kind of PPE, sector, time slot and trend.
class PatternTile extends ConsumerWidget {
  const PatternTile({required this.pattern, super.key});

  final SafetyPattern pattern;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final trend = pattern.trendVsPrevious;
    final rec = ref
        .watch(recommendationForPatternProvider(pattern.id))
        .asData
        ?.value;
    return ObraCard(
      onTap: rec == null
          ? null
          : () => context.push(AppRoutes.recommendationOf(rec.id)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Posible falta de ${pattern.kind.label.toLowerCase()}',
                  style: theme.textTheme.labelLarge,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '${formatHourOfDay(pattern.fromHour)}–'
                  '${formatHourOfDay(pattern.toHour)} · ${pattern.sector}',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: AppSpacing.xs),
                MonoCaption(
                  '${pattern.cases} casos en ${pattern.days} días · '
                  '${(pattern.shareOfType * 100).round()}% del tipo',
                ),
                if (rec != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Ver recomendación ${rec.code}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (trend != null)
                StatusChip(
                  label: percentLabel(trend),
                  tone: changeTone(trend),
                  filled: true,
                )
              else
                const StatusChip(label: 'Nuevo', tone: StatusTone.neutral),
              const SizedBox(height: AppSpacing.xs),
              MonoCaption(trend == null ? 'sin período previo' : 'vs. previo'),
            ],
          ),
        ],
      ),
    );
  }
}
