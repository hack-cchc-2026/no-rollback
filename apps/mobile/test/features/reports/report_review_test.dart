import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/core/widgets/metric_card.dart';
import 'package:obravision_mobile/data_mock/mock_simulation.dart';
import 'package:obravision_mobile/features/inspection/models/observation.dart';
import 'package:obravision_mobile/features/inspection/providers/assistant_providers.dart';
import 'package:obravision_mobile/features/reports/models/report.dart';
import 'package:obravision_mobile/features/reports/screens/report_screen.dart';

// ignore: always_use_package_imports
import '../../helpers/load_fonts.dart';
// ignore: always_use_package_imports
import '../../helpers/test_app.dart';

Future<TestApp> _open(WidgetTester tester, String inspectionId) =>
    TestApp.pump(tester, initialLocation: AppRoutes.reportOf(inspectionId));

/// Scrolls the lazy list until [text] is built, then brings it into view.
Future<Finder> _reveal(
  WidgetTester tester,
  String text, {
  bool last = false,
}) async {
  final all = find.text(text);
  for (var i = 0; i < 30 && all.evaluate().isEmpty; i++) {
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -250));
    await tester.pump();
  }
  final target = last ? all.last : all.first;
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  return target;
}

Future<void> _tap(WidgetTester tester, String text, {bool last = false}) async {
  await tester.tap(await _reveal(tester, text, last: last));
  await tester.pumpAndSettle();
}

Report _report(TestApp app) =>
    app.db.data.reports.firstWhere((r) => r.id == 'REP-0042');

void main() {
  setUpAll(loadAppFonts);

  testWidgets('a draft is labeled and cannot be approved with pending items', (
    tester,
  ) async {
    await _open(tester, 'INS-0042');
    expect(find.text('Borrador'), findsOneWidget);
    expect(find.text('Requiere revisión humana'), findsOneWidget);
    expect(find.text('Resumen simulado'), findsOneWidget);

    await _reveal(tester, 'Aprobar informe');
    expect(
      find.text('Faltan revisar 3 hallazgos para poder aprobar.'),
      findsOneWidget,
    );
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Aprobar informe'),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('a finding opens the incident detail without review buttons', (
    tester,
  ) async {
    final app = await _open(tester, 'INS-0042');
    final first = app.db.data.reports
        .firstWhere((r) => r.id == 'REP-0042')
        .findings
        .first;
    final title = app.db.data.incidents
        .firstWhere((i) => i.id == first.incidentId)
        .title;

    await _tap(tester, title);

    expect(find.text('Detalle de incidencia'), findsOneWidget);
    expect(find.text('Confirmar incidencia'), findsNothing);
    expect(find.text('Descartar'), findsNothing);
  });

  testWidgets('the report shows the transcriptions of the walk-through', (
    tester,
  ) async {
    // Same path as a person: Historial, then the report on top of it.
    final app = await TestApp.pump(tester, initialLocation: AppRoutes.history);
    await app.db.mutate((data) {
      data.observations
        ..removeWhere((o) => o.inspectionId == 'INS-0042')
        ..addAll([
          Observation(
            id: 'OBS-9001',
            inspectionId: 'INS-0042',
            text: 'Falta señalética en la escalera norte',
            createdAt: DateTime(2026, 12, 19, 10, 5),
            audioPath: 'audio.m4a',
          ),
          Observation(
            id: 'OBS-9002',
            inspectionId: 'INS-0042',
            text: 'Info extra',
            createdAt: DateTime(2026, 12, 19, 10, 9),
            audioPath: 'audio2.m4a',
            transcription: TranscriptionStatus.running,
          ),
        ]);
    });
    // The history already read the old notes.
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp)))
        .invalidate(observationsProvider('INS-0042'));
    unawaited(app.router.push(AppRoutes.reportOf('INS-0042')));
    await tester.pumpAndSettle();

    final report = find.descendant(
      of: find.byType(ReportScreen),
      matching: find.byType(Scrollable),
    );
    Future<void> seen(String text) async {
      for (var i = 0; i < 30 && find.text(text).evaluate().isEmpty; i++) {
        await tester.drag(report.first, const Offset(0, -250));
        await tester.pump();
      }
      expect(find.text(text), findsOneWidget);
    }

    await seen('Observaciones del recorrido');
    await seen('Falta señalética en la escalera norte');
    // What was typed stays visible while the audio is transcribed.
    await seen('Info extra\n\nTranscribiendo en el servidor…');

    // A note is corrected in a sheet over the report, with no navigation.
    final note = find.text('Falta señalética en la escalera norte');
    await tester.ensureVisible(note);
    await tester.pumpAndSettle();
    await tester.tap(note);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Corregir la nota'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Falta señalética norte');
    await tester.tap(find.text('Guardar texto'));
    await tester.pumpAndSettle();

    expect(find.text('Corregir la nota'), findsNothing);
    expect(
      app.db.data.observations.firstWhere((o) => o.id == 'OBS-9001').text,
      'Falta señalética norte',
    );
    await seen('Falta señalética norte');
  });

  testWidgets('discarded findings stop counting in the figures', (
    tester,
  ) async {
    final app = await _open(tester, 'INS-0042');
    String figure() => tester
        .widget<MetricCard>(find.widgetWithText(MetricCard, 'Hallazgos'))
        .value;
    expect(figure(), '3');

    await _tap(tester, 'Descartar');

    expect(_report(app).activeFindings, hasLength(2));
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
    await tester.pumpAndSettle();
    expect(figure(), '2');
    await _reveal(tester, 'Deshacer');
    expect(find.text('Descartado'), findsOneWidget);
    expect(find.text('Deshacer'), findsOneWidget);

    await tester.tap(find.text('Deshacer'));
    await tester.pumpAndSettle();
    expect(_report(app).activeFindings, hasLength(3));
    expect(find.text('Descartado'), findsNothing);
  });

  testWidgets('editing the summary saves it and drops the simulated label', (
    tester,
  ) async {
    final app = await _open(tester, 'INS-0042');
    await tester.tap(find.text('Editar'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Resumen ejecutivo'),
      'Resumen corregido por el supervisor.',
    );
    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();

    expect(find.text('Resumen corregido por el supervisor.'), findsOneWidget);
    expect(find.text('Resumen simulado'), findsNothing);
    expect(_report(app).summary, 'Resumen corregido por el supervisor.');
    expect(_report(app).simulated, isFalse);
  });

  testWidgets('an empty summary is rejected', (tester) async {
    final app = await _open(tester, 'INS-0042');
    final original = _report(app).summary;
    await tester.tap(find.text('Editar'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Resumen ejecutivo'),
      '  ',
    );
    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();
    expect(find.text('El resumen no puede quedar vacío'), findsOneWidget);
    expect(_report(app).summary, original);
  });

  testWidgets('reviewing everything allows approving, which locks the report', (
    tester,
  ) async {
    final app = await _open(tester, 'INS-0042');
    for (var i = 0; i < 2; i++) {
      await _tap(tester, 'Confirmar');
    }
    await _tap(tester, 'Descartar', last: true);

    await _reveal(tester, 'Aprobar informe');
    await _tap(tester, 'Aprobar informe');
    expect(find.textContaining('no podrás editarlo'), findsOneWidget);

    // Cancelling leaves it as a draft.
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(_report(app).isApproved, isFalse);

    await _tap(tester, 'Aprobar informe');
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Aprobar'),
      ),
    );
    await tester.pumpAndSettle();

    expect(_report(app).isApproved, isTrue);
    expect(_report(app).approvedAt, app.now);
    expect(find.text('Aprobar informe'), findsNothing);
    expect(find.text('Confirmar'), findsNothing);
    expect(find.text('Editar'), findsNothing);
    expect(find.textContaining('Ya no se puede editar'), findsOneWidget);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 5000));
    await tester.pumpAndSettle();
    expect(find.text('Aprobado'), findsOneWidget);
    expect(find.text('Requiere revisión humana'), findsNothing);
  });

  testWidgets('an approved report is read-only from the start', (tester) async {
    await _open(tester, 'INS-0041');
    expect(find.text('Aprobado'), findsWidgets);
    expect(find.text('Editar'), findsNothing);
    expect(find.text('Aprobar informe'), findsNothing);
  });

  testWidgets('an approved report shows as approved in the history', (
    tester,
  ) async {
    final app = await _open(tester, 'INS-0042');
    // Review every finding, then approve through the repository path of the UI.
    for (var i = 0; i < 3; i++) {
      await _tap(tester, 'Confirmar');
    }
    await _tap(tester, 'Aprobar informe');
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Aprobar'),
      ),
    );
    await tester.pumpAndSettle();
    expect(_report(app).isApproved, isTrue);

    app.router.go(AppRoutes.history);
    await tester.pumpAndSettle();
    expect(find.text('Informe en borrador'), findsNothing);
    expect(find.text('Informe aprobado'), findsWidgets);
  });

  testWidgets('a failed save shows the error and keeps the draft', (
    tester,
  ) async {
    final app = await _open(tester, 'INS-0042');
    await _reveal(tester, 'Confirmar');
    app.simulation.failure = MockFailure.error;
    await tester.tap(find.text('Confirmar').first);
    await tester.pumpAndSettle();
    expect(
      _report(app).findings.every((f) => f.decision == FindingDecision.pending),
      isTrue,
    );
    expect(find.byType(AlertDialog), findsNothing);
  });
}
