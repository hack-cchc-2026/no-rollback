import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obravision_mobile/app/app.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/features/settings/models/app_preferences.dart';
import 'package:obravision_mobile/features/settings/providers/settings_providers.dart';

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
  AppRoutes.incident('INC-0101'),
  AppRoutes.reportOf('INS-0042'),
];

// Text contrast is checked on the palette (palette_contrast_test.dart): the
// screenshot-based guideline misreads the translucent bottom bar.
void main() {
  setUpAll(loadAppFonts);

  for (final theme in ThemePreference.values) {
    for (final route in _routes) {
      testWidgets('tap targets and labels: ${theme.name} $route', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await TestApp.pump(tester, initialLocation: route);
        final container = ProviderScope.containerOf(
          tester.element(find.byType(ObraVisionApp)),
        );
        await container
            .read(settingsActionsProvider)
            .update((p) => p.copyWith(theme: theme));
        await tester.pumpAndSettle();

        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        handle.dispose();
      });
    }
  }
}
