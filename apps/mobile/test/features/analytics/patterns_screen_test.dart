import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/core/theme/app_theme.dart';
import 'package:obravision_mobile/features/analytics/models/ppe_kind.dart';
import 'package:obravision_mobile/features/analytics/models/safety_patterns.dart';
import 'package:obravision_mobile/features/analytics/widgets/ppe_heatmap.dart';

// ignore: always_use_package_imports
import '../../helpers/load_fonts.dart';
// ignore: always_use_package_imports
import '../../helpers/test_app.dart';

void main() {
  setUpAll(loadAppFonts);

  test('slot readout sums sectors and names the busiest one', () {
    const slot = HeatSlot(
      weekday: 3,
      hour: 14,
      cells: [
        HeatmapCell(
          weekday: 3,
          hour: 14,
          sector: 'Sector B · Acopio',
          kind: PpeKind.vest,
          count: 4,
        ),
        HeatmapCell(
          weekday: 3,
          hour: 14,
          sector: 'Nivel 3 · Losas',
          kind: PpeKind.helmet,
          count: 2,
        ),
      ],
    );
    expect(slot.total, 6);
    expect(slot.dominant, PpeKind.vest);
    expect(
      slotReadout(slot),
      'Miércoles 14:00 · 4 sin chaleco · 2 sin casco · más en Sector B · Acopio',
    );
  });

  testWidgets('empty heatmap square is not read as safe', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: PpeHeatmap(
            cells: const [
              HeatmapCell(
                weekday: 1,
                hour: 9,
                sector: 'A',
                kind: PpeKind.helmet,
                count: 1,
              ),
            ],
            selected: null,
            onSelected: (_) => tapped = true,
          ),
        ),
      ),
    );
    await tester.tap(find.bySemanticsLabel('Martes 09:00: 0 casos'));
    expect(tapped, isTrue);
    expect(
      slotReadout(const HeatSlot(weekday: 2, hour: 9, cells: [])),
      contains('puede que no se haya inspeccionado'),
    );
  });

  testWidgets('shows the two patterns of the demo data', (tester) async {
    await TestApp.pump(tester, initialLocation: AppRoutes.patterns);
    expect(find.text('Patrones de seguridad'), findsOneWidget);
    expect(find.textContaining('sin ranking personal'), findsOneWidget);
    expect(find.text('Mapa de calor EPP'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Patrones detectados'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Posible falta de chaleco'), findsOneWidget);
    expect(find.text('Posible falta de casco'), findsOneWidget);
    expect(find.textContaining('Sector B · Acopio'), findsWidgets);
  });

  testWidgets('PPE filter leaves only helmet patterns', (tester) async {
    await TestApp.pump(tester, initialLocation: AppRoutes.patterns);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Cascos'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Patrones detectados'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Posible falta de casco'), findsOneWidget);
    expect(find.text('Posible falta de chaleco'), findsNothing);
  });

  testWidgets('weekly report links to patterns and back', (tester) async {
    await TestApp.pump(
      tester,
      initialLocation: AppRoutes.weekReportOf(DateTime(2026, 12, 7)),
    );
    await tester.scrollUntilVisible(
      find.text('Ver patrones'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Ver patrones'));
    await tester.pumpAndSettle();
    expect(find.text('Mapa de calor EPP'), findsOneWidget);
    await tester.tap(find.byTooltip('Volver al historial'));
    await tester.pumpAndSettle();
    expect(find.text('Reporte semanal'), findsOneWidget);
  });

  testWidgets('history opens the patterns screen from its toolbar', (
    tester,
  ) async {
    await TestApp.pump(tester, initialLocation: AppRoutes.history);
    await tester.tap(find.byTooltip('Patrones de seguridad'));
    await tester.pumpAndSettle();
    expect(find.text('Mapa de calor EPP'), findsOneWidget);
  });

  testWidgets('patterns screen fits 320 px', (tester) async {
    await TestApp.pump(
      tester,
      size: const Size(320, 640),
      initialLocation: AppRoutes.patterns,
    );
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
