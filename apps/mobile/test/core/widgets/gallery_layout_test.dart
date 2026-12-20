import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/theme/app_theme.dart';
import 'package:obravision_mobile/core/widgets/component_gallery.dart';

// ignore: always_use_package_imports
import '../../helpers/load_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  for (final theme in {
    'dark': AppTheme.dark,
    'light': AppTheme.light,
  }.entries) {
    for (final width in [320.0, 360.0, 412.0]) {
      for (final scale in [1.0, 1.5]) {
        testWidgets(
          'gallery has no overflow: ${theme.key}, $width px, x$scale text',
          (tester) async {
            tester.view.physicalSize = Size(width, 900);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);

            await tester.pumpWidget(
              MediaQuery(
                data: MediaQueryData(
                  size: Size(width, 900),
                  textScaler: TextScaler.linear(scale),
                ),
                child: MaterialApp(
                  theme: theme.value,
                  home: const ComponentGallery(),
                ),
              ),
            );
            final controller = tester.state<ScrollableState>(
              find.byType(Scrollable).first,
            );
            expect(tester.takeException(), isNull);
            for (var i = 0; i < 12; i++) {
              controller.position.jumpTo(controller.position.pixels + 700);
              await tester.pump();
              expect(tester.takeException(), isNull);
            }
          },
        );
      }
    }
  }

  test('debug flag is available for the gallery route', () {
    expect(kDebugMode, isTrue);
  });
}
