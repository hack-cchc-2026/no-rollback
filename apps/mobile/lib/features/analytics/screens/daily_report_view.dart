import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/utils/formatters.dart';
import 'package:obravision_mobile/core/widgets/obra_card.dart';
import 'package:obravision_mobile/core/widgets/section_header.dart';
import 'package:obravision_mobile/core/widgets/status_chip.dart';
import 'package:obravision_mobile/features/analytics/models/period_summary.dart';
import 'package:obravision_mobile/features/analytics/models/ppe_kind.dart';
import 'package:obravision_mobile/features/analytics/widgets/ppe_bar_chart.dart';
import 'package:obravision_mobile/features/analytics/widgets/report_parts.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';
import 'package:obravision_mobile/features/inspection/providers/inspection_providers.dart';
import 'package:obravision_mobile/features/recommendations/widgets/recommendation_cards.dart';

/// Content of the daily report: totals, PPE by hour and the inspections that
/// had findings. Used by the "Día" tab and by the full screen.
class DailyReportView extends StatelessWidget {
  const DailyReportView({required this.date, super.key});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    return SummaryListView(
      period: SummaryPeriod.day,
      date: date,
      children: (context, summary) => summary.inspections.count == 0
          ? [const _NoInspections()]
          : [
              MetricPair(
                leftLabel: 'Inspecciones',
                leftValue: '${summary.inspections.count}',
                rightLabel: 'Duración total',
                rightValue: _totalDuration(summary.inspections.totalDuration),
              ),
              PpeCountCards(counts: summary.incidents),
              ChartCard(
                title: 'EPP por horario',
                footer: Text(
                  _hourInsight(summary),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                child: PpeBarChart(groups: _hourGroups(summary.byHour)),
              ),
              _InspectionsWithFindings(summary: summary),
              DayRecommendations(date: date),
            ],
    );
  }
}

/// "4 h 12 min" as in the report.
String _totalDuration(Duration value) {
  final minutes = value.inMinutes;
  return minutes < 60 ? '$minutes min' : '${minutes ~/ 60}h ${minutes % 60}m';
}

/// One group per hour between 08 h and 18 h, widened to cover every bucket.
List<PpeBarGroup> _hourGroups(List<HourBucket> buckets) {
  final byHour = {for (final b in buckets) b.hour: b.counts};
  var first = 8;
  var last = 18;
  for (final hour in byHour.keys) {
    if (hour < first) first = hour;
    if (hour > last) last = hour;
  }
  return [
    for (var h = first; h <= last; h++)
      PpeBarGroup(
        label: h.toString().padLeft(2, '0'),
        counts: byHour[h] ?? const PpeCounts(),
      ),
  ];
}

/// Plain description of the busiest hour and sector. Computed from the
/// counts, not written by an AI.
String _hourInsight(PeriodSummary summary) {
  if (summary.total == 0) return 'Sin posibles incumplimientos en el día.';
  final peak = summary.byHour.reduce(
    (a, b) => b.counts.total > a.counts.total ? b : a,
  );
  final kind = peak.counts.vest >= peak.counts.helmet
      ? PpeKind.vest
      : PpeKind.helmet;
  final hour = peak.hour.toString().padLeft(2, '0');
  final text = StringBuffer(
    'Hora con más casos: $hour:00 a $hour:59 '
    '(${peak.counts.total}, sobre todo falta de ${kind.label.toLowerCase()}).',
  );
  if (summary.bySector.isNotEmpty) {
    final sector = summary.bySector.reduce(
      (a, b) => b.counts.total > a.counts.total ? b : a,
    );
    text.write(' Sector con más casos: ${sector.sector}.');
  }
  return text.toString();
}

class _NoInspections extends StatelessWidget {
  const _NoInspections();

  @override
  Widget build(BuildContext context) {
    return ObraCard(
      child: Text(
        'No hay inspecciones registradas este día.',
        style: Theme.of(context).textTheme.bodyMedium,
      ),
    );
  }
}

class _InspectionsWithFindings extends ConsumerWidget {
  const _InspectionsWithFindings({required this.summary});

  final PeriodSummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ids = summary.inspectionsWithFindings;
    final known = {
      for (final i in ref.watch(inspectionsProvider).asData?.value ?? const [])
        (i as Inspection).id: i,
    };
    final found = [
      for (final id in ids)
        if (known[id] != null) known[id]!,
    ];
    final review = summary.review;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Inspecciones con hallazgos'),
        const SizedBox(height: AppSpacing.xs),
        MonoCaption(
          '${ids.length} de ${summary.inspections.count} · '
          '${review.pending} por validar · ${review.confirmed} confirmados · '
          '${review.dismissed} descartados',
        ),
        const SizedBox(height: AppSpacing.md),
        for (final inspection in found) ...[
          _InspectionTile(inspection: inspection),
          const SizedBox(height: AppSpacing.sm),
        ],
      ],
    );
  }
}

class _InspectionTile extends StatelessWidget {
  const _InspectionTile({required this.inspection});

  final Inspection inspection;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ObraCard(
      onTap: () => context.push(AppRoutes.reportOf(inspection.id)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(inspection.name, style: theme.textTheme.labelLarge),
                const SizedBox(height: AppSpacing.xs),
                MonoCaption(
                  '${formatTime(inspection.startedAt)} · '
                  '${inspection.location}',
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          const StatusChip(label: 'Ver informe', tone: StatusTone.neutral),
        ],
      ),
    );
  }
}
