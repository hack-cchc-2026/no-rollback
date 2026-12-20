import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/data_mock/mock_database.dart';
import 'package:obravision_mobile/data_mock/mock_simulation.dart';
import 'package:obravision_mobile/features/settings/data/settings_repository.dart';
import 'package:obravision_mobile/features/settings/models/app_preferences.dart';
import 'package:obravision_mobile/features/settings/models/project.dart';
import 'package:obravision_mobile/features/settings/models/supervisor.dart';

class MockSettingsRepository implements SettingsRepository {
  MockSettingsRepository(this._db, this._simulation);

  /// Name of the stored document, also read in `main()` before the app runs.
  static const preferencesName = 'preferences';

  final MockDatabase _db;
  final MockSimulation _simulation;

  @override
  Future<Supervisor> supervisor() async {
    await _simulation.gate();
    return _db.data.supervisor;
  }

  @override
  Future<List<Project>> projects() async {
    await _simulation.gate();
    return List.unmodifiable(_db.data.projects);
  }

  @override
  Future<Project> activeProject() async {
    final preferences = await this.preferences();
    final projects = _db.data.projects;
    return projects.firstWhere(
      (p) => p.id == preferences.activeProjectId,
      orElse: () => projects.isNotEmpty
          ? projects.first
          : throw const AppFailure('No hay proyectos'),
    );
  }

  @override
  Future<AppPreferences> preferences() async {
    await _simulation.gate();
    final saved = await _db.store.read(preferencesName);
    return saved == null
        ? const AppPreferences()
        : AppPreferences.fromJson(saved);
  }

  @override
  Future<AppPreferences> savePreferences(AppPreferences preferences) async {
    await _simulation.gate();
    await _db.store.write(preferencesName, preferences.toJson());
    return preferences;
  }
}

class MockDemoDataService implements DemoDataService {
  MockDemoDataService(this._db);

  final MockDatabase _db;

  @override
  Future<void> reset() => _db.reset();
}
