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

  final documents = await getApplicationDocumentsDirectory();
  final database = await MockDatabase.open(
    FileJsonStore(Directory('${documents.path}/obravision')),
    withActivity: config.isMock,
  );

  runApp(
    ProviderScope(
      overrides: [
        appConfigProvider.overrideWithValue(config),
        mockDatabaseProvider.overrideWithValue(database),
      ],
      child: const ObraVisionApp(),
    ),
  );
}
