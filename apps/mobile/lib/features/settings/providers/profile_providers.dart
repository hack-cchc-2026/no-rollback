import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obravision_mobile/core/utils/clock.dart';
import 'package:obravision_mobile/features/incidents/providers/incident_providers.dart';
import 'package:obravision_mobile/features/inspection/providers/inspection_providers.dart';

class MonthStats {
  const MonthStats({
    required this.inspections,
    required this.findings,
    required this.resolved,
  });

  final int inspections;
  final int findings;
  final int resolved;
}

bool _sameMonth(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month;

/// Current calendar month, derived from the stored entities.
final monthStatsProvider = Provider<AsyncValue<MonthStats>>((ref) {
  final inspections = ref.watch(inspectionsProvider);
  final incidents = ref.watch(incidentsProvider);
  final now = ref.watch(clockProvider)();
  for (final source in [inspections, incidents]) {
    if (source.hasError) return AsyncError(source.error!, source.stackTrace!);
  }
  if (!inspections.hasValue || !incidents.hasValue) {
    return const AsyncLoading();
  }
  final month = incidents.requireValue
      .where((i) => _sameMonth(i.detectedAt, now))
      .toList();
  return AsyncData(
    MonthStats(
      inspections: inspections.requireValue
          .where((i) => _sameMonth(i.startedAt, now))
          .length,
      findings: month.length,
      resolved: month.where((i) => i.isResolved).length,
    ),
  );
});
