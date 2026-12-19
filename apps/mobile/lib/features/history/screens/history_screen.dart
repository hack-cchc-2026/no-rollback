import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/utils/clock.dart';
import 'package:obravision_mobile/core/utils/formatters.dart';
import 'package:obravision_mobile/core/widgets/filter_chip_row.dart';
import 'package:obravision_mobile/core/widgets/async_value_view.dart';
import 'package:obravision_mobile/core/widgets/obra_button.dart';
import 'package:obravision_mobile/core/widgets/obra_card.dart';
import 'package:obravision_mobile/core/widgets/status_chip.dart';
import 'package:obravision_mobile/features/analytics/models/period_summary.dart';
import 'package:obravision_mobile/features/analytics/providers/analytics_providers.dart';
import 'package:obravision_mobile/features/analytics/screens/daily_report_view.dart';
import 'package:obravision_mobile/features/analytics/screens/period_report_screen.dart';
import 'package:obravision_mobile/features/analytics/screens/weekly_report_view.dart';
import 'package:obravision_mobile/features/analytics/widgets/period_stepper.dart';
import 'package:obravision_mobile/features/history/providers/history_providers.dart';
import 'package:obravision_mobile/features/incidents/providers/incident_providers.dart';
import 'package:obravision_mobile/features/inspection/providers/inspection_providers.dart';
import 'package:obravision_mobile/features/reports/providers/report_providers.dart';

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tab = ref.watch(historyTabProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Historial'),
        actions: [
          if (tab == HistoryTab.inspections) const _SessionCount(),
          IconButton(
            tooltip: 'Grabaciones y audio',
            icon: const Icon(LucideIcons.mic),
            onPressed: () => context.push(AppRoutes.recordings),
          ),
          IconButton(
            tooltip: 'Patrones de seguridad',
            icon: const Icon(LucideIcons.chartNoAxesColumn),
            onPressed: () => context.push(AppRoutes.patterns),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageMargin,
              AppSpacing.sm,
              AppSpacing.pageMargin,
              AppSpacing.sm,
            ),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<HistoryTab>(
                showSelectedIcon: false,
                segments: [
                  for (final t in HistoryTab.values)
                    ButtonSegment(value: t, label: Text(t.label)),
                ],
                selected: {tab},
                onSelectionChanged: (s) =>
                    ref.read(historyTabProvider.notifier).select(s.first),
              ),
            ),
          ),
          Expanded(
            child: switch (tab) {
              HistoryTab.inspections => const _InspectionsTab(),
              HistoryTab.day => const _PeriodTab(period: SummaryPeriod.day),
              HistoryTab.week => const _PeriodTab(period: SummaryPeriod.week),
            },
          ),
        ],
      ),
    );
  }
}

class _SessionCount extends ConsumerWidget {
  const _SessionCount();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final total = ref.watch(historyEntriesProvider).asData?.value.length;
    if (total == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.pageMargin),
      child: Center(
        child: Text(
          '$total ${total == 1 ? 'sesión' : 'sesiones'}',
          style: Theme.of(context).textTheme.labelMedium,
        ),
      ),
    );
  }
}

/// Daily or weekly report with arrows to move between periods.
class _PeriodTab extends ConsumerWidget {
  const _PeriodTab({required this.period});

  final SummaryPeriod period;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final anchor = ref.watch(reportAnchorProvider);
    final date = ref.watch(effectiveReportDateProvider(period));
    final step = period == SummaryPeriod.day ? 1 : 7;
    DateTime shifted(int days) =>
        DateTime(date.year, date.month, date.day + days);
    void move(int days) =>
        ref.read(reportDateProvider(period).notifier).select(shifted(days));
    final isDay = period == SummaryPeriod.day;
    final next = shifted(step);
    final nextAllowed = !(isDay ? next : weekStartOf(next)).isAfter(anchor);
    return Column(
      children: [
        PeriodStepper(
          label: periodLabel(period, date),
          onPrevious: () => move(-step),
          onNext: nextAllowed ? () => move(step) : null,
        ),
        Expanded(
          child: isDay
              ? DailyReportView(date: date)
              : WeeklyReportView(date: date),
        ),
      ],
    );
  }
}

class _InspectionsTab extends ConsumerWidget {
  const _InspectionsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(filteredHistoryProvider);
    final filter = ref.watch(historyFilterProvider);
    final now = ref.watch(clockProvider)();

    Future<void> refresh() async {
      await Future.wait([
        ref.refresh(inspectionsProvider.future),
        ref.refresh(incidentsProvider.future),
        ref.refresh(reportsProvider.future),
      ]);
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageMargin,
            AppSpacing.sm,
            AppSpacing.pageMargin,
            AppSpacing.md,
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            child: FilterChipRow<HistoryFilter>(
              options: HistoryFilter.values,
              selected: filter,
              labelOf: (option) => option.label,
              onSelected: ref.read(historyFilterProvider.notifier).select,
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: refresh,
            child: AsyncValueView(
              value: entries,
              onRetry: () {
                ref
                  ..invalidate(inspectionsProvider)
                  ..invalidate(incidentsProvider)
                  ..invalidate(reportsProvider);
              },
              isEmpty: (list) => list.isEmpty,
              emptyTitle: 'Sin sesiones',
              emptyMessage: filter == HistoryFilter.all
                  ? 'Las inspecciones finalizadas aparecerán aquí.'
                  : 'No hay sesiones con este filtro.',
              data: (list) => ListView(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.pageMargin,
                  0,
                  AppSpacing.pageMargin,
                  AppSpacing.bottomBarSpace(context),
                ),
                children: _groupByDay(context, list, now),
              ),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _groupByDay(
    BuildContext context,
    List<HistoryEntry> entries,
    DateTime now,
  ) {
    final theme = Theme.of(context);
    final widgets = <Widget>[];
    String? currentDay;
    for (final entry in entries) {
      final started = entry.inspection.startedAt;
      final label = dayLabel(started, now);
      final heading = label == 'Hoy' || label == 'Ayer'
          ? '$label · ${formatDate(started)}'
          : label;
      if (heading != currentDay) {
        currentDay = heading;
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(
              top: AppSpacing.sm,
              bottom: AppSpacing.sm,
            ),
            child: Text(
              heading.toUpperCase(),
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        );
      }
      widgets
        ..add(_HistoryCard(entry: entry, now: now))
        ..add(const SizedBox(height: AppSpacing.md));
    }
    return widgets;
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.entry, required this.now});

  final HistoryEntry entry;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final inspection = entry.inspection;
    final (String label, StatusTone tone) = switch (entry) {
      HistoryEntry(hasFindings: false) => ('Sin hallazgos', StatusTone.safe),
      HistoryEntry(criticalFindings: > 0) => (
        '${entry.criticalFindings} '
            '${entry.criticalFindings == 1 ? 'crítico' : 'críticos'}',
        StatusTone.danger,
      ),
      _ => (
        '${entry.findings} ${entry.findings == 1 ? 'hallazgo' : 'hallazgos'}',
        StatusTone.warning,
      ),
    };

    return ObraCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  inspection.name,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              StatusChip(label: label, tone: tone),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '${inspection.projectName} — ${inspection.location}',
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '${formatTime(inspection.startedAt)} · '
            '${formatDuration(inspection.elapsed(now))}',
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          ),
          if (entry.report != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              entry.report!.isApproved
                  ? 'Informe aprobado'
                  : 'Informe en borrador',
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          ObraButton.secondary(
            label: entry.report == null ? 'Generar informe' : 'Ver informe',
            icon: LucideIcons.fileText,
            onPressed: () => context.push(AppRoutes.reportOf(inspection.id)),
          ),
        ],
      ),
    );
  }
}
