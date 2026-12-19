import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/core/config/app_config.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/utils/formatters.dart';
import 'package:obravision_mobile/core/widgets/obra_card.dart';
import 'package:obravision_mobile/core/widgets/section_header.dart';
import 'package:obravision_mobile/core/widgets/simulated_badge.dart';
import 'package:obravision_mobile/core/widgets/status_chip.dart';
import 'package:obravision_mobile/features/analytics/models/period_summary.dart';
import 'package:obravision_mobile/features/analytics/models/ppe_kind.dart';
import 'package:obravision_mobile/features/analytics/models/safety_patterns.dart';
import 'package:obravision_mobile/features/analytics/providers/analytics_providers.dart';
import 'package:obravision_mobile/features/analytics/widgets/ppe_bar_chart.dart';
import 'package:obravision_mobile/features/analytics/widgets/report_parts.dart';

/// Content of the weekly report (Monday to Sunday): PPE per day, change
/// against the previous week, compliance, sectors and recurring spots.
class WeeklyReportView extends StatelessWidget {
  const WeeklyReportView({required this.date, super.key});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    return SummaryListView(
      period: SummaryPeriod.week,
      date: date,
      children: (context, summary) => summary.inspections.count == 0
          ? [
              ObraCard(
                child: Text(
                  'No hay inspecciones registradas esta semana.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ]
          : [
              WeekChartCard(summary: summary),
              _PreviousComparison(summary: summary),
              if (summary.ppeTime != null) _ComplianceCard(summary: summary),
              if (summary.bySector.isNotEmpty) _SectorList(summary: summary),
              _RecurringSpots(date: summary.from),
            ],
    );
  }
}

/// Seven bars (Monday to Sunday); tapping one shows its detail.
class WeekChartCard extends StatefulWidget {
  const WeekChartCard({required this.summary, super.key});

  final PeriodSummary summary;

  @override
  State<WeekChartCard> createState() => _WeekChartCardState();
}

class _WeekChartCardState extends State<WeekChartCard> {
  int? _selected;

  List<DayBucket> get _days => widget.summary.byDay ?? const [];

  int get _busiest {
    var best = 0;
    for (var i = 1; i < _days.length; i++) {
      if (_days[i].counts.total > _days[best].counts.total) best = i;
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final days = _days;
    if (days.isEmpty) return const SizedBox.shrink();
    final index = (_selected ?? _busiest).clamp(0, days.length - 1);
    final day = days[index];
    final theme = Theme.of(context);
    return ChartCard(
      title: 'Cascos vs. chalecos',
      footer: Row(
        children: [
          Expanded(
            child: Text(
              '${weekdayShort(day.date.weekday)} ${day.date.day}: '
              '${day.counts.helmet} sin casco · ${day.counts.vest} sin chaleco',
              style: theme.textTheme.bodyMedium,
            ),
          ),
          TextButton(
            onPressed: () => context.push(AppRoutes.dayReportOf(day.date)),
            child: const Text('Abrir día'),
          ),
        ],
      ),
      child: PpeBarChart(
        groups: [
          for (final d in days)
            PpeBarGroup(label: weekdayShort(d.date.weekday), counts: d.counts),
        ],
        selectedIndex: index,
        onSelected: (i) => setState(() => _selected = i),
      ),
    );
  }
}

class _PreviousComparison extends StatelessWidget {
  const _PreviousComparison({required this.summary});

  final PeriodSummary summary;

  @override
  Widget build(BuildContext context) {
    final previous = summary.previous;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Comparativa con la semana anterior'),
        const SizedBox(height: AppSpacing.sm),
        if (previous == null)
          const MonoCaption('La semana anterior no tuvo inspecciones.')
        else
          for (final kind in PpeKind.values.reversed) ...[
            _ComparisonRow(
              title: 'Posible falta de ${kind.label.toLowerCase()}',
              detail:
                  '${summary.incidents.of(kind)} casos · '
                  'sem. ant: ${previous.of(kind)}',
              change: previous.of(kind) == 0
                  ? null
                  : (summary.incidents.of(kind) - previous.of(kind)) /
                        previous.of(kind),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
      ],
    );
  }
}

class _ComparisonRow extends StatelessWidget {
  const _ComparisonRow({
    required this.title,
    required this.detail,
    this.change,
    this.trailing,
  });

  final String title;
  final String detail;
  final double? change;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return ObraCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: AppSpacing.xs),
                MonoCaption(detail),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          if (trailing != null)
            trailing!
          else if (change != null)
            StatusChip(
              label: percentLabel(change!),
              tone: changeTone(change!),
              filled: true,
            ),
        ],
      ),
    );
  }
}

class _ComplianceCard extends ConsumerWidget {
  const _ComplianceCard({required this.summary});

  final PeriodSummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final time = summary.ppeTime!;
    final compliance = time.compliance;
    if (compliance == null) return const SizedBox.shrink();
    final simulated = ref.watch(appConfigProvider).isMock;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ComparisonRow(
          title: 'Cumplimiento EPP global',
          detail:
              '${summary.inspections.count} inspecciones · '
              '${formatDuration(summary.inspections.totalDuration)}',
          trailing: StatusChip(
            label: '${(compliance * 100).round()}%',
            tone: StatusTone.safe,
            filled: true,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            Expanded(
              child: MonoCaption(
                'Sin evidencia: ${formatDuration(time.unknown)} '
                '(no cuenta como cumplimiento)',
              ),
            ),
            if (simulated) const SimulatedBadge(),
          ],
        ),
      ],
    );
  }
}

class _SectorList extends StatelessWidget {
  const _SectorList({required this.summary});

  final PeriodSummary summary;

  @override
  Widget build(BuildContext context) {
    final sectors = [...summary.bySector]
      ..sort((a, b) => b.counts.total.compareTo(a.counts.total));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Casos por sector'),
        const SizedBox(height: AppSpacing.sm),
        for (final s in sectors) ...[
          _ComparisonRow(
            title: s.sector,
            detail:
                '${s.counts.helmet} sin casco · ${s.counts.vest} sin chaleco',
            trailing: Text(
              '${s.counts.total}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ],
    );
  }
}

/// Recurring spots of the last 28 days, by time slot and sector. Never by
/// person.
class _RecurringSpots extends ConsumerWidget {
  const _RecurringSpots({required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final end = DateTime(date.year, date.month, date.day + 6);
    final patterns = ref
        .watch(recentPatternsProvider(end))
        .asData
        ?.value
        .patterns;
    if (patterns == null || patterns.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: 'Focos recurrentes',
          actionLabel: 'Ver patrones',
          onAction: () => context.push(AppRoutes.patterns),
        ),
        const SizedBox(height: AppSpacing.sm),
        for (final p in patterns) ...[
          _PatternTile(pattern: p),
          const SizedBox(height: AppSpacing.sm),
        ],
      ],
    );
  }
}

class _PatternTile extends StatelessWidget {
  const _PatternTile({required this.pattern});

  final SafetyPattern pattern;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = pattern.kind == PpeKind.helmet
        ? StatusTone.info
        : StatusTone.warning;
    return ObraCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MonoCaption(
                  '${pattern.sector} · ${formatHourOfDay(pattern.fromHour)}'
                  '–${formatHourOfDay(pattern.toHour)}',
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Posible falta de ${pattern.kind.label.toLowerCase()}',
                  style: theme.textTheme.labelLarge,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '${(pattern.shareOfType * 100).round()}% de los casos de '
                  '${pattern.kind.label.toLowerCase()} en 28 días.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          StatusChip(
            label: '${pattern.cases} casos',
            tone: tone,
            icon: LucideIcons.repeat,
          ),
        ],
      ),
    );
  }
}
