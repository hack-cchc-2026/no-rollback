import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/data_mock/mock_simulation.dart';

// ignore: always_use_package_imports
import '../../helpers/load_fonts.dart';
// ignore: always_use_package_imports
import '../../helpers/test_app.dart';

void main() {
  setUpAll(loadAppFonts);

  testWidgets('groups finished sessions by day, newest first', (tester) async {
    await TestApp.pump(tester, initialLocation: AppRoutes.history);
    expect(find.text('6 sesiones'), findsOneWidget);
    expect(find.textContaining('HOY'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('AYER'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.textContaining('AYER'), findsOneWidget);
    expect(find.text('Recorrido estructural #42'), findsOneWidget);
  });

  testWidgets('filters sessions with and without findings', (tester) async {
    await TestApp.pump(tester, initialLocation: AppRoutes.history);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Sin hallazgos'));
    await tester.pumpAndSettle();
    expect(find.text('Recorrido estructural #42'), findsNothing);
    expect(find.text('Sin hallazgos'), findsWidgets);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Con hallazgos'));
    await tester.pumpAndSettle();
    expect(find.text('Recorrido estructural #42'), findsOneWidget);
    expect(find.text('1 crítico'), findsWidgets);
  });

  testWidgets('"Ver informe" opens the draft of that session', (tester) async {
    await TestApp.pump(tester, initialLocation: AppRoutes.history);
    await tester.tap(find.text('Ver informe').first);
    await tester.pumpAndSettle();

    expect(find.text('Informe de observación preventiva'), findsOneWidget);
    expect(find.text('Borrador'), findsOneWidget);
    expect(find.text('Resumen simulado'), findsOneWidget);
    expect(find.text('Pendiente de revisión'), findsWidgets);
    expect(find.text('Recorrido estructural #42'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Aprobar informe'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
  });

  testWidgets('a session without report can generate its draft', (
    tester,
  ) async {
    await TestApp.pump(tester, initialLocation: AppRoutes.reportOf('INS-0043'));
    expect(find.text('Aún no hay informe'), findsOneWidget);

    await tester.tap(find.text('Generar borrador'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    expect(find.text('Borrador'), findsOneWidget);
    expect(find.text('Aún no hay informe'), findsNothing);
  });

  testWidgets('an approved report shows its approval', (tester) async {
    await TestApp.pump(tester, initialLocation: AppRoutes.reportOf('INS-0041'));
    expect(find.text('Aprobado'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('Aprobado el'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
  });

  testWidgets('unknown inspection shows a friendly state', (tester) async {
    await TestApp.pump(tester, initialLocation: AppRoutes.reportOf('INS-9999'));
    expect(find.text('Inspección no encontrada'), findsOneWidget);
  });

  testWidgets('history reports a connection failure and recovers', (
    tester,
  ) async {
    final app = await TestApp.pump(tester, initialLocation: AppRoutes.settings);
    app.simulation.failure = MockFailure.error;
    app.router.go(AppRoutes.history);
    await tester.pumpAndSettle();
    expect(find.text('Reintentar'), findsOneWidget);
    app.simulation.failure = MockFailure.none;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('6 sesiones'), findsOneWidget);
  });

  testWidgets('fits 320 px wide without overflow', (tester) async {
    final app = await TestApp.pump(
      tester,
      initialLocation: AppRoutes.history,
      size: const Size(320, 640),
    );
    expect(tester.takeException(), isNull);
    app.router.go(AppRoutes.reportOf('INS-0042'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
