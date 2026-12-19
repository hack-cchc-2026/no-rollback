import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/app.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/features/inspection/providers/live_providers.dart';
import 'package:obravision_mobile/features/settings/models/app_preferences.dart';
import 'package:obravision_mobile/features/settings/providers/settings_providers.dart';

// ignore: always_use_package_imports
import '../helpers/fake_native.dart';
// ignore: always_use_package_imports
import '../helpers/fake_video_source.dart';
// ignore: always_use_package_imports
import '../helpers/load_fonts.dart';
// ignore: always_use_package_imports
import '../helpers/test_app.dart';

final _routes = <String>[
  AppRoutes.home,
  AppRoutes.history,
  AppRoutes.inspection,
  AppRoutes.incidents,
  AppRoutes.settings,
  AppRoutes.profile,
  AppRoutes.incident('INC-0101'),
  AppRoutes.reportOf('INS-0042'),
  AppRoutes.reportOf('INS-0041'),
];

const _sizes = [Size(320, 640), Size(360, 740), Size(412, 900)];

Future<void> _useTheme(WidgetTester tester, ThemePreference theme) async {
  final container = ProviderScope.containerOf(
    tester.element(find.byType(ObraVisionApp)),
  );
  await container
      .read(settingsActionsProvider)
      .update((p) => p.copyWith(theme: theme));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadAppFonts);

  for (final theme in ThemePreference.values) {
    for (final size in _sizes) {
      for (final scale in [1.0, 1.6]) {
        testWidgets(
          'no layout errors: ${theme.name} ${size.width.toInt()}px x$scale',
          (tester) async {
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(tester.platformDispatcher.clearAllTestValues);
            final failures = <String>[];
            for (final route in _routes) {
              await TestApp.pump(tester, initialLocation: route, size: size);
              await _useTheme(tester, theme);
              // Visit the whole page so lazily built rows are laid out too.
              final scrollable = find.byType(Scrollable);
              if (scrollable.evaluate().isNotEmpty) {
                for (var i = 0; i < 6; i++) {
                  await tester.drag(scrollable.first, const Offset(0, -500));
                  await tester.pump();
                }
              }
              final error = tester.takeException();
              if (error != null) failures.add('$route: $error');
            }
            expect(failures, isEmpty);
          },
        );
      }
    }
  }

  for (final (size, scale) in [
    (const Size(320, 640), 1.6),
    (const Size(360, 740), 1.0),
  ]) {
    testWidgets(
      'no layout errors in the active inspection ${size.width.toInt()}px '
      'x$scale',
      (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        await TestApp.pump(
          tester,
          initialLocation: AppRoutes.inspection,
          size: size,
          overrides: [
            ...NativeFakes().overrides,
            liveVideoSourceProvider.overrideWith((ref) => FakeVideoSource()),
          ],
        );
        await _useTheme(tester, ThemePreference.light);
        await tester.scrollUntilVisible(
          find.text('Iniciar inspección'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Iniciar inspección'));
        await tester.pumpAndSettle();
        for (var i = 0; i < 6; i++) {
          await tester.drag(
            find.byType(Scrollable).first,
            const Offset(0, -400),
          );
          await tester.pump();
        }
        expect(tester.takeException(), isNull, reason: 'live screen');

        await tester.tap(find.text('Agente inteligente').last);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextField),
          'Falta la baranda y hay un tablero abierto sin chaleco',
        );
        await tester.tap(find.byTooltip('Enviar al agente'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'assistant screen');
      },
    );
  }
}
