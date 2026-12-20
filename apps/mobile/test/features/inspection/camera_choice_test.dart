import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obravision_mobile/app/repository_providers.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/core/config/app_config.dart';
import 'package:obravision_mobile/core/utils/clock.dart';
import 'package:obravision_mobile/data_mock/mock_inspection_repository.dart';
import 'package:obravision_mobile/data_mock/mock_simulation.dart';
import 'package:obravision_mobile/features/inspection/data/inspection_repository.dart';
import 'package:obravision_mobile/features/inspection/models/camera_source.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';
import 'package:obravision_mobile/features/inspection/providers/live_providers.dart';

// ignore: always_use_package_imports
import '../../helpers/fake_video_source.dart';
// ignore: always_use_package_imports
import '../../helpers/load_fonts.dart';
// ignore: always_use_package_imports
import '../../helpers/test_app.dart';

const _serverId = '22222222-2222-2222-2222-222222222222';

/// Plays the server: the helmet camera never answers, the phone does.
class _HelmetDownRepository extends MockInspectionRepository {
  _HelmetDownRepository(super.db, super.simulation, super.clock);

  final drafts = <NewInspection>[];

  @override
  Future<Inspection> create(NewInspection draft) {
    drafts.add(draft);
    if (draft.source == CameraSource.helmet) {
      throw StartFailure(
        'No se pudo abrir la cámara del casco',
        inspectionId: _serverId,
        source: draft.source,
      );
    }
    return super.create(draft);
  }
}

Future<_HelmetDownRepository> _pump(WidgetTester tester) async {
  late _HelmetDownRepository repo;
  await TestApp.pump(
    tester,
    initialLocation: AppRoutes.inspection,
    overrides: [
      appConfigProvider.overrideWithValue(
        const AppConfig(
          dataSource: DataSourceMode.remote,
          apiBaseUrl: 'http://192.168.1.97:8000',
        ),
      ),
      inspectionRepositoryProvider.overrideWith(
        (ref) => repo = _HelmetDownRepository(
          ref.watch(mockDatabaseProvider),
          MockSimulation.instant(),
          ref.watch(clockProvider),
        ),
      ),
      liveVideoSourceProvider.overrideWith((ref) => FakeVideoSource()),
    ],
  );
  return repo;
}

Future<void> _start(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(FilledButton, 'Iniciar inspección'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('the phone camera says where to open it', (tester) async {
    await _pump(tester);
    expect(find.textContaining(':8001/camera'), findsNothing);

    await tester.tap(find.text('Cámara del celular'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Abre http://192.168.1.97:8001/camera en Chrome del otro teléfono '
        'y toca "Iniciar cámara".',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a helmet that does not answer offers the phone camera', (
    tester,
  ) async {
    final repo = await _pump(tester);
    expect(find.text('Usar cámara del celular'), findsNothing);

    await _start(tester);

    expect(find.text('No se pudo abrir la cámara del casco'), findsOneWidget);
    expect(find.text('Usar cámara del celular'), findsOneWidget);
    expect(repo.drafts.single.retryOf, isNull);

    await tester.tap(find.text('Usar cámara del celular'));
    await tester.pumpAndSettle();

    // Same inspection, other camera, and the form was not filled in again.
    expect(repo.drafts.last.source, CameraSource.phone);
    expect(repo.drafts.last.retryOf, _serverId);
    expect(find.text('Inspección en vivo'), findsOneWidget);
  });

  testWidgets('with the real server the camera is text, not a selector', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(find.text('Cámara del celular'));
    await tester.pumpAndSettle();
    await _start(tester);

    await tester.scrollUntilVisible(find.text('Fuente de cámara'), 200);

    expect(find.byType(SegmentedButton<CameraSource>), findsNothing);
    expect(find.text('Cámara del celular'), findsOneWidget);
    expect(find.textContaining('finaliza esta inspección'), findsOneWidget);
  });

  testWidgets('changing the sector forgets the failed inspection', (
    tester,
  ) async {
    final repo = await _pump(tester);
    await _start(tester);

    await tester.enterText(find.widgetWithText(TextFormField, 'Sector B'), 'C');
    await tester.tap(find.text('Usar cámara del celular'));
    await tester.pumpAndSettle();

    expect(repo.drafts.last.retryOf, isNull);
  });
}
