import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';
import 'package:obravision_mobile/features/incidents/providers/incident_providers.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';
import 'package:obravision_mobile/features/inspection/providers/inspection_providers.dart';
import 'package:obravision_mobile/features/reports/models/report.dart';
import 'package:obravision_mobile/features/reports/providers/report_providers.dart';

enum HistoryFilter {
  all('Todas'),
  withFindings('Con hallazgos'),
  withoutFindings('Sin hallazgos');

  const HistoryFilter(this.label);

  final String label;
}

enum HistoryTab {
  inspections('Inspecciones'),
  day('Día'),
  week('Semana');

  const HistoryTab(this.label);

  final String label;
}

final historyTabProvider = NotifierProvider<HistoryTabNotifier, HistoryTab>(
  HistoryTabNotifier.new,
);

class HistoryTabNotifier extends Notifier<HistoryTab> {
  @override
  HistoryTab build() => HistoryTab.inspections;

  void select(HistoryTab value) => state = value;
}

class HistoryEntry {
  const HistoryEntry({
    required this.inspection,
    required this.incidents,
    required this.report,
  });

  final Inspection inspection;
  final List<Incident> incidents;
  final Report? report;

  int get findings => incidents.length;

  int get criticalFindings =>
      incidents.where((i) => i.severity == IncidentSeverity.critical).length;

  bool get hasFindings => incidents.isNotEmpty;
}

final historyFilterProvider =
    NotifierProvider<HistoryFilterNotifier, HistoryFilter>(
      HistoryFilterNotifier.new,
    );

class HistoryFilterNotifier extends Notifier<HistoryFilter> {
  @override
  HistoryFilter build() => HistoryFilter.all;

  void select(HistoryFilter value) => state = value;
}

/// Finished inspections, newest first, with their findings and report.
final historyEntriesProvider = Provider<AsyncValue<List<HistoryEntry>>>((ref) {
  final inspections = ref.watch(inspectionsProvider);
  final incidents = ref.watch(incidentsProvider);
  final reports = ref.watch(reportsProvider);
  for (final source in [inspections, incidents, reports]) {
    if (source.hasError) return AsyncError(source.error!, source.stackTrace!);
  }
  if (!inspections.hasValue || !incidents.hasValue || !reports.hasValue) {
    return const AsyncLoading();
  }
  return AsyncData(
    [
      for (final inspection in inspections.requireValue)
        if (inspection.isFinished)
          HistoryEntry(
            inspection: inspection,
            incidents: [
              for (final i in incidents.requireValue)
                if (i.inspectionId == inspection.id) i,
            ],
            report: reports.requireValue
                .where((r) => r.inspectionId == inspection.id)
                .cast<Report?>()
                .firstOrNull,
          ),
    ]..sort((a, b) => b.inspection.startedAt.compareTo(a.inspection.startedAt)),
  );
});

final filteredHistoryProvider = Provider<AsyncValue<List<HistoryEntry>>>((ref) {
  final filter = ref.watch(historyFilterProvider);
  return ref
      .watch(historyEntriesProvider)
      .whenData(
        (entries) => [
          for (final e in entries)
            if (switch (filter) {
              HistoryFilter.all => true,
              HistoryFilter.withFindings => e.hasFindings,
              HistoryFilter.withoutFindings => !e.hasFindings,
            })
              e,
        ],
      );
});
