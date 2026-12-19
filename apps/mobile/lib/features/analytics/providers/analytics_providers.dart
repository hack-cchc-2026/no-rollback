import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obravision_mobile/app/repository_providers.dart';
import 'package:obravision_mobile/core/config/app_config.dart';
import 'package:obravision_mobile/core/utils/clock.dart';
import 'package:obravision_mobile/data_mock/mock_analytics_data.dart';
import 'package:obravision_mobile/features/analytics/models/period_summary.dart';
import 'package:obravision_mobile/features/analytics/models/safety_patterns.dart';
import 'package:obravision_mobile/features/settings/providers/settings_providers.dart';

/// Exact name of the project the reports are about.
final analyticsProjectProvider = FutureProvider<String>((ref) async {
  final override = ref.watch(appConfigProvider).analyticsProject;
  if (override != null) return override;
  return (await ref.watch(activeProjectProvider.future)).name;
});

/// Day the reports open on: the last day of the demo data when simulated,
/// today when the data comes from the server.
final reportAnchorProvider = Provider<DateTime>((ref) {
  final now = ref.watch(clockProvider)();
  return ref.watch(appConfigProvider).isMock
      ? MockAnalyticsData.lastFriday(now)
      : DateTime(now.year, now.month, now.day);
});

/// Day chosen in the "Día" or "Semana" tab; null means the anchor day.
class ReportDateNotifier extends Notifier<DateTime?> {
  ReportDateNotifier(this.period);

  final SummaryPeriod period;

  @override
  DateTime? build() => null;

  void select(DateTime value) =>
      state = DateTime(value.year, value.month, value.day);
}

final reportDateProvider =
    NotifierProvider.family<ReportDateNotifier, DateTime?, SummaryPeriod>(
      ReportDateNotifier.new,
    );

/// The date a tab shows: the chosen one or the anchor.
final effectiveReportDateProvider = Provider.family<DateTime, SummaryPeriod>(
  (ref, period) =>
      ref.watch(reportDateProvider(period)) ?? ref.watch(reportAnchorProvider),
);

typedef PeriodKey = ({SummaryPeriod period, DateTime date});

final periodSummaryProvider = FutureProvider.family<PeriodSummary, PeriodKey>((
  ref,
  key,
) async {
  final project = await ref.watch(analyticsProjectProvider.future);
  return ref
      .watch(analyticsRepositoryProvider)
      .summary(project: project, period: key.period, date: key.date);
});

/// Patterns of the 28 days that end on [end] (the server default range).
final recentPatternsProvider = FutureProvider.family<SafetyPatterns, DateTime>((
  ref,
  end,
) async {
  final project = await ref.watch(analyticsProjectProvider.future);
  return ref
      .watch(analyticsRepositoryProvider)
      .patterns(
        project: project,
        from: DateTime(end.year, end.month, end.day - 27),
        to: end,
      );
});
