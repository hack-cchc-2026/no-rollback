import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/core/widgets/obra_bottom_bar.dart';

// ignore: always_use_package_imports
import '../helpers/load_fonts.dart';
// ignore: always_use_package_imports
import '../helpers/test_app.dart';

const _minGap = 16.0;

/// Lowest visible bottom edge of any text inside the tab's scroll view.
double _lowestContent(WidgetTester tester) {
  final scroll = find.byType(Scrollable).first;
  final texts = find.descendant(of: scroll, matching: find.byType(Text));
  var lowest = 0.0;
  for (final element in texts.evaluate()) {
    final box = element.renderObject! as RenderBox;
    if (!box.attached || !box.hasSize) continue;
    final bottom = box.localToGlobal(Offset(0, box.size.height)).dy;
    if (bottom > lowest) lowest = bottom;
  }
  return lowest;
}

void main() {
  setUpAll(loadAppFonts);

  const tabs = {
    'home': AppRoutes.home,
    'history': AppRoutes.history,
    'new inspection': AppRoutes.inspection,
    'incidents': AppRoutes.incidents,
    'settings': AppRoutes.settings,
  };

  for (final MapEntry(key: name, value: route) in tabs.entries) {
    for (final scale in [1.0, 1.6]) {
      testWidgets('$name leaves room above the bottom bar at font x$scale', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        // Android three-button navigation bar drawn edge to edge.
        tester.view
          ..padding = const FakeViewPadding(bottom: 48)
          ..viewPadding = const FakeViewPadding(bottom: 48);
        addTearDown(tester.view.resetPadding);
        addTearDown(tester.view.resetViewPadding);
        await TestApp.pump(
          tester,
          initialLocation: route,
          size: const Size(407, 904),
        );

        final scroll = find.byType(Scrollable).first;
        final position = tester.state<ScrollableState>(scroll).position;
        for (var i = 0; i < 3; i++) {
          position.jumpTo(position.maxScrollExtent);
          await tester.pumpAndSettle();
        }

        final barTop = tester.getTopLeft(find.byType(ObraBottomBar)).dy;
        final gap = barTop - _lowestContent(tester);
        expect(
          gap,
          greaterThanOrEqualTo(_minGap),
          reason: 'last content ends $gap px above the bar',
        );
      });
    }
  }
}
