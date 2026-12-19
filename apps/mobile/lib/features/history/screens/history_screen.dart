import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/utils/clock.dart';
import 'package:obravision_mobile/core/utils/formatters.dart';
import 'package:obravision_mobile/core/widgets/async_value_view.dart';
import 'package:obravision_mobile/core/widgets/obra_button.dart';
import 'package:obravision_mobile/core/widgets/obra_card.dart';
import 'package:obravision_mobile/core/widgets/status_chip.dart';
import 'package:obravision_mobile/features/history/providers/history_providers.dart';
import 'package:obravision_mobile/features/incidents/providers/incident_providers.dart';
import 'package:obravision_mobile/features/inspection/providers/inspection_providers.dart';
import 'package:obravision_mobile/features/reports/providers/report_providers.dart';

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(filteredHistoryProvider);
    final total = ref.watch(historyEntriesProvider).asData?.value.length;
    final filter = ref.watch(historyFilterProvider);
    final now = ref.watch(clockProvider)();

    Future<void> refresh() async {
      await Future.wait([
        ref.refresh(inspectionsProvider.future),
        ref.refresh(incidentsProvider.future),
        ref.refresh(reportsProvider.future),
      ]);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Historial'),
        actions: [
          if (total != null)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.pageMargin),
              child: Center(
                child: Text(
                  '$total ${total == 1 ? 'sesión' : 'sesiones'}',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ),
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
              AppSpacing.md,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  for (final option in HistoryFilter.values)
                    ChoiceChip(
                      label: Text(option.label),
                      selected: option == filter,
                      onSelected: (_) => ref
                          .read(historyFilterProvider.notifier)
                          .select(option),
                    ),
                ],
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
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.pageMargin,
                    0,
                    AppSpacing.pageMargin,
                    AppSpacing.bottomBarClearance,
                  ),
                  children: _groupByDay(context, list, now),
                ),
              ),
            ),
          ),
        ],
      ),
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
