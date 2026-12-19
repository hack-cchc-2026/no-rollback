import 'package:obravision_mobile/features/settings/models/app_preferences.dart';
import 'package:obravision_mobile/features/settings/models/project.dart';
import 'package:obravision_mobile/features/settings/models/supervisor.dart';

abstract interface class SettingsRepository {
  Future<Supervisor> supervisor();
  Future<List<Project>> projects();
  Future<Project> activeProject();
  Future<AppPreferences> preferences();
  Future<AppPreferences> savePreferences(AppPreferences preferences);
}

/// Only exists for simulated data: returns every entity to the seed.
abstract interface class DemoDataService {
  Future<void> reset();
}
