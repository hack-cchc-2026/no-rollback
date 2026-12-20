import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/theme/app_typography.dart';
import 'package:obravision_mobile/core/utils/formatters.dart';
import 'package:obravision_mobile/core/widgets/status_chip.dart';
import 'package:obravision_mobile/features/analytics/models/period_summary.dart';
import 'package:obravision_mobile/features/analytics/providers/analytics_providers.dart';
import 'package:obravision_mobile/features/analytics/screens/daily_report_view.dart';
import 'package:obravision_mobile/features/analytics/screens/weekly_report_view.dart';
import 'package:obravision_mobile/features/analytics/widgets/report_parts.dart';

/// First day of the week (Monday) that contains [date].
DateTime weekStartOf(DateTime date) =>
    DateTime(date.year, date.month, date.day - (date.weekday - 1));

String periodLabel(SummaryPeriod period, DateTime date) =>
    period == SummaryPeriod.day
    ? formatDateUpper(date)
    : formatDateRange(
        weekStartOf(date),
        weekStartOf(date).copyWith(day: weekStartOf(date).day + 6),
      );

/// Full screen of the daily or weekly report, opened from the history.
class PeriodReportScreen extends ConsumerWidget {
  const PeriodReportScreen({
    required this.period,
    required this.date,
    super.key,
  });

  final SummaryPeriod period;
  final DateTime date;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDay = period == SummaryPeriod.day;
    final summary = ref
        .watch(periodSummaryProvider((period: period, date: date)))
        .asData
        ?.value;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Volver al historial',
          icon: const Icon(LucideIcons.arrowLeft),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go(AppRoutes.history),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(isDay ? 'Reporte diario' : 'Reporte semanal'),
            Text(
              periodLabel(period, date),
              style: ObraMono.small.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          if (summary != null)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.pageMargin),
              child: Center(child: _HeaderChip(summary: summary)),
            ),
        ],
      ),
      body: isDay ? DailyReportView(date: date) : WeeklyReportView(date: date),
    );
  }
}

class _HeaderChip extends StatelessWidget {
  const _HeaderChip({required this.summary});

  final PeriodSummary summary;

  @override
  Widget build(BuildContext context) {
    if (summary.period == SummaryPeriod.day) {
      return summary.review.pending > 0
          ? const StatusChip(
              label: 'Por validar',
              tone: StatusTone.warning,
              filled: true,
            )
          : const StatusChip(label: 'Revisado', tone: StatusTone.safe);
    }
    final change = summary.changeVsPrevious;
    if (change == null) return const SizedBox.shrink();
    return StatusChip(
      label: '${percentLabel(change)} vs sem. ant.',
      tone: changeTone(change),
      filled: true,
    );
  }
}
