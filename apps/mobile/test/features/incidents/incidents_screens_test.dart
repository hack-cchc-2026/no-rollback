import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/data_mock/mock_simulation.dart';

// ignore: always_use_package_imports
import '../../helpers/load_fonts.dart';
// ignore: always_use_package_imports
import '../../helpers/test_app.dart';

void main() {
  setUpAll(loadAppFonts);

  testWidgets('lists the five seeded incidents with open counters', (
    tester,
  ) async {
    await TestApp.pump(tester, initialLocation: AppRoutes.incidents);
    expect(find.text('Andamio sin baranda'), findsOneWidget);
    expect(find.text('Tablero provisorio abierto'), findsOneWidget);
    expect(find.text('Posible falta de chaleco'), findsWidgets);
    // Open critical 1 (INC-0101), open warnings 2, resolved 2.
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsNWidgets(2));
  });

  testWidgets('filters by severity and by resolved status', (tester) async {
    await TestApp.pump(tester, initialLocation: AppRoutes.incidents);

    final resolved = find.widgetWithText(ChoiceChip, 'Resueltas');
    await tester.ensureVisible(resolved);
    await tester.tap(resolved);
    await tester.pumpAndSettle();
    expect(find.text('Tablero provisorio abierto'), findsOneWidget);
    expect(find.text('Andamio sin baranda'), findsNothing);

    final critical = find.widgetWithText(ChoiceChip, 'Críticas');
    await tester.ensureVisible(critical);
    await tester.tap(critical);
    await tester.pumpAndSettle();
    expect(find.text('Andamio sin baranda'), findsOneWidget);
    expect(find.text('Posible falta de casco'), findsNothing);
  });

  testWidgets('opens a detail and resolves it with confirmation', (
    tester,
  ) async {
    final app = await TestApp.pump(
      tester,
      initialLocation: AppRoutes.incidents,
    );
    await tester.tap(find.text('Andamio sin baranda'));
    await tester.pumpAndSettle();
    expect(find.text('Detalle de incidencia'), findsOneWidget);
    expect(find.text('Registro manual'), findsOneWidget);

    await tester.tap(find.text('Marcar resuelta'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Marcar resuelta'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Reabrir incidencia'), findsOneWidget);
    expect(
      app.db.data.incidents.firstWhere((i) => i.id == 'INC-0101').isResolved,
      isTrue,
    );

    app.router.pop();
    await tester.pumpAndSettle();
    expect(find.text('Sin incidencias'), findsNothing);
  });

  testWidgets('vision detections state they need human review', (tester) async {
    await TestApp.pump(tester, initialLocation: AppRoutes.incident('INC-0103'));
    expect(find.text('Detección por visión'), findsOneWidget);
    expect(find.textContaining('requiere confirmación'), findsOneWidget);
    expect(find.text('91 %'), findsOneWidget);
  });

  testWidgets('a vision incident without photos says so', (tester) async {
    final app = await TestApp.pump(
      tester,
      initialLocation: AppRoutes.incident('INC-0103'),
    );
    final incident = app.db.data.incidents.firstWhere(
      (i) => i.id == 'INC-0103',
    );
    final hasPhoto =
        incident.photoUrls.isNotEmpty ||
        app.db.data.evidence.any(
          (e) =>
              e.incidentId == incident.id ||
              incident.evidenceIds.contains(e.id),
        );
    expect(
      find.textContaining('no tiene fotos'),
      hasPhoto ? findsNothing : findsOneWidget,
    );
  });

  testWidgets('shows a friendly state for an unknown id', (tester) async {
    await TestApp.pump(tester, initialLocation: AppRoutes.incident('INC-9999'));
    expect(find.text('Incidencia no encontrada'), findsOneWidget);
  });

  testWidgets('offline failure offers retry and recovers', (tester) async {
    final app = await TestApp.pump(tester, initialLocation: AppRoutes.settings);
    app.simulation.failure = MockFailure.offline;
    app.router.go(AppRoutes.incidents);
    await tester.pumpAndSettle();
    expect(find.text('Reintentar'), findsOneWidget);

    app.simulation.failure = MockFailure.none;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Andamio sin baranda'), findsOneWidget);
  });

  testWidgets('has no overflow at 320 px wide', (tester) async {
    await TestApp.pump(
      tester,
      initialLocation: AppRoutes.incidents,
      size: const Size(320, 640),
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Andamio sin baranda'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
