import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obravision_mobile/app/repository_providers.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/core/config/app_config.dart';
import 'package:obravision_mobile/core/utils/clock.dart';
import 'package:obravision_mobile/data_mock/mock_inspection_repository.dart';
import 'package:obravision_mobile/data_mock/mock_simulation.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';
import 'package:obravision_mobile/features/settings/models/app_preferences.dart';

// ignore: always_use_package_imports
import '../../helpers/load_fonts.dart';
// ignore: always_use_package_imports
import '../../helpers/test_app.dart';

const _old = 'http://10.42.0.243:8000';
const _next = 'http://192.168.1.97:8000';

class _BusyRepository extends MockInspectionRepository {
  _BusyRepository(super.db, super.simulation, super.clock);

  @override
  Future<Inspection?> findActive() async => (await list()).first;
}

class _Scenario {
  _Scenario(this.app, this.reachable);

  final TestApp app;
  final Set<String> reachable;
}

Future<_Scenario> _pump(
  WidgetTester tester, {
  Set<String> reachable = const {_old, _next},
  bool busy = false,
  bool mock = false,
}) async {
  final answers = {...reachable};
  final app = await TestApp.pump(
    tester,
    initialLocation: AppRoutes.settings,
    overrides: [
      appConfigProvider.overrideWithValue(
        AppConfig(
          dataSource: mock ? DataSourceMode.mock : DataSourceMode.remote,
          apiBaseUrl: _old,
        ),
      ),
      serverProbeProvider.overrideWithValue(
        (url) async => answers.contains(url),
      ),
      if (busy)
        inspectionRepositoryProvider.overrideWith(
          (ref) => _BusyRepository(
            ref.watch(mockDatabaseProvider),
            MockSimulation.instant(),
            ref.watch(clockProvider),
          ),
        ),
    ],
  );
  return _Scenario(app, answers);
}

Future<void> _openForm(WidgetTester tester) async {
  await tester.scrollUntilVisible(find.text('Dirección del servidor'), 200);
  await tester.drag(find.byType(Scrollable).first, const Offset(0, -160));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Dirección del servidor'));
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester, String url) async {
  await tester.enterText(find.byType(TextField), url);
  await tester.tap(find.text('Guardar'));
  await tester.pumpAndSettle();
}

String _apiBase(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
        .read(apiBaseUrlProvider);

Future<String?> _savedUrl(TestApp app) async {
  final json = await app.store.read('preferences');
  return json == null ? null : AppPreferences.fromJson(json).serverUrl;
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('the demo data has no server to change', (tester) async {
    await _pump(tester, mock: true);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(find.text('Dirección del servidor'), findsNothing);
  });

  testWidgets('a server that answers is saved and used at once', (
    tester,
  ) async {
    final s = await _pump(tester);
    expect(_apiBase(tester), _old);

    await _openForm(tester);
    await _save(tester, '$_next/');

    expect(_apiBase(tester), _next);
    expect(await _savedUrl(s.app), _next);
    expect(find.text('Dirección del servidor actualizada'), findsOneWidget);
  });

  testWidgets('saving rebuilds the client and every repository', (
    tester,
  ) async {
    await _pump(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    final client = container.read(apiClientProvider);
    final inspections = container.read(inspectionRepositoryProvider);
    final incidents = container.read(incidentRepositoryProvider);
    final reports = container.read(reportRepositoryProvider);

    await _openForm(tester);
    await _save(tester, _next);

    // Providers built on these are recomputed, so no screen keeps data from
    // the old server.
    expect(container.read(apiClientProvider), isNot(same(client)));
    expect(
      container.read(inspectionRepositoryProvider),
      isNot(same(inspections)),
    );
    expect(container.read(incidentRepositoryProvider), isNot(same(incidents)));
    expect(container.read(reportRepositoryProvider), isNot(same(reports)));
  });

  testWidgets('a server that does not answer needs a second press', (
    tester,
  ) async {
    final s = await _pump(tester, reachable: {_old});
    await _openForm(tester);

    await _save(tester, _next);
    expect(find.textContaining('no responde'), findsOneWidget);
    expect(_apiBase(tester), _old);
    expect(await _savedUrl(s.app), isNull);

    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(_apiBase(tester), _next);
    expect(await _savedUrl(s.app), _next);
  });

  testWidgets('the old server being gone does not block the change', (
    tester,
  ) async {
    await _pump(tester, reachable: {_next}, busy: true);
    await _openForm(tester);

    await _save(tester, _next);

    expect(_apiBase(tester), _next);
  });

  testWidgets('an inspection in progress blocks the change', (tester) async {
    final s = await _pump(tester, busy: true);
    await _openForm(tester);

    await _save(tester, _next);

    expect(find.textContaining('Finaliza la inspección'), findsOneWidget);
    expect(_apiBase(tester), _old);
    expect(await _savedUrl(s.app), isNull);
  });

  testWidgets('an address that is not http is rejected', (tester) async {
    await _pump(tester);
    await _openForm(tester);

    await _save(tester, 'ftp://servidor');

    expect(find.textContaining('http://'), findsWidgets);
    expect(_apiBase(tester), _old);
  });

  testWidgets('emptying the address goes back to the built-in one', (
    tester,
  ) async {
    final s = await _pump(tester);
    await _openForm(tester);
    await _save(tester, _next);
    await _openForm(tester);

    await _save(tester, '');

    expect(_apiBase(tester), _old);
    expect(await _savedUrl(s.app), isNull);
  });

  testWidgets('the saved address is the one the app starts with', (
    tester,
  ) async {
    await TestApp.pump(
      tester,
      initialLocation: AppRoutes.settings,
      overrides: [
        appConfigProvider.overrideWithValue(
          const AppConfig(dataSource: DataSourceMode.remote, apiBaseUrl: _old),
        ),
        savedServerUrlProvider.overrideWithValue(_next),
      ],
    );

    expect(_apiBase(tester), _next);
  });
}
