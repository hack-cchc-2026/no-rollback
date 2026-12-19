import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/app.dart';
import 'package:obravision_mobile/app/repository_providers.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/data_mock/mock_simulation.dart';
import 'package:obravision_mobile/features/inspection/data/inspection_repository.dart';
import 'package:obravision_mobile/features/inspection/models/camera_source.dart';
import 'package:obravision_mobile/features/inspection/providers/inspection_providers.dart';

// ignore: always_use_package_imports
import '../../helpers/load_fonts.dart';
// ignore: always_use_package_imports
import '../../helpers/test_app.dart';

void main() {
  setUpAll(loadAppFonts);

  testWidgets('shows greeting, kit, today figures and open incidents', (
    tester,
  ) async {
    await TestApp.pump(tester);
    expect(find.text('Buenos días, Carlos'), findsOneWidget);
    expect(find.textContaining('Torre Costanera'), findsOneWidget);
    expect(find.text('Conectado'), findsOneWidget);
    expect(find.text('Resumen de hoy'), findsOneWidget);
    // 4 inspections today, 4 detected, 1 resolved.
    expect(find.text('4'), findsNWidgets(2));
    expect(find.text('1'), findsOneWidget);
    expect(find.text('Andamio sin baranda'), findsOneWidget);
  });

  testWidgets('the incident card opens its detail', (tester) async {
    await TestApp.pump(tester);
    await tester.tap(find.text('Andamio sin baranda'));
    await tester.pumpAndSettle();
    expect(find.text('Detalle de incidencia'), findsOneWidget);
  });

  testWidgets('resolving an incident updates the home figures', (tester) async {
    final app = await TestApp.pump(tester);
    expect(find.text('1'), findsOneWidget);

    unawaited(app.router.push(AppRoutes.incident('INC-0101')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Marcar resuelta'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Marcar resuelta'),
      ),
    );
    await tester.pumpAndSettle();
    app.router.pop();
    await tester.pumpAndSettle();

    expect(find.text('Andamio sin baranda'), findsNothing);
    expect(find.text('2'), findsOneWidget);
  });

  testWidgets('the start button goes to the inspection tab', (tester) async {
    await TestApp.pump(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Iniciar inspección'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('Nueva inspección'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('an active inspection turns the button into Continuar', (
    tester,
  ) async {
    await TestApp.pump(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ObraVisionApp)),
    );
    await container
        .read(inspectionRepositoryProvider)
        .create(
          const NewInspection(
            name: 'Ronda de prueba',
            projectId: 'PRJ-TORRE-COSTANERA',
            sector: 'Sector B',
            source: CameraSource.helmet,
          ),
        );
    container.invalidate(inspectionsProvider);
    await tester.pumpAndSettle();
    expect(find.text('Inspección en curso'), findsOneWidget);
    expect(find.text('Continuar'), findsOneWidget);
  });

  testWidgets('quick links navigate to history and incidents', (tester) async {
    await TestApp.pump(tester);
    await tester.tap(find.text('Ver todas'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('Incidencias'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('shows the offline state with retry', (tester) async {
    final app = await TestApp.pump(tester, initialLocation: AppRoutes.settings);
    app.simulation.failure = MockFailure.offline;
    app.router.go(AppRoutes.home);
    await tester.pumpAndSettle();
    expect(find.text('Reintentar'), findsOneWidget);
    app.simulation.failure = MockFailure.none;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Resumen de hoy'), findsOneWidget);
  });

  testWidgets('fits 320 px wide without overflow', (tester) async {
    await TestApp.pump(tester, size: const Size(320, 640));
    expect(tester.takeException(), isNull);
  });
}
