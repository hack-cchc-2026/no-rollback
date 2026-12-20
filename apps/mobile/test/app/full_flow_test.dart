import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/features/inspection/providers/live_providers.dart';
import 'package:obravision_mobile/features/reports/models/report.dart';

// ignore: always_use_package_imports
import '../helpers/fake_native.dart';
// ignore: always_use_package_imports
import '../helpers/fake_video_source.dart';
// ignore: always_use_package_imports
import '../helpers/load_fonts.dart';
// ignore: always_use_package_imports
import '../helpers/test_app.dart';

Finder _inDialog(String text) =>
    find.descendant(of: find.byType(AlertDialog), matching: find.text(text));

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _bottom(WidgetTester tester) async {
  await tester.drag(find.byType(Scrollable).first, const Offset(0, -2500));
  await tester.pumpAndSettle();
}

/// A supervisor's whole visit, from the home screen to an approved report.
void main() {
  setUpAll(loadAppFonts);

  testWidgets('inspect, capture, dictate, confirm, finish and approve', (
    tester,
  ) async {
    final fakes = NativeFakes();
    final app = await TestApp.pump(
      tester,
      overrides: [
        ...fakes.overrides,
        liveVideoSourceProvider.overrideWith((ref) => FakeVideoSource()),
      ],
    );

    // 1. Home shows today's figures.
    expect(find.text('Inspecciones'), findsOneWidget);
    expect(find.text('Detectadas'), findsOneWidget);

    // 2. Open the inspection tab and 3. start a new inspection.
    await tester.tap(find.text('Inspección').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Iniciar inspección'));
    await tester.pumpAndSettle();

    // 4. The live view opens, backed by the simulated source.
    expect(find.text('Simulado'), findsWidgets);
    final inspection = app.db.data.inspections.last;
    expect(inspection.id, 'INS-0044');

    // 5. Take a photo as evidence.
    await _bottom(tester);
    await _tapVisible(tester, find.text('Capturar'));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    await tester.tap(find.text('Tomar foto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Listo'));
    await tester.pumpAndSettle();
    expect(
      app.db.data.evidence.where((e) => e.inspectionId == 'INS-0044'),
      hasLength(1),
    );

    // 6. Open the assistant, 7. dictate and 8. send the observation.
    await _bottom(tester);
    await _tapVisible(tester, find.text('Agente inteligente'));
    await tester.tap(find.byTooltip('Grabar voz'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byTooltip('Detener grabación'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Enviar al agente'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Simulado'), findsWidgets);
    expect(app.db.data.observations.last.audioPath, isNotNull);

    // 9. A person confirms one suggestion: nothing is created before that.
    expect(
      app.db.data.incidents.where((i) => i.inspectionId == 'INS-0044'),
      isEmpty,
    );
    await tester.tap(find.text('Confirmar').first);
    await tester.pumpAndSettle();
    expect(
      app.db.data.incidents.where((i) => i.inspectionId == 'INS-0044'),
      hasLength(1),
    );

    // 10. Back to the live view and finish, 11. which opens the draft.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _bottom(tester);
    await _tapVisible(tester, find.text('Finalizar'));
    await tester.tap(_inDialog('Finalizar'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Informe de observación preventiva'), findsOneWidget);
    expect(find.text('Borrador'), findsOneWidget);
    expect(find.text('Requiere revisión humana'), findsOneWidget);

    // 12. Review the finding and approve with confirmation.
    await _tapVisible(tester, find.text('Confirmar').first);
    await _tapVisible(tester, find.text('Aprobar informe'));
    await tester.tap(_inDialog('Aprobar'));
    await tester.pumpAndSettle();
    final report = app.db.data.reports.firstWhere(
      (r) => r.inspectionId == 'INS-0044',
    );
    expect(report.status, ReportStatus.approved);
    expect(report.activeFindings, hasLength(1));
    expect(report.actions, hasLength(1));

    // 13. The history lists the session with its approved report.
    app.router.go(AppRoutes.history);
    await tester.pumpAndSettle();
    expect(find.text('Informe aprobado'), findsWidgets);
    expect(app.db.data.inspections.last.status.name, 'finished');
  });
}
