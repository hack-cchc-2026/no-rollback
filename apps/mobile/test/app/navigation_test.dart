import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/routes.dart';

// ignore: always_use_package_imports
import '../helpers/load_fonts.dart';
// ignore: always_use_package_imports
import '../helpers/test_app.dart';

Future<GoRouter> _pump(WidgetTester tester) async =>
    (await TestApp.pump(tester)).router;

void main() {
  setUpAll(loadAppFonts);

  testWidgets('bottom bar reaches the five tabs', (tester) async {
    await _pump(tester);
    expect(find.text('Inicio'), findsWidgets);

    final tabs = {
      'Historial': 'Historial',
      'Inspección': 'Nueva inspección',
      'Alertas': 'Incidencias',
      'Ajustes': 'Configuración',
    };
    for (final entry in tabs.entries) {
      await tester.tap(find.bySemanticsLabel(entry.key));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text(entry.value),
        ),
        findsOneWidget,
        reason: 'tab ${entry.key}',
      );
    }
  });

  testWidgets('routes outside the bar open without it', (tester) async {
    final router = await _pump(tester);
    final routes = {
      AppRoutes.liveInspection: 'Inspección en vivo',
      AppRoutes.assistant: 'Agente inteligente',
      AppRoutes.incident('INC-0101'): 'Detalle de incidencia',
      AppRoutes.reportOf('INS-0042'): 'Informe de observación preventiva',
      AppRoutes.devices: 'Dispositivos',
      AppRoutes.qrScan: 'Vincular kit',
      AppRoutes.profile: 'Perfil del supervisor',
    };
    for (final entry in routes.entries) {
      router.go(entry.key);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text(entry.value),
        ),
        findsOneWidget,
        reason: entry.key,
      );
      expect(find.bySemanticsLabel('Historial'), findsNothing);
    }
  });
}
