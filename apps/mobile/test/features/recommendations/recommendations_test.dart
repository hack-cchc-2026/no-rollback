import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/data_mock/mock_analytics_data.dart';
import 'package:obravision_mobile/data_mock/mock_recommendation_repository.dart';
import 'package:obravision_mobile/data_mock/mock_simulation.dart';
import 'package:obravision_mobile/features/analytics/models/ppe_kind.dart';
import 'package:obravision_mobile/features/recommendations/models/recommendation.dart';

// ignore: always_use_package_imports
import '../../helpers/load_fonts.dart';
// ignore: always_use_package_imports
import '../../helpers/test_app.dart';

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

  final now = DateTime(2026, 12, 18, 11);

  group('MockRecommendationRepository', () {
    late MockRecommendationRepository repo;
    setUp(
      () => repo = MockRecommendationRepository(MockSimulation.instant(), now),
    );

    test('pattern ids match the ones the analytics data produces', () async {
      final patterns = MockAnalyticsData.build(now).patterns(
        from: DateTime(2026, 11, 14),
        to: MockAnalyticsData.lastFriday(now),
      );
      final ids = patterns.patterns.map((p) => p.id).toSet();
      expect(ids, contains(MockRecommendationRepository.vestPatternId));
      expect(ids, contains(MockRecommendationRepository.helmetPatternId));
    });

    test('lists by scope and period', () async {
      final friday = MockAnalyticsData.lastFriday(now);
      final day = await repo.list(
        scope: RecommendationScope.day,
        periodStart: friday,
      );
      expect(day.map((r) => r.code), ['R-04', 'R-03']);
      final week = await repo.list(
        scope: RecommendationScope.week,
        periodStart: DateTime(friday.year, friday.month, friday.day - 4),
      );
      expect(week.single.code, 'R-10');
      expect(
        await repo.list(
          scope: RecommendationScope.day,
          periodStart: DateTime(2020),
        ),
        isEmpty,
      );
    });

    test('editing marks it as human text and keeps the original', () async {
      final edited = await repo.update('REC-0004', text: '  Nuevo texto  ');
      expect(edited.text, 'Nuevo texto');
      expect(edited.origin, RecommendationOrigin.human);
      expect(edited.originalText, contains('Reforzar verificación'));
      expect(edited.status, RecommendationStatus.pending);
    });

    test('validating keeps the AI origin and the text', () async {
      final before = (await repo.get('REC-0003'))!;
      final after = await repo.update(
        'REC-0003',
        status: RecommendationStatus.validated,
      );
      expect(after.status, RecommendationStatus.validated);
      expect(after.origin, RecommendationOrigin.ai);
      expect(after.text, before.text);
    });

    test('unknown ids fail as not found', () {
      expect(repo.update('nope', text: 'x'), throwsA(anything));
    });

    test('every recommendation is simulated and cites real kinds', () async {
      for (final r in await repo.list()) {
        expect(r.simulated, isTrue);
        expect(r.sources, isNotEmpty);
        expect(r.ppe, anyOf(isNull, PpeKind.vest, PpeKind.helmet));
      }
    });
  });

  testWidgets('daily report lists the recommendations and opens one', (
    tester,
  ) async {
    await TestApp.pump(
      tester,
      initialLocation: AppRoutes.dayReportOf(DateTime(2026, 12, 11)),
    );
    await reveal(tester, find.text('Recomendaciones IA'));
    expect(find.textContaining('Chalecos · Prioritaria'), findsOneWidget);
    await tester.tap(find.textContaining('Reforzar verificación'));
    await tester.pumpAndSettle();
    expect(find.text('Recomendación #R-04'), findsOneWidget);
    expect(find.text('Por validar'), findsWidgets);
    expect(find.text('Simulado'), findsWidgets);
  });

  testWidgets('detail shows its sources and can validate', (tester) async {
    await TestApp.pump(
      tester,
      initialLocation: AppRoutes.recommendationOf('REC-0004'),
    );
    expect(find.text('Origen de hallazgos'), findsOneWidget);
    await reveal(tester, find.text('Inspecciones relacionadas'));
    expect(find.text('Recorrido estructural #42'), findsOneWidget);
    await reveal(tester, find.text('Evidencia fotográfica'));
    await reveal(tester, find.text('Validar'));
    await tester.tap(find.text('Validar'));
    await tester.pumpAndSettle();
    expect(find.text('Validada'), findsWidgets);
    expect(find.text('Volver a Por validar'), findsOneWidget);
  });

  testWidgets('detail edits the text and shows who wrote it', (tester) async {
    await TestApp.pump(
      tester,
      initialLocation: AppRoutes.recommendationOf('REC-0003'),
    );
    expect(find.text('Generada por IA'), findsOneWidget);
    await tester.tap(find.text('Editar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Texto corregido');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Texto corregido'), findsOneWidget);
    expect(find.text('Editada por una persona'), findsOneWidget);
  });

  testWidgets('discarding asks first and can be undone', (tester) async {
    await TestApp.pump(
      tester,
      initialLocation: AppRoutes.recommendationOf('REC-0003'),
    );
    await reveal(tester, find.text('Descartar'));
    await tester.tap(find.text('Descartar'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Descartar'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Descartada'), findsWidgets);
    await tester.tap(find.text('Volver a Por validar'));
    await tester.pumpAndSettle();
    expect(find.text('Por validar'), findsWidgets);
  });

  testWidgets('weekly plan can be approved from the weekly report', (
    tester,
  ) async {
    await TestApp.pump(
      tester,
      initialLocation: AppRoutes.weekReportOf(DateTime(2026, 12, 7)),
    );
    await reveal(tester, find.text('Aprobar plan semanal'));
    await tester.tap(find.text('Aprobar plan semanal'));
    await tester.pumpAndSettle();
    expect(find.text('Plan semanal aprobado'), findsOneWidget);
  });

  testWidgets('a pattern opens the recommendation that cites it', (
    tester,
  ) async {
    await TestApp.pump(tester, initialLocation: AppRoutes.patterns);
    await reveal(tester, find.text('Ver recomendación R-04'));
    await tester.tap(find.text('Ver recomendación R-04'));
    await tester.pumpAndSettle();
    expect(find.text('Recomendación #R-04'), findsOneWidget);
  });

  testWidgets('detail fits 320 px', (tester) async {
    await TestApp.pump(
      tester,
      size: const Size(320, 640),
      initialLocation: AppRoutes.recommendationOf('REC-0004'),
    );
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
