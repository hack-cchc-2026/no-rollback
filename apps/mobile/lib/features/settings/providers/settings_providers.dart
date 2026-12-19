import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obravision_mobile/app/repository_providers.dart';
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
