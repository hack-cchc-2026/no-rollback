import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/core/native/permission_service.dart';
import 'package:obravision_mobile/features/inspection/models/evidence.dart';
import 'package:obravision_mobile/features/inspection/providers/live_providers.dart';

// ignore: always_use_package_imports
import '../../helpers/fake_native.dart';
// ignore: always_use_package_imports
import '../../helpers/fake_video_source.dart';
// ignore: always_use_package_imports
import '../../helpers/load_fonts.dart';
// ignore: always_use_package_imports
import '../../helpers/test_app.dart';

/// Starts an inspection from the form and opens the capture screen from the
/// live view.
Future<TestApp> _openCapture(WidgetTester tester, NativeFakes fakes) async {
  final app = await TestApp.pump(
    tester,
    initialLocation: AppRoutes.inspection,
    overrides: [
      ...fakes.overrides,
      liveVideoSourceProvider.overrideWith((ref) => FakeVideoSource()),
    ],
  );
  await tester.tap(find.widgetWithText(FilledButton, 'Iniciar inspección'));
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(find.text('Capturar'), 200);
  await tester.tap(find.text('Capturar'));
  // The opening spinner never settles while a permission dialog is open.
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
  return app;
}

Finder _inDialog(String text) =>
    find.descendant(of: find.byType(AlertDialog), matching: find.text(text));

void main() {
  setUpAll(loadAppFonts);

  testWidgets('takes a photo and saves it as evidence of the session', (
    tester,
  ) async {
    final fakes = NativeFakes();
    final app = await _openCapture(tester, fakes);
    await tester.pumpAndSettle();
    expect(find.text('VISTA PREVIA'), findsOneWidget);

    await tester.tap(find.text('Tomar foto'));
    await tester.pumpAndSettle();

    final evidence = app.db.data.evidence.last;
    expect(evidence.kind, EvidenceKind.photo);
    expect(evidence.inspectionId, 'INS-0044');
    expect(evidence.storage, EvidenceStorage.file);
    expect(evidence.unprotectedFaces, isFalse);
    expect(
      fakes.storage.adopted.single,
      startsWith('inspections/INS-0044/media/foto-'),
    );
    expect(find.text('Foto guardada'), findsOneWidget);
    expect(find.text('1 guardada en esta visita.'), findsOneWidget);

    await tester.tap(find.text('Listo'));
    await tester.pumpAndSettle();
    expect(find.text('Inspección en vivo'), findsOneWidget);
    expect(find.bySemanticsLabel('Foto de evidencia'), findsOneWidget);
  });

  Future<void> finishAndOpenReport(WidgetTester tester) async {
    await tester.scrollUntilVisible(
      find.text('Finalizar'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Finalizar'));
    await tester.pumpAndSettle();
    await tester.tap(_inDialog('Finalizar'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  }

  testWidgets('the report lists the photos of the session', (tester) async {
    final fakes = NativeFakes();
    await _openCapture(tester, fakes);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tomar foto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Listo'));
    await tester.pumpAndSettle();

    await finishAndOpenReport(tester);
    expect(find.text('Fotos de la sesión'), findsOneWidget);
    expect(find.bySemanticsLabel('Foto de evidencia'), findsOneWidget);
  });

  testWidgets('a denied camera explains why and can retry', (tester) async {
    final fakes = NativeFakes(
      permissions: FakePermissions(
        camera: PermissionResult.denied,
        cameraAfterRequest: PermissionResult.denied,
      ),
    );
    await _openCapture(tester, fakes);
    expect(find.text('Necesitamos acceso a la cámara'), findsOneWidget);
    await tester.tap(_inDialog('Entendido'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sin permiso de cámara'), findsOneWidget);
    expect(fakes.camera.sessions, isEmpty);

    fakes.permissions.cameraAfterRequest = PermissionResult.granted;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('VISTA PREVIA'), findsOneWidget);
  });

  testWidgets('a permanently denied camera leads to the settings', (
    tester,
  ) async {
    final fakes = NativeFakes(
      permissions: FakePermissions(camera: PermissionResult.permanentlyDenied),
    );
    await _openCapture(tester, fakes);
    expect(find.textContaining('desactivado'), findsOneWidget);
    await tester.tap(_inDialog('Abrir ajustes'));
    await tester.pumpAndSettle();
    expect(fakes.permissions.settingsOpened, 1);
    expect(fakes.permissions.requests, isEmpty);
  });

  testWidgets('no camera on the phone shows a clear error', (tester) async {
    final fakes = NativeFakes();
    fakes.camera.failure = 'Este teléfono no tiene cámara disponible';
    await _openCapture(tester, fakes);
    expect(
      find.text('Este teléfono no tiene cámara disponible'),
      findsOneWidget,
    );
  });

  testWidgets('records video only after consent and flags it', (tester) async {
    final fakes = NativeFakes();
    final app = await _openCapture(tester, fakes);
    await tester.tap(find.text('Video'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sin protección de rostros'), findsOneWidget);
    expect(fakes.camera.current.withAudio, isTrue);

    // Declining the notice does not record.
    await tester.tap(find.text('Grabar'));
    await tester.pumpAndSettle();
    await tester.tap(_inDialog('Cancelar'));
    await tester.pumpAndSettle();
    expect(fakes.camera.current.videosStarted, 0);

    await tester.tap(find.text('Grabar'));
    await tester.pumpAndSettle();
    await tester.tap(_inDialog('Grabar'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(find.textContaining('REC'), findsOneWidget);
    expect(find.text('Listo'), findsOneWidget);

    await tester.tap(find.text('Detener'));
    await tester.pumpAndSettle();
    final evidence = app.db.data.evidence.last;
    expect(evidence.kind, EvidenceKind.video);
    expect(evidence.unprotectedFaces, isTrue);
    expect(find.textContaining('REC'), findsNothing);

    // Videos never reach the report.
    await tester.tap(find.text('Listo'));
    await tester.pumpAndSettle();
    await finishAndOpenReport(tester);
    expect(find.text('Informe de observación preventiva'), findsOneWidget);
    expect(find.text('Fotos de la sesión'), findsNothing);
  });

  testWidgets('video without microphone permission records silently', (
    tester,
  ) async {
    final fakes = NativeFakes(
      permissions: FakePermissions(
        microphone: PermissionResult.denied,
        microphoneAfterRequest: PermissionResult.denied,
      ),
    );
    await _openCapture(tester, fakes);
    await tester.tap(find.text('Video'));
    await tester.pumpAndSettle();
    expect(fakes.camera.current.withAudio, isFalse);
    expect(find.textContaining('sin audio'), findsOneWidget);
  });

  testWidgets('the camera is released in background and reopened', (
    tester,
  ) async {
    final fakes = NativeFakes();
    await _openCapture(tester, fakes);
    final first = fakes.camera.current;

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pumpAndSettle();
    expect(first.disposed, isTrue);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(fakes.camera.sessions, hasLength(2));
    expect(find.text('VISTA PREVIA'), findsOneWidget);
  });

  testWidgets('a recording is saved when the app goes to background', (
    tester,
  ) async {
    final fakes = NativeFakes();
    final app = await _openCapture(tester, fakes);
    await tester.tap(find.text('Video'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Grabar'));
    await tester.pumpAndSettle();
    await tester.tap(_inDialog('Grabar'));
    await tester.pumpAndSettle();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pumpAndSettle();
    expect(app.db.data.evidence.last.kind, EvidenceKind.video);
    expect(fakes.camera.current.disposed, isTrue);
  });

  testWidgets('leaving the screen releases the camera', (tester) async {
    final fakes = NativeFakes();
    await _openCapture(tester, fakes);
    final session = fakes.camera.current;
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(session.disposed, isTrue);
  });
}
