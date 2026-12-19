import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obravision_mobile/app/repository_providers.dart';
import 'package:obravision_mobile/features/devices/providers/device_providers.dart';
import 'package:obravision_mobile/features/incidents/providers/incident_providers.dart';
import 'package:obravision_mobile/features/inspection/providers/inspection_providers.dart';
import 'package:obravision_mobile/features/reports/providers/report_providers.dart';
import 'package:obravision_mobile/features/settings/models/app_preferences.dart';
import 'package:obravision_mobile/features/settings/models/project.dart';
import 'package:obravision_mobile/features/settings/models/supervisor.dart';

final supervisorProvider = FutureProvider<Supervisor>(
  (ref) => ref.watch(settingsRepositoryProvider).supervisor(),
);

final activeProjectProvider = FutureProvider<Project>(
  (ref) => ref.watch(settingsRepositoryProvider).activeProject(),
);

final preferencesProvider = FutureProvider<AppPreferences>(
  (ref) => ref.watch(settingsRepositoryProvider).preferences(),
);

final projectsProvider = FutureProvider<List<Project>>(
  (ref) => ref.watch(settingsRepositoryProvider).projects(),
);

class SettingsActions {
  SettingsActions(this._ref);

  final Ref _ref;

  Future<void> update(
    AppPreferences Function(AppPreferences current) change,
  ) async {
    final current = await _ref.read(preferencesProvider.future);
    await _ref
        .read(settingsRepositoryProvider)
        .savePreferences(change(current));
    _ref
      ..invalidate(preferencesProvider)
      ..invalidate(activeProjectProvider);
  }

  /// Brings the simulated data back to the seed and refreshes every view.
  Future<void> resetDemoData() async {
    final service = _ref.read(demoDataServiceProvider);
    if (service == null) return;
    await service.reset();
    _ref
      ..invalidate(inspectionsProvider)
      ..invalidate(incidentsProvider)
      ..invalidate(reportsProvider)
      ..invalidate(kitProvider)
      ..invalidate(supervisorProvider)
      ..invalidate(projectsProvider)
      ..invalidate(activeProjectProvider);
  }
}

final settingsActionsProvider = Provider<SettingsActions>(SettingsActions.new);
