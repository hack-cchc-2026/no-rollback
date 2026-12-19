import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obravision_mobile/app/app.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/core/native/permission_service.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';
import 'package:obravision_mobile/features/inspection/providers/live_providers.dart';
import 'package:obravision_mobile/features/inspection/screens/assistant_screen.dart';
import 'package:obravision_mobile/features/settings/models/app_preferences.dart';
import 'package:obravision_mobile/features/settings/providers/settings_providers.dart';

// ignore: always_use_package_imports
import '../../helpers/fake_native.dart';
// ignore: always_use_package_imports
import '../../helpers/fake_video_source.dart';
// ignore: always_use_package_imports
import '../../helpers/load_fonts.dart';
// ignore: always_use_package_imports
import '../../helpers/test_app.dart';

Future<TestApp> _openAssistant(
  WidgetTester tester,
  NativeFakes fakes, {
  AppPreferences? preferences,
}) async {
  final app = await TestApp.pump(
    tester,
    initialLocation: AppRoutes.inspection,
    overrides: [
      ...fakes.overrides,
      liveVideoSourceProvider.overrideWith((ref) => FakeVideoSource()),
    ],
  );
  if (preferences != null) {
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ObraVisionApp)),
    );
    await container.read(settingsActionsProvider).update((_) => preferences);
    await tester.pumpAndSettle();
  }
  await tester.tap(find.widgetWithText(FilledButton, 'Iniciar inspección'));
  await tester.pumpAndSettle();
  await tester.drag(find.byType(Scrollable).first, const Offset(0, -1500));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Agente inteligente').last);
  await tester.pumpAndSettle();
  return app;
}

Finder _inDialog(String text) =>
    find.descendant(of: find.byType(AlertDialog), matching: find.text(text));

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump();
}

Future<void> _send(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Enviar al agente'));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('an example only fills the text box until it is sent', (
    tester,
  ) async {
    final app = await _openAssistant(tester, NativeFakes());
    final before = app.db.data.observations.length;
    expect(find.text('Prueba con un ejemplo'), findsOneWidget);

    await tester.tap(find.text('Falta baranda en el nivel 4'));
    await tester.pump();

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, 'Falta baranda en el nivel 4');
    expect(app.db.data.observations.length, before);
    expect(find.text('ObraVision IA'), findsNothing);

    await _send(tester);
    expect(app.db.data.observations.last.text, 'Falta baranda en el nivel 4');
    expect(find.text('ObraVision IA'), findsOneWidget);
    expect(find.text('Prueba con un ejemplo'), findsNothing);
  });

  testWidgets('a typed observation gets a simulated reply', (tester) async {
    final app = await _openAssistant(tester, NativeFakes());
    expect(find.text('Agente inteligente'), findsWidgets);
    await _type(tester, 'Falta la baranda en el borde norte');
    await _send(tester);

    final saved = app.db.data.observations.last;
    expect(saved.text, 'Falta la baranda en el borde norte');
    expect(saved.audioPath, isNull);
    expect(find.text('ObraVision IA'), findsOneWidget);
    expect(find.text('Simulado'), findsOneWidget);
    expect(find.textContaining('Identifiqué 1 posible riesgo'), findsOneWidget);
    expect(find.textContaining('Instalar baranda'), findsOneWidget);
    // Nothing is created until a person confirms.
    expect(
      app.db.data.incidents.where((i) => i.inspectionId == 'INS-0044'),
      isEmpty,
    );
  });

  testWidgets('confirming creates the finding and a confirmed action', (
    tester,
  ) async {
    final app = await _openAssistant(tester, NativeFakes());
    await _type(tester, 'Hay un tablero abierto y falta una baranda');
    await _send(tester);
    expect(find.text('Confirmar'), findsNWidgets(2));

    await tester.tap(find.text('Confirmar').first);
    await tester.pumpAndSettle();
    expect(find.text('Creada'), findsOneWidget);
    expect(find.text('Confirmar'), findsOneWidget);

    final incident = app.db.data.incidents.last;
    expect(incident.source, IncidentSource.manual);
    expect(incident.inspectionId, 'INS-0044');
    final action = app.db.data.actions.last;
    expect(action.confirmed, isTrue);
    expect(action.incidentId, incident.id);
    expect(action.inspectionId, 'INS-0044');
  });

  testWidgets('an observation with no risks creates nothing to confirm', (
    tester,
  ) async {
    await _openAssistant(tester, NativeFakes());
    await _type(tester, 'Orden y limpieza en buen estado');
    await _send(tester);
    expect(find.textContaining('No identifiqué riesgos'), findsOneWidget);
    expect(find.text('Confirmar'), findsNothing);
  });

  testWidgets('an empty observation is rejected', (tester) async {
    final app = await _openAssistant(tester, NativeFakes());
    await tester.tap(find.byTooltip('Enviar al agente'));
    await tester.pumpAndSettle();
    expect(find.text('Escribe o dicta la observación primero'), findsOneWidget);
    expect(
      app.db.data.observations.where((o) => o.inspectionId == 'INS-0044'),
      isEmpty,
    );
  });

  testWidgets('voice: records, fills a simulated transcript and sends audio', (
    tester,
  ) async {
    final fakes = NativeFakes();
    final app = await _openAssistant(tester, fakes);

    await tester.tap(find.byTooltip('Grabar voz'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(fakes.recorders.single.started, 1);
    expect(fakes.recorders.single.isRecording, isTrue);
    expect(find.text('Escuchando observación en terreno…'), findsOneWidget);
    expect(find.byTooltip('Detener grabación'), findsOneWidget);

    await tester.tap(find.byTooltip('Detener grabación'));
    await tester.pumpAndSettle();
    expect(fakes.recorders.single.isRecording, isFalse);
    expect(find.text('Transcripción simulada'), findsOneWidget);
    expect(find.text(simulatedTranscript), findsOneWidget);

    await _send(tester);
    final saved = app.db.data.observations.last;
    expect(saved.audioPath, startsWith('inspections/INS-0044/media/obs-'));
    expect(saved.audioDuration, const Duration(seconds: 12));
    expect(saved.transcriptSimulated, isTrue);
    expect(
      find.textContaining('Identifiqué 2 posibles riesgos'),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('Reproducir audio'));
    await tester.pumpAndSettle();
    expect(fakes.players.single.currentPath, saved.audioPath);
    expect(find.byTooltip('Pausar audio'), findsOneWidget);
    await tester.tap(find.byTooltip('Pausar audio'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Reproducir audio'), findsOneWidget);
  });

  testWidgets('editing the transcript clears the simulated flag', (
    tester,
  ) async {
    final fakes = NativeFakes();
    final app = await _openAssistant(tester, fakes);
    await tester.tap(find.byTooltip('Grabar voz'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byTooltip('Detener grabación'));
    await tester.pumpAndSettle();

    await _type(tester, 'Falta baranda en nivel 4 (corregido por mí)');
    expect(find.text('Transcripción simulada'), findsNothing);
    await _send(tester);
    expect(app.db.data.observations.last.transcriptSimulated, isFalse);
    expect(app.db.data.observations.last.audioPath, isNotNull);
  });

  testWidgets('without automatic transcription the text stays empty', (
    tester,
  ) async {
    final fakes = NativeFakes();
    await _openAssistant(
      tester,
      fakes,
      preferences: const AppPreferences(autoTranscription: false),
    );
    await tester.tap(find.byTooltip('Grabar voz'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byTooltip('Detener grabación'));
    await tester.pumpAndSettle();
    expect(find.text(simulatedTranscript), findsNothing);
    expect(find.text('Transcripción simulada'), findsNothing);
    expect(find.textContaining('Audio grabado'), findsOneWidget);
  });

  testWidgets('a denied microphone explains and never records', (tester) async {
    final fakes = NativeFakes(
      permissions: FakePermissions(
        microphone: PermissionResult.permanentlyDenied,
      ),
    );
    await _openAssistant(tester, fakes);
    await tester.tap(find.byTooltip('Grabar voz'));
    await tester.pumpAndSettle();
    expect(find.textContaining('micrófono desactivado'), findsOneWidget);
    await tester.tap(_inDialog('Abrir ajustes'));
    await tester.pumpAndSettle();
    expect(fakes.permissions.settingsOpened, 1);
    expect(fakes.recorders, isEmpty);
  });

  testWidgets('discarding a recording keeps no audio', (tester) async {
    final fakes = NativeFakes();
    await _openAssistant(tester, fakes);
    await tester.tap(find.byTooltip('Grabar voz'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byTooltip('Descartar grabación'));
    await tester.pumpAndSettle();
    expect(fakes.recorders.single.isRecording, isFalse);
    expect(find.textContaining('Audio grabado'), findsNothing);
    expect(find.text(simulatedTranscript), findsNothing);
  });

  testWidgets('going to background stops listening but keeps the audio', (
    tester,
  ) async {
    final fakes = NativeFakes();
    await _openAssistant(tester, fakes);
    await tester.tap(find.byTooltip('Grabar voz'));
    await tester.pump(const Duration(milliseconds: 300));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pumpAndSettle();
    expect(fakes.recorders.single.isRecording, isFalse);
    expect(find.textContaining('Audio grabado'), findsOneWidget);
  });

  testWidgets('leaving the screen releases the microphone', (tester) async {
    final fakes = NativeFakes();
    await _openAssistant(tester, fakes);
    await tester.tap(find.byTooltip('Grabar voz'));
    await tester.pump(const Duration(milliseconds: 300));

    // An unsent recording asks before leaving.
    await tester.pageBack();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Nota de voz sin enviar'), findsOneWidget);
    await tester.tap(find.text('Salir sin enviar'));
    await tester.pumpAndSettle();

    expect(fakes.recorders.single.isRecording, isFalse);
    expect(fakes.recorders.single.disposed, isTrue);
  });

  testWidgets('can stay on the screen to send the recorded note', (
    tester,
  ) async {
    final fakes = NativeFakes();
    await _openAssistant(tester, fakes);
    await tester.tap(find.byTooltip('Grabar voz'));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.pageBack();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Cancelar'));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Nota de voz sin enviar'), findsNothing);
    expect(fakes.recorders.single.disposed, isFalse);
  });

  testWidgets('attaches photos taken from the assistant', (tester) async {
    final fakes = NativeFakes();
    await _openAssistant(tester, fakes);
    await tester.tap(find.byTooltip('Adjuntar foto'));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    await tester.tap(find.text('Tomar foto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Listo'));
    await tester.pumpAndSettle();
    expect(find.text('1 foto adjunta'), findsOneWidget);
  });

  testWidgets('confirmed actions reach the report', (tester) async {
    final app = await _openAssistant(tester, NativeFakes());
    await _type(tester, 'Falta la baranda en el borde norte');
    await _send(tester);
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -1500));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Finalizar'));
    await tester.pumpAndSettle();
    await tester.tap(_inDialog('Finalizar'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    expect(app.db.data.reports.last.actions, hasLength(1));
    await tester.scrollUntilVisible(
      find.textContaining('Instalar baranda'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Acciones correctivas'), findsOneWidget);
  });
}
