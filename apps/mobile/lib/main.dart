import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obravision_mobile/app/app.dart';
import 'package:obravision_mobile/app/repository_providers.dart';
import 'package:obravision_mobile/core/config/app_config.dart';
import 'package:obravision_mobile/core/persistence/json_store.dart';
import 'package:obravision_mobile/data_mock/mock_database.dart';
import 'package:path_provider/path_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = AppConfig.fromEnvironment();

  MockDatabase? database;
  if (config.isMock) {
    final documents = await getApplicationDocumentsDirectory();
    database = await MockDatabase.open(
      FileJsonStore(Directory('${documents.path}/obravision')),
    );
  }

  runApp(
    ProviderScope(
      overrides: [
        appConfigProvider.overrideWithValue(config),
        if (database != null) mockDatabaseProvider.overrideWithValue(database),
      ],
      child: const ObraVisionApp(),
    ),
  );
}
