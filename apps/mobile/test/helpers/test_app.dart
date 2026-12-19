import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:obravision_mobile/app/app.dart';
import 'package:obravision_mobile/app/repository_providers.dart';
import 'package:obravision_mobile/app/router.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/core/persistence/json_store.dart';
import 'package:obravision_mobile/data_mock/mock_database.dart';
import 'package:obravision_mobile/data_mock/mock_simulation.dart';
import 'package:obravision_mobile/core/utils/clock.dart';

/// The app running on an in-memory seeded database with no latency.
class TestApp {
  TestApp._(this.router, this.db, this.simulation, this.store, this.now);

  final GoRouter router;
  final MockDatabase db;
  final MockSimulation simulation;
  final MemoryJsonStore store;
  final DateTime now;

  static final defaultNow = DateTime(2026, 12, 18, 11);

  static Future<TestApp> pump(
    WidgetTester tester, {
    String initialLocation = AppRoutes.home,
    Size size = const Size(412, 900),
    DateTime? now,
    List<Override> overrides = const [],
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final clockNow = now ?? defaultNow;
    final store = MemoryJsonStore();
    final db = await MockDatabase.open(store, now: () => clockNow);
    final simulation = MockSimulation.instant();
    final router = buildRouter(initialLocation: initialLocation);
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          routerProvider.overrideWithValue(router),
          mockDatabaseProvider.overrideWithValue(db),
          mockSimulationProvider.overrideWithValue(simulation),
          clockProvider.overrideWithValue(() => clockNow),
          ...overrides,
        ],
        child: const ObraVisionApp(),
      ),
    );
    await tester.pumpAndSettle();
    return TestApp._(router, db, simulation, store, clockNow);
  }
}
