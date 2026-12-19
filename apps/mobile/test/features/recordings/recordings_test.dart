import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/core/native/audio_player_service.dart';
import 'package:obravision_mobile/data_mock/mock_observation_insights_service.dart';
import 'package:obravision_mobile/features/recordings/models/observation_insights.dart';
import 'package:obravision_mobile/features/recordings/providers/recording_providers.dart';

// ignore: always_use_package_imports
import '../../helpers/fake_native.dart';
// ignore: always_use_package_imports
import '../../helpers/load_fonts.dart';
// ignore: always_use_package_imports
import '../../helpers/test_app.dart';

const _transcript =
    'En Sector B acopio se observan cuatro operarios sin chaleco '
    'reflectante tras el almuerzo y un ingreso sin casco en Nivel 3. '
    'Como nota adicional, falta despejar el pasillo de acceso.';

Future<void> reveal(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadAppFonts);

  group('RuleBasedInsightsService', () {
    const service = RuleBasedInsightsService();

    test('extracts vest, helmet and a manual note', () async {
      final result = await service.analyze(
        _transcript,
        audioLength: const Duration(seconds: 42),
      );
      expect(result.simulated, isTrue);
      expect(result.observations.map((o) => o.kind), [
        SpokenKind.vest,
        SpokenKind.helmet,
        SpokenKind.other,
      ]);
      final vest = result.observations.first;
      expect(vest.count, 4);
      expect(vest.summary, '4 sin chaleco');
      expect(vest.at, Duration.zero);
      final helmet = result.observations[1];
      expect(helmet.count, 1);
      expect(helmet.location, 'Nivel 3');
      expect(
        result.observations.last.summary,
        'Falta despejar el pasillo de acceso',
      );
    });

    test('fragments move forward through the recording', () async {
      final result = await service.analyze(
        _transcript,
        audioLength: const Duration(seconds: 42),
      );
      final times = result.observations.map((o) => o.at).toList();
      expect(times.first, Duration.zero);
      expect(times, orderedEquals([...times]..sort()));
      expect(times.last, lessThan(const Duration(seconds: 42)));
    });

    test('suggests actions per kind and nothing for empty text', () async {
      final result = await service.analyze(_transcript);
      expect(result.actions.map((a) => a.kind), [
        SpokenKind.vest,
        SpokenKind.helmet,
        SpokenKind.other,
      ]);
      expect((await service.analyze('   ')).isEmpty, isTrue);
    });

    test('reads digits and plural helmets', () async {
      final result = await service.analyze('Hay 3 trabajadores sin casco.');
      expect(result.observations.single.count, 3);
      expect(result.observations.single.kind, SpokenKind.helmet);
    });
  });

  group('recordings screens', () {
    testWidgets('the list shows the voice note and opens its detail', (
      tester,
    ) async {
      await TestApp.pump(tester, initialLocation: AppRoutes.recordings);
      expect(find.text('Grabaciones y audio'), findsOneWidget);
      expect(find.text('Sector B · Nivel 4'), findsOneWidget);
      expect(find.text('Transcripción simulada'), findsOneWidget);
      // Typed notes are not recordings.
      expect(find.textContaining('barandas'), findsNothing);

      await tester.tap(find.text('Sector B · Nivel 4'));
      await tester.pumpAndSettle();
      expect(find.text('Transcripción'), findsOneWidget);
      expect(find.text('Observaciones extraídas'), findsOneWidget);
      expect(find.textContaining('4 sin chaleco'), findsOneWidget);
      expect(find.textContaining('1 sin casco · Nivel 3'), findsOneWidget);
      expect(
        find.text('Nota manual secundaria (sin detección YOLO)'),
        findsOneWidget,
      );
      expect(find.text('Extracción simulada'), findsOneWidget);
    });

    testWidgets('a sample recording cannot be played and says why', (
      tester,
    ) async {
      await TestApp.pump(
        tester,
        initialLocation: AppRoutes.recordingOf('OBS-0002'),
      );
      expect(find.textContaining('grabación de ejemplo'), findsOneWidget);
      final button = tester.widget<IconButton>(
        find.ancestor(
          of: find.byIcon(LucideIcons.play),
          matching: find.byType(IconButton),
        ),
      );
      expect(button.onPressed, isNull);
    });

    testWidgets('plays, seeks and changes the speed of a real file', (
      tester,
    ) async {
      final fakes = NativeFakes();
      await TestApp.pump(
        tester,
        initialLocation: AppRoutes.recordingOf('OBS-0002'),
        overrides: [
          ...fakes.overrides,
          audioFileExistsProvider.overrideWithValue((_) => true),
        ],
      );
      await tester.tap(find.byTooltip('Reproducir audio'));
      await tester.pumpAndSettle();
      final player = fakes.players.single;
      expect(player.status.value, PlaybackStatus.playing);
      expect(player.currentPath, 'seed/obs-0002.m4a');
      expect(find.byTooltip('Pausar audio'), findsOneWidget);

      await tester.tap(find.text('1.0x'));
      await tester.pumpAndSettle();
      expect(player.speed, 1.25);
      expect(find.text('1.25x'), findsOneWidget);

      await tester.tap(find.byTooltip('Pausar audio'));
      await tester.pumpAndSettle();
      expect(player.status.value, PlaybackStatus.paused);
    });

    testWidgets('correcting the transcript re-reads the observations', (
      tester,
    ) async {
      await TestApp.pump(
        tester,
        initialLocation: AppRoutes.recordingOf('OBS-0002'),
      );
      expect(find.text('Transcripción simulada'), findsNothing);
      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField),
        'Dos trabajadores sin casco en Nivel 2.',
      );
      await tester.tap(find.text('Guardar texto'));
      await tester.pumpAndSettle();
      expect(find.textContaining('2 sin casco · Nivel 2'), findsOneWidget);
      expect(find.textContaining('4 sin chaleco'), findsNothing);
    });

    testWidgets('suggested actions can be ticked and link to the AI advice', (
      tester,
    ) async {
      await TestApp.pump(
        tester,
        initialLocation: AppRoutes.recordingOf('OBS-0002'),
      );
      final checkbox = find.byType(CheckboxListTile).first;
      await reveal(tester, checkbox);
      expect(tester.widget<CheckboxListTile>(checkbox).value, isFalse);
      await tester.tap(checkbox);
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(checkbox).value, isTrue);

      final link = find.text('Ver recomendación IA vinculada');
      await reveal(tester, link);
      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(find.textContaining('Recomendación #R-04'), findsOneWidget);
    });

    testWidgets('a transcript fragment in a recommendation opens the audio', (
      tester,
    ) async {
      await TestApp.pump(
        tester,
        initialLocation: AppRoutes.recommendationOf('REC-0004'),
      );
      final link = find.text('Abrir audio y transcripción');
      await reveal(tester, link);
      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(find.text('Observaciones extraídas'), findsOneWidget);
    });

    testWidgets('Historial has an entry to the recordings', (tester) async {
      await TestApp.pump(tester, initialLocation: AppRoutes.history);
      await tester.tap(find.byTooltip('Grabaciones y audio'));
      await tester.pumpAndSettle();
      expect(find.text('Sector B · Nivel 4'), findsOneWidget);
    });

    testWidgets('fits in 320 px', (tester) async {
      await TestApp.pump(
        tester,
        initialLocation: AppRoutes.recordingOf('OBS-0002'),
        size: const Size(320, 640),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Transcripción'), findsOneWidget);
    });
  });
}
