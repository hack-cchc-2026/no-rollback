import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/repository_providers.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/core/utils/clock.dart';
import 'package:obravision_mobile/data_mock/mock_inspection_repository.dart';
import 'package:obravision_mobile/data_mock/mock_simulation.dart';
import 'package:obravision_mobile/core/streaming/live_video_source.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';
import 'package:obravision_mobile/features/inspection/models/camera_source.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';
import 'package:obravision_mobile/features/inspection/providers/live_providers.dart';
import 'package:obravision_mobile/features/reports/models/report.dart';

// ignore: always_use_package_imports
import '../../helpers/fake_video_source.dart';
// ignore: always_use_package_imports
import '../../helpers/load_fonts.dart';
// ignore: always_use_package_imports
import '../../helpers/test_app.dart';

Future<TestApp> _pump(
  WidgetTester tester,
  FakeVideoSource source, {
  String location = AppRoutes.inspection,
  Size size = const Size(412, 900),
}) => TestApp.pump(
  tester,
  initialLocation: location,
  size: size,
  overrides: [
    liveVideoSourceProvider.overrideWith((ref) {
      ref.onDispose(() => source.disposed = true);
      return source;
    }),
  ],
);

Future<void> _startInspection(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(FilledButton, 'Iniciar inspección'));
  await tester.pumpAndSettle();
}

/// The action buttons are at the end of a long list.
Future<void> _scrollToControls(WidgetTester tester) async {
  await tester.drag(find.byType(Scrollable).first, const Offset(0, -1500));
  await tester.pumpAndSettle();
}

Finder _inDialog(String text) =>
    find.descendant(of: find.byType(AlertDialog), matching: find.text(text));

/// Answers like the real server: the active inspection takes a moment.
class _SlowRepository extends MockInspectionRepository {
  _SlowRepository(super.db, super.simulation, super.clock);

  @override
  Future<Inspection?> findActive() async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    return super.findActive();
  }
}

/// Never reports an inspection in progress, so the form is not swapped out.
class _NeverActiveRepository extends MockInspectionRepository {
  _NeverActiveRepository(super.db, super.simulation, super.clock);

  @override
  Future<Inspection?> findActive() async => null;
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('the form starts with the project defaults', (tester) async {
    await _pump(tester, FakeVideoSource());
    expect(find.text('Torre Costanera'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Sector B'), findsOneWidget);
    expect(find.textContaining('Recorrido'), findsOneWidget);
  });

  testWidgets('a blank name is rejected', (tester) async {
    final app = await _pump(tester, FakeVideoSource());
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Recorrido Sector B'),
      '  ',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Iniciar inspección'));
    await tester.pumpAndSettle();
    expect(find.text('Este dato es obligatorio'), findsOneWidget);
    expect(app.db.data.inspections.where((i) => !i.isFinished), isEmpty);
  });

  testWidgets('starting creates an active inspection and opens the live view', (
    tester,
  ) async {
    final source = FakeVideoSource(isSimulated: true);
    final app = await _pump(tester, source);
    await tester.tap(find.text('Cámara del celular'));
    await tester.pumpAndSettle();
    await _startInspection(tester);

    final created = app.db.data.inspections.last;
    expect(created.id, 'INS-0044');
    expect(created.status, InspectionStatus.active);
    expect(created.source, CameraSource.phone);
    expect(find.text('Inspección en vivo'), findsOneWidget);
    expect(find.text('Recorrido Sector B'), findsOneWidget);
    expect(source.starts, 1);
  });

  testWidgets('with an inspection in progress the form is replaced', (
    tester,
  ) async {
    await _pump(tester, FakeVideoSource());
    await _startInspection(tester);
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('Ya hay una inspección en curso'), findsOneWidget);
    expect(find.text('Iniciar inspección'), findsNothing);
    await tester.tap(find.text('Continuar inspección'));
    await tester.pumpAndSettle();
    expect(find.text('Inspección en vivo'), findsOneWidget);
  });

  testWidgets('live view without an inspection explains and links back', (
    tester,
  ) async {
    await _pump(tester, FakeVideoSource(), location: AppRoutes.liveInspection);
    expect(find.text('No hay una inspección en curso'), findsOneWidget);
    await tester.tap(find.text('Nueva inspección').last);
    await tester.pumpAndSettle();
    expect(find.text('Iniciar inspección'), findsWidgets);
  });

  testWidgets('pausing stops the video and resuming restarts it', (
    tester,
  ) async {
    final source = FakeVideoSource();
    final app = await _pump(tester, source);
    await _startInspection(tester);
    expect(source.statusNotifier.value, VideoStatus.connecting);

    await _scrollToControls(tester);
    await tester.tap(find.text('Pausar'));
    await tester.pumpAndSettle();
    expect(app.db.data.inspections.last.status, InspectionStatus.paused);
    expect(source.stops, 1);
    expect(find.text('Reanudar'), findsOneWidget);
    expect(find.text('Inspección en pausa'), findsOneWidget);

    await tester.tap(find.text('Reanudar'));
    await tester.pumpAndSettle();
    expect(app.db.data.inspections.last.status, InspectionStatus.active);
    expect(source.starts, 2);
  });

  testWidgets('the camera is released when the app goes to background', (
    tester,
  ) async {
    final source = FakeVideoSource();
    await _pump(tester, source);
    await _startInspection(tester);
    final stopsBefore = source.stops;

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pumpAndSettle();
    expect(source.stops, stopsBefore + 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(source.starts, 2);
  });

  testWidgets('leaving the live view disposes the source', (tester) async {
    final source = FakeVideoSource();
    await _pump(tester, source);
    await _startInspection(tester);
    expect(source.disposed, isFalse);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(source.disposed, isTrue);
  });

  testWidgets('the simulated source is badged and detections are marked', (
    tester,
  ) async {
    await _pump(tester, FakeVideoSource(isSimulated: true));
    await _startInspection(tester);
    expect(find.text('SIMULADO'), findsOneWidget);
    expect(find.text('Simulado'), findsOneWidget);
    expect(find.textContaining('requiere revisión'), findsOneWidget);
  });

  testWidgets('a manual finding is registered with source manual', (
    tester,
  ) async {
    final app = await _pump(tester, FakeVideoSource());
    await _startInspection(tester);
    await tester.scrollUntilVisible(find.text('Registrar'), 200);
    await tester.tap(find.text('Registrar'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Descripción (opcional)'),
      'Sin barandas en borde norte',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Registrar'));
    await tester.pumpAndSettle();

    final incident = app.db.data.incidents.last;
    expect(incident.inspectionId, 'INS-0044');
    expect(incident.source, IncidentSource.manual);
    expect(incident.type, IncidentType.missingGuardrail);
    expect(find.text('Andamio sin baranda'), findsOneWidget);
    expect(find.text('Hallazgo registrado'), findsOneWidget);
  });

  testWidgets('finishing asks for confirmation and opens the report draft', (
    tester,
  ) async {
    final source = FakeVideoSource();
    final app = await _pump(tester, source);
    await _startInspection(tester);
    await tester.scrollUntilVisible(find.text('Finalizar'), 200);
    await tester.ensureVisible(find.text('Finalizar'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Finalizar'));
    await tester.pumpAndSettle();
    await tester.tap(_inDialog('Cancelar'));
    await tester.pumpAndSettle();
    expect(app.db.data.inspections.last.isFinished, isFalse);

    await tester.tap(find.text('Finalizar'));
    await tester.pumpAndSettle();
    await tester.tap(_inDialog('Finalizar'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    expect(app.db.data.inspections.last.isFinished, isTrue);
    expect(app.db.data.reports.last.inspectionId, 'INS-0044');
    expect(app.db.data.reports.last.status, ReportStatus.draft);
    expect(find.text('Informe de observación preventiva'), findsOneWidget);
    expect(find.text('Borrador'), findsOneWidget);
    expect(source.disposed, isTrue);
  });

  testWidgets('a new inspection can be started after finishing one', (
    tester,
  ) async {
    final app = await _pump(tester, FakeVideoSource());
    await _startInspection(tester);
    await tester.scrollUntilVisible(find.text('Finalizar'), 200);
    await tester.ensureVisible(find.text('Finalizar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Finalizar'));
    await tester.pumpAndSettle();
    await tester.tap(_inDialog('Finalizar'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Informe de observación preventiva'), findsOneWidget);

    app.router.go(AppRoutes.inspection);
    await tester.pumpAndSettle();

    final start = find.widgetWithText(FilledButton, 'Iniciar inspección');
    expect(start, findsOneWidget);
    expect(tester.widget<FilledButton>(start).onPressed, isNotNull);
  });

  testWidgets('starting again works when the server answers slowly', (
    tester,
  ) async {
    final app = await TestApp.pump(
      tester,
      initialLocation: AppRoutes.inspection,
      overrides: [
        liveVideoSourceProvider.overrideWith((ref) => FakeVideoSource()),
        inspectionRepositoryProvider.overrideWith(
          (ref) => _SlowRepository(
            ref.watch(mockDatabaseProvider),
            MockSimulation.instant(),
            ref.watch(clockProvider),
          ),
        ),
      ],
    );
    await _startInspection(tester);
    await tester.scrollUntilVisible(find.text('Finalizar'), 200);
    await tester.ensureVisible(find.text('Finalizar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Finalizar'));
    await tester.pumpAndSettle();
    await tester.tap(_inDialog('Finalizar'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Informe de observación preventiva'), findsOneWidget);

    app.router.go(AppRoutes.inspection);
    await tester.pumpAndSettle();

    final start = find.widgetWithText(FilledButton, 'Iniciar inspección');
    expect(start, findsOneWidget);
    expect(tester.widget<FilledButton>(start).onPressed, isNotNull);
  });

  testWidgets('the start button is free again once the live view is replaced', (
    tester,
  ) async {
    // The form stays on screen, as on the phone, while the live view is
    // opened and later replaced by the report.
    final app = await TestApp.pump(
      tester,
      initialLocation: AppRoutes.inspection,
      overrides: [
        liveVideoSourceProvider.overrideWith((ref) => FakeVideoSource()),
        inspectionRepositoryProvider.overrideWith(
          (ref) => _NeverActiveRepository(
            ref.watch(mockDatabaseProvider),
            MockSimulation.instant(),
            ref.watch(clockProvider),
          ),
        ),
      ],
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Iniciar inspección'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(app.router.state.uri.path, AppRoutes.liveInspection);

    unawaited(app.router.pushReplacement(AppRoutes.reportOf('INS-0044')));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    app.router.go(AppRoutes.inspection);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));

    final start = find.widgetWithText(FilledButton, 'Iniciar inspección');
    expect(start, findsOneWidget);
    expect(tester.widget<FilledButton>(start).onPressed, isNotNull);
  });

  testWidgets('both screens fit 320 px without overflow', (tester) async {
    await _pump(tester, FakeVideoSource(), size: const Size(320, 640));
    expect(tester.takeException(), isNull);
    await _startInspection(tester);
    expect(tester.takeException(), isNull);
  });
}
