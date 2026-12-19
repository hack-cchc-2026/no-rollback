import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/theme/app_theme.dart';
import 'package:obravision_mobile/core/widgets/glass_panel.dart';
import 'package:obravision_mobile/core/widgets/obra_bottom_bar.dart';

// ignore: always_use_package_imports
import '../../helpers/load_fonts.dart';

const _items = [
  ObraNavItem(label: 'Inicio', icon: LucideIcons.house),
  ObraNavItem(label: 'Historial', icon: LucideIcons.clipboardList),
  ObraNavItem(label: 'Inspección', icon: LucideIcons.scan),
  ObraNavItem(label: 'Alertas', icon: LucideIcons.triangleAlert),
  ObraNavItem(label: 'Ajustes', icon: LucideIcons.settings),
];

void main() {
  setUpAll(loadAppFonts);

  for (final width in [320.0, 360.0, 412.0]) {
    testWidgets('bottom bar fits at $width px and reports taps', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      var selected = -1;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            bottomNavigationBar: ObraBottomBar(
              items: _items,
              currentIndex: 0,
              prominentIndex: 2,
              onSelected: (i) => selected = i,
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.bySemanticsLabel('Alertas'));
      expect(selected, 3);
      expect(find.byType(BackdropFilter), findsOneWidget);
    });
  }

  testWidgets('GlassPanel blurs what is behind it', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const Scaffold(body: GlassPanel(child: Text('Estado'))),
      ),
    );
    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(find.text('Estado'), findsOneWidget);
  });
}
