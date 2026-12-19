import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obravision_mobile/core/utils/clock.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';
import 'package:obravision_mobile/features/incidents/providers/incident_providers.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';
import 'package:obravision_mobile/features/inspection/providers/inspection_providers.dart';

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Figures are derived from the stored entities, never stored themselves.
class HomeData {
  const HomeData({
    required this.inspectionsToday,
    required this.detectedToday,
    required this.resolvedToday,
    required this.recentIncidents,
    required this.recentInspections,
    required this.activeInspection,
  });

  factory HomeData.build({
    required List<Inspection> inspections,
    required List<Incident> incidents,
    required DateTime now,
  }) {
    final byRecency = [...inspections]
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    final openFirst = [...incidents.where((i) => i.isOpen)]
      ..sort((a, b) {
        final bySeverity = a.severity.index.compareTo(b.severity.index);
        return bySeverity != 0
            ? bySeverity
            : b.detectedAt.compareTo(a.detectedAt);
      });
    return HomeData(
      inspectionsToday: inspections
          .where((i) => _sameDay(i.startedAt, now))
          .length,
      detectedToday: incidents.where((i) => _sameDay(i.detectedAt, now)).length,
      resolvedToday: incidents
          .where((i) => i.resolvedAt != null && _sameDay(i.resolvedAt!, now))
          .length,
      recentIncidents: openFirst.take(2).toList(),
      recentInspections: byRecency.where((i) => i.isFinished).take(2).toList(),
      activeInspection: byRecency
          .where((i) => !i.isFinished)
          .cast<Inspection?>()
          .firstOrNull,
    );
  }

  final int inspectionsToday;
  final int detectedToday;
  final int resolvedToday;

  /// Open incidents, critical first.
  final List<Incident> recentIncidents;
  final List<Inspection> recentInspections;
  final Inspection? activeInspection;
}

final homeDataProvider = Provider<AsyncValue<HomeData>>((ref) {
  final inspections = ref.watch(inspectionsProvider);
  final incidents = ref.watch(incidentsProvider);
  final now = ref.watch(clockProvider)();
  if (inspections.hasError) {
    return AsyncError(inspections.error!, inspections.stackTrace!);
  }
  if (incidents.hasError) {
    return AsyncError(incidents.error!, incidents.stackTrace!);
  }
  if (!inspections.hasValue || !incidents.hasValue) {
    return const AsyncLoading();
  }
  return AsyncData(
    HomeData.build(
      inspections: inspections.requireValue,
      incidents: incidents.requireValue,
      now: now,
    ),
  );
});
