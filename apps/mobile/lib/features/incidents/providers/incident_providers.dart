import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obravision_mobile/app/repository_providers.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';
import 'package:obravision_mobile/features/inspection/models/evidence.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';

enum IncidentFilter {
  all('Todas'),
  critical('Críticas'),
  warning('Advertencias'),
  resolved('Resueltas');

  const IncidentFilter(this.label);

  final String label;

  bool matches(Incident incident) => switch (this) {
    all => true,
    critical => incident.severity == IncidentSeverity.critical,
    warning => incident.severity == IncidentSeverity.warning,
    resolved => incident.isResolved,
  };
}

class IncidentSummary {
  const IncidentSummary({
    required this.critical,
    required this.warning,
    required this.resolved,
  });

  factory IncidentSummary.of(List<Incident> incidents) => IncidentSummary(
    critical: incidents
        .where((i) => i.isOpen && i.severity == IncidentSeverity.critical)
        .length,
    warning: incidents
        .where((i) => i.isOpen && i.severity == IncidentSeverity.warning)
        .length,
    resolved: incidents.where((i) => i.isResolved).length,
  );

  /// Open incidents only: resolved ones are counted separately.
  final int critical;
  final int warning;
  final int resolved;
}

final incidentsProvider = FutureProvider<List<Incident>>(
  (ref) => ref.watch(incidentRepositoryProvider).list(),
);

final incidentProvider = FutureProvider.family<Incident?, String>(
  (ref, id) => ref.watch(incidentRepositoryProvider).get(id),
);

final incidentFilterProvider =
    NotifierProvider<IncidentFilterNotifier, IncidentFilter>(
      IncidentFilterNotifier.new,
    );

class IncidentFilterNotifier extends Notifier<IncidentFilter> {
  @override
  IncidentFilter build() => IncidentFilter.all;

  void select(IncidentFilter value) => state = value;
}

final filteredIncidentsProvider = Provider<AsyncValue<List<Incident>>>((ref) {
  final filter = ref.watch(incidentFilterProvider);
  return ref
      .watch(incidentsProvider)
      .whenData((list) => list.where(filter.matches).toList());
});

final incidentInspectionProvider = FutureProvider.family<Inspection?, String>(
  (ref, inspectionId) =>
      ref.watch(inspectionRepositoryProvider).get(inspectionId),
);

final incidentEvidenceProvider = FutureProvider.family<List<Evidence>, String>((
  ref,
  incidentId,
) async {
  final incident = await ref.watch(incidentProvider(incidentId).future);
  if (incident == null) return const [];
  final all = await ref
      .watch(inspectionRepositoryProvider)
      .evidence(incident.inspectionId);
  return [
    for (final e in all)
      if (incident.evidenceIds.contains(e.id) || e.incidentId == incident.id) e,
  ];
});

/// Resolving or reopening must refresh every view that shows incidents.
class IncidentActions {
  IncidentActions(this._ref);

  final Ref _ref;

  Future<void> resolve(String id, {String? note}) async {
    await _ref.read(incidentRepositoryProvider).resolve(id, note: note);
    _refresh(id);
  }

  Future<void> setStatus(String id, IncidentStatus status) async {
    await _ref.read(incidentRepositoryProvider).setStatus(id, status);
    _refresh(id);
  }

  void _refresh(String id) {
    _ref
      ..invalidate(incidentsProvider)
      ..invalidate(incidentProvider(id));
  }
}

final incidentActionsProvider = Provider<IncidentActions>(IncidentActions.new);
