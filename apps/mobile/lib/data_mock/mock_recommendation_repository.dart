import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/data_mock/mock_analytics_data.dart';
import 'package:obravision_mobile/data_mock/mock_simulation.dart';
import 'package:obravision_mobile/features/analytics/models/ppe_kind.dart';
import 'package:obravision_mobile/features/recommendations/data/recommendation_repository.dart';
import 'package:obravision_mobile/features/recommendations/models/recommendation.dart';

/// Simulated recommendations: the backend has no endpoint for them yet
/// (see D-037). They point at the demo inspections and incidents of the seed
/// so every link in the detail screen opens something. Kept in memory.
class MockRecommendationRepository implements RecommendationRepository {
  MockRecommendationRepository(this._simulation, DateTime now)
    : _items = _seed(now);

  /// Pattern ids as the analytics calculator builds them for the demo data.
  static const vestPatternId = 'Sector B · Acopio:POSSIBLE_MISSING_VEST:14.0';
  static const helmetPatternId = 'Nivel 3 · Losas:POSSIBLE_MISSING_HELMET:9.5';

  final MockSimulation _simulation;
  final List<Recommendation> _items;

  static List<Recommendation> _seed(DateTime now) {
    final friday = MockAnalyticsData.lastFriday(now);
    final monday = DateTime(friday.year, friday.month, friday.day - 4);
    final created = DateTime(friday.year, friday.month, friday.day, 18);
    return [
      Recommendation(
        id: 'REC-0004',
        code: 'R-04',
        scope: RecommendationScope.day,
        priority: RecommendationPriority.high,
        ppe: PpeKind.vest,
        text:
            'Reforzar verificación de chaleco reflectante y casco de '
            'seguridad en el reingreso de las 14:00 en Sector B Acopio, '
            'disponiendo chalecos de reposición en portería.',
        originalText:
            'Reforzar verificación de chaleco reflectante y casco de '
            'seguridad en el reingreso de las 14:00 en Sector B Acopio, '
            'disponiendo chalecos de reposición en portería.',
        status: RecommendationStatus.pending,
        origin: RecommendationOrigin.ai,
        periodStart: friday,
        stats: const RecommendationStats(
          counts: PpeCounts(helmet: 2, vest: 9),
          inspections: 4,
        ),
        createdAt: created,
        simulated: true,
        sources: const [
          SourceRef(kind: SourceKind.pattern, id: vestPatternId),
          SourceRef(
            kind: SourceKind.incident,
            id: 'INC-0104',
            inspectionId: 'INS-0043',
          ),
          SourceRef(
            kind: SourceKind.incident,
            id: 'INC-0103',
            inspectionId: 'INS-0042',
          ),
          SourceRef(
            kind: SourceKind.photo,
            id: 'EVD-0004',
            inspectionId: 'INS-0043',
          ),
          SourceRef(
            kind: SourceKind.photo,
            id: 'EVD-0003',
            inspectionId: 'INS-0042',
          ),
          SourceRef(
            kind: SourceKind.videoMoment,
            id: 'INS-0043',
            inspectionId: 'INS-0043',
            at: Duration(minutes: 8, seconds: 54),
          ),
          SourceRef(
            kind: SourceKind.transcriptFragment,
            id: 'OBS-0001',
            inspectionId: 'INS-0042',
            at: Duration(minutes: 20, seconds: 30),
            excerpt:
                'Cuadrilla de descarga en acopio sin chaleco visible al '
                'volver de almuerzo; se solicitó reposición inmediata.',
          ),
          SourceRef(kind: SourceKind.inspection, id: 'INS-0043'),
          SourceRef(kind: SourceKind.inspection, id: 'INS-0042'),
        ],
      ),
      Recommendation(
        id: 'REC-0003',
        code: 'R-03',
        scope: RecommendationScope.day,
        priority: RecommendationPriority.preventive,
        ppe: PpeKind.helmet,
        text:
            'Recordar uso permanente de casco con barbiquejo en ingresos al '
            'Nivel 3 durante maniobras de izaje.',
        originalText:
            'Recordar uso permanente de casco con barbiquejo en ingresos al '
            'Nivel 3 durante maniobras de izaje.',
        status: RecommendationStatus.pending,
        origin: RecommendationOrigin.ai,
        periodStart: friday,
        stats: const RecommendationStats(
          counts: PpeCounts(helmet: 2),
          inspections: 1,
        ),
        createdAt: created,
        simulated: true,
        sources: const [
          SourceRef(kind: SourceKind.pattern, id: helmetPatternId),
          SourceRef(
            kind: SourceKind.incident,
            id: 'INC-0103',
            inspectionId: 'INS-0042',
          ),
          SourceRef(
            kind: SourceKind.photo,
            id: 'EVD-0003',
            inspectionId: 'INS-0042',
          ),
          SourceRef(kind: SourceKind.inspection, id: 'INS-0042'),
        ],
      ),
      Recommendation(
        id: 'REC-0010',
        code: 'R-10',
        scope: RecommendationScope.week,
        priority: RecommendationPriority.high,
        ppe: null,
        text:
            '1. Punto de control de chaleco al reingreso de 14:00 en '
            'Sector B. 2. Reposición rápida de cascos y chalecos en garita '
            'de acopio.',
        originalText:
            '1. Punto de control de chaleco al reingreso de 14:00 en '
            'Sector B. 2. Reposición rápida de cascos y chalecos en garita '
            'de acopio.',
        status: RecommendationStatus.pending,
        origin: RecommendationOrigin.ai,
        periodStart: monday,
        stats: const RecommendationStats(
          counts: PpeCounts(helmet: 7, vest: 17),
          inspections: 48,
        ),
        createdAt: created,
        simulated: true,
        sources: const [
          SourceRef(kind: SourceKind.pattern, id: vestPatternId),
          SourceRef(kind: SourceKind.pattern, id: helmetPatternId),
          SourceRef(
            kind: SourceKind.incident,
            id: 'INC-0104',
            inspectionId: 'INS-0043',
          ),
          SourceRef(kind: SourceKind.inspection, id: 'INS-0043'),
        ],
      ),
    ];
  }

  @override
  Future<List<Recommendation>> list({
    RecommendationScope? scope,
    DateTime? periodStart,
  }) async {
    await _simulation.gate();
    return [
      for (final r in _items)
        if ((scope == null || r.scope == scope) &&
            (periodStart == null || _sameDay(r.periodStart, periodStart)))
          r,
    ];
  }

  @override
  Future<Recommendation?> get(String id) async {
    await _simulation.gate();
    return _items.where((r) => r.id == id).firstOrNull;
  }

  @override
  Future<Recommendation> update(
    String id, {
    String? text,
    RecommendationStatus? status,
  }) async {
    await _simulation.gate();
    final index = _items.indexWhere((r) => r.id == id);
    if (index < 0) {
      throw const AppFailure(
        'Recomendación no encontrada',
        kind: FailureKind.notFound,
      );
    }
    final current = _items[index];
    final edited = text != null && text.trim() != current.text;
    final next = current.copyWith(
      text: text?.trim(),
      status: status,
      origin: edited ? RecommendationOrigin.human : null,
    );
    _items[index] = next;
    return next;
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}
