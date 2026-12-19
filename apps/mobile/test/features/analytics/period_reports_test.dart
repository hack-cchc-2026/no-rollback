import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/core/theme/app_theme.dart';
import 'package:obravision_mobile/core/utils/formatters.dart';
import 'package:obravision_mobile/features/analytics/models/ppe_kind.dart';
import 'package:obravision_mobile/features/analytics/widgets/ppe_bar_chart.dart';

// ignore: always_use_package_imports
import '../../helpers/load_fonts.dart';
// ignore: always_use_package_imports
import '../../helpers/test_app.dart';

void main() {
  setUpAll(loadAppFonts);

  group('formatters', () {
    test('hour of day', () {
      expect(formatHourOfDay(14), '14:00');
      expect(formatHourOfDay(14.5), '14:30');
    });

    test('date range inside and across months', () {
      expect(
        formatDateRange(DateTime(2026, 12, 7), DateTime(2026, 12, 13)),
        '7 – 13 DIC 2026',
      );
      expect(
        formatDateRange(DateTime(2026, 11, 30), DateTime(2026, 12, 6)),
        '30 NOV – 6 DIC 2026',
      );
    });
  });

  testWidgets('bar chart reports the tapped group and keeps stubs', (
    tester,
  ) async {
    int? tapped;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: PpeBarChart(
            groups: const [
              PpeBarGroup(label: '08', counts: PpeCounts()),
              PpeBarGroup(label: '09', counts: PpeCounts(helmet: 2, vest: 4)),
            ],
            onSelected: (i) => tapped = i,
          ),
        ),
      ),
    );
    await tester.tap(find.text('09'));
    expect(tapped, 1);
    expect(find.text('08'), findsOneWidget);
  });

  testWidgets('Día tab shows the daily figures of the mockup', (tester) async {
    await TestApp.pump(tester, initialLocation: AppRoutes.history);
    await tester.tap(find.text('Día'));
    await tester.pumpAndSettle();

    expect(find.text('12'), findsWidgets);
    expect(find.text('4h 12m'), findsOneWidget);
    expect(find.text('Falta de casco'), findsOneWidget);
    expect(find.text('Falta de chaleco'), findsOneWidget);
    expect(find.text('EPP por horario'), findsOneWidget);
    expect(find.text('Historial'), findsWidgets);
  });

  testWidgets('Día tab can step back one day and not past the latest', (
    tester,
  ) async {
    await TestApp.pump(tester, initialLocation: AppRoutes.history);
    await tester.tap(find.text('Día'));
    await tester.pumpAndSettle();
    expect(find.text('11 DIC 2026'), findsOneWidget);

    await tester.tap(find.byTooltip('Período siguiente'));
    await tester.pumpAndSettle();
    expect(find.text('11 DIC 2026'), findsOneWidget);

    await tester.tap(find.byTooltip('Período anterior'));
    await tester.pumpAndSettle();
    expect(find.text('10 DIC 2026'), findsOneWidget);
  });

  testWidgets('Semana tab compares with the previous week', (tester) async {
    await TestApp.pump(tester, initialLocation: AppRoutes.history);
    await tester.tap(find.text('Semana'));
    await tester.pumpAndSettle();

    expect(find.text('7 – 13 DIC 2026'), findsOneWidget);
    expect(find.text('Cascos vs. chalecos'), findsOneWidget);
    expect(find.text('Lun'), findsOneWidget);
    expect(find.text('Dom'), findsOneWidget);
    expect(find.text('17 casos · sem. ant: 15'), findsOneWidget);
    expect(find.text('7 casos · sem. ant: 11'), findsOneWidget);
    expect(find.text('+13%'), findsOneWidget);
    expect(find.text('-36%'), findsOneWidget);
  });

  testWidgets('weekly screen opens a day and keeps the bottom bar', (
    tester,
  ) async {
    await TestApp.pump(
      tester,
      initialLocation: AppRoutes.weekReportOf(DateTime(2026, 12, 7)),
    );
    expect(find.text('Reporte semanal'), findsOneWidget);
    expect(find.text('Inicio'), findsOneWidget);

    await tester.tap(find.text('Abrir día'));
    await tester.pumpAndSettle();
    expect(find.text('Reporte diario'), findsOneWidget);
    expect(find.text('Inicio'), findsOneWidget);
  });

  testWidgets('weekly report fits 320 px wide with large text', (tester) async {
    await TestApp.pump(
      tester,
      size: const Size(320, 640),
      initialLocation: AppRoutes.weekReportOf(DateTime(2026, 12, 7)),
    );
    expect(tester.takeException(), isNull);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
