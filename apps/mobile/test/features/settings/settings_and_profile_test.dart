import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/features/inspection/models/camera_source.dart';
import 'package:obravision_mobile/features/settings/models/app_preferences.dart';

// ignore: always_use_package_imports
import '../../helpers/load_fonts.dart';
// ignore: always_use_package_imports
import '../../helpers/test_app.dart';

Future<AppPreferences> _saved(TestApp app) async {
  final json = await app.store.read('preferences');
  return json == null ? const AppPreferences() : AppPreferences.fromJson(json);
}

/// Scrolls past the floating bottom bar so the target can be tapped.
Future<void> _reveal(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 200);
  await tester.drag(find.byType(Scrollable).first, const Offset(0, -160));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('shows supervisor, project and default preferences', (
    tester,
  ) async {
    await TestApp.pump(tester, initialLocation: AppRoutes.settings);
    expect(find.text('Carlos Mendoza'), findsOneWidget);
    expect(find.text('Torre Costanera'), findsOneWidget);
    expect(find.text('Tema de interfaz'), findsOneWidget);
    await _reveal(tester, find.text('Sin configurar'));
    expect(find.text('Sin configurar'), findsOneWidget);
  });

  testWidgets('theme change applies immediately and persists', (tester) async {
    final app = await TestApp.pump(tester, initialLocation: AppRoutes.settings);
    expect(
      Theme.of(tester.element(find.byType(Scaffold).first)).brightness,
      Brightness.dark,
    );

    await tester.tap(find.text('Claro'));
    await tester.pumpAndSettle();

    expect(
      Theme.of(tester.element(find.byType(Scaffold).first)).brightness,
      Brightness.light,
    );
    expect((await _saved(app)).theme, ThemePreference.light);
  });

  testWidgets('switches and default source persist', (tester) async {
    final app = await TestApp.pump(tester, initialLocation: AppRoutes.settings);
    await tester.tap(find.text('Cámara del celular'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Transcripción automática'));
    await tester.pumpAndSettle();
    await _reveal(tester, find.text('Alertas críticas inmediatas'));
    await tester.tap(find.text('Alertas críticas inmediatas'));
    await tester.pumpAndSettle();

    final saved = await _saved(app);
    expect(saved.defaultSource, CameraSource.phone);
    expect(saved.autoTranscription, isFalse);
    expect(saved.criticalAlerts, isFalse);
    expect(saved.detectionOverlay, isTrue);
  });

  testWidgets('stream URL is validated and saved', (tester) async {
    final app = await TestApp.pump(tester, initialLocation: AppRoutes.settings);
    await _reveal(tester, find.text('URL del video'));
    await tester.tap(find.text('URL del video'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'no es una url');
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
    await tester.pumpAndSettle();
    expect(
      find.text('Ingresa una dirección http:// o https://'),
      findsOneWidget,
    );

    await tester.enterText(
      find.byType(TextField),
      'http://192.168.4.20:8001/streams/S1/processed',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
    await tester.pumpAndSettle();
    expect(
      (await _saved(app)).streamUrl,
      'http://192.168.4.20:8001/streams/S1/processed',
    );
    expect(find.textContaining('192.168.4.20'), findsOneWidget);
  });

  testWidgets('the project selector lists projects', (tester) async {
    await TestApp.pump(tester, initialLocation: AppRoutes.settings);
    await tester.tap(find.text('Cambiar'));
    await tester.pumpAndSettle();
    expect(find.text('Proyecto activo'), findsNWidgets(2));
    expect(find.byIcon(Icons.check), findsNothing);
  });

  testWidgets('profile shows month figures derived from the data', (
    tester,
  ) async {
    await TestApp.pump(tester, initialLocation: AppRoutes.profile);
    expect(find.text('Estadísticas del mes'), findsOneWidget);
    expect(find.text('c.mendoza@constructora.cl'), findsOneWidget);
    expect(find.text('Activo'), findsOneWidget);
    expect(find.text('Cerrar sesión'), findsNothing);
  });

  testWidgets('resetting demo data asks first and restores the seed', (
    tester,
  ) async {
    final app = await TestApp.pump(tester);
    // Resolve an incident, then reset from the profile.
    app.router.go(AppRoutes.incident('INC-0101'));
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
    expect(find.text('Reabrir incidencia'), findsOneWidget);

    app.router.go(AppRoutes.profile);
    await tester.pumpAndSettle();
    await _reveal(tester, find.text('Restablecer datos simulados'));
    await tester.tap(find.text('Restablecer datos simulados'));
    await tester.pumpAndSettle();

    // Cancelling keeps the data.
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(
      app.db.data.incidents.firstWhere((i) => i.id == 'INC-0101').isResolved,
      isTrue,
    );

    await tester.tap(find.text('Restablecer datos simulados'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restablecer'));
    await tester.pumpAndSettle();

    expect(
      app.db.data.incidents.firstWhere((i) => i.id == 'INC-0101').isOpen,
      isTrue,
    );
    expect(find.text('Datos simulados restablecidos'), findsOneWidget);
  });

  testWidgets('settings and profile fit 320 px without overflow', (
    tester,
  ) async {
    final app = await TestApp.pump(
      tester,
      initialLocation: AppRoutes.settings,
      size: const Size(320, 640),
    );
    expect(tester.takeException(), isNull);
    app.router.go(AppRoutes.profile);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
