import 'package:obravision_mobile/features/analytics/data/analytics_calculator.dart';
import 'package:obravision_mobile/features/analytics/models/ppe_kind.dart';

/// Simulated cases and inspections behind the daily report, the weekly report
/// and the patterns, so the three tell the same story (D-038).
///
/// Dates hang from the last Friday before [now]: that week (Monday to Friday)
/// has 17 missing vests and 7 missing helmets, and the week before 15 and 11.
/// The "Sector B · Acopio" vests from 14:05 to 15:05 and the "Nivel 3 · Losas"
/// helmets from 9:35 to 10:48 repeat every week and form the two patterns.
abstract final class MockAnalyticsData {
  static const project = 'Torre Costanera';
  static const acopio = 'Sector B · Acopio';
  static const level3 = 'Nivel 3 · Losas';
  static const facade = 'Sector A · Fachada';
  static const storage = 'Sector C · Bodega';

  /// The Friday the daily report opens on.
  static DateTime lastFriday(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    var back = (today.weekday - DateTime.friday + 7) % 7;
    if (back == 0) back = 7;
    return DateTime(today.year, today.month, today.day - back);
  }

  static AnalyticsCalculator build(DateTime now) {
    final friday = lastFriday(now);
    final monday = DateTime(friday.year, friday.month, friday.day - 4);
    DateTime weekStart(int weeksBack) =>
        DateTime(monday.year, monday.month, monday.day - 7 * weeksBack);

    final inspections = <AnalyticsInspection>[
      ..._thisWeek(monday),
      for (var k = 1; k <= 8; k++) ..._plainWeek(weekStart(k)),
    ];

    final drafts = <_Draft>[
      ..._currentWeekCases(monday),
      ..._week(
        weekStart(1),
        1,
        vestFocus: [0, 0, 1, 2, 2, 3, 4, 4],
        helmetFocus: [0, 1, 2, 3, 4],
        vestOther: 7,
        helmetOther: 6,
      ),
      ..._week(
        weekStart(2),
        2,
        vestFocus: [0, 1, 1, 2, 3, 3, 4, 4],
        helmetFocus: [0, 1, 2, 3, 4],
        vestOther: 6,
        helmetOther: 4,
      ),
      ..._week(
        weekStart(3),
        3,
        vestFocus: [0, 1, 2, 2, 3, 4, 4],
        helmetFocus: [0, 1, 2, 3, 4],
        vestOther: 6,
        helmetOther: 4,
      ),
      ..._week(
        weekStart(4),
        4,
        vestFocus: [0, 1, 2, 2, 3],
        helmetFocus: [0, 1, 1, 2, 2, 3],
        vestOther: 5,
        helmetOther: 3,
      ),
      ..._week(
        weekStart(5),
        5,
        vestFocus: [0, 1, 2, 3, 3, 4],
        helmetFocus: [0, 1, 2, 3, 3, 4],
        vestOther: 5,
        helmetOther: 3,
      ),
      ..._week(
        weekStart(6),
        6,
        vestFocus: [0, 1, 2, 3, 3, 4],
        helmetFocus: [0, 1, 2, 3, 3, 4],
        vestOther: 5,
        helmetOther: 3,
      ),
      ..._week(
        weekStart(7),
        7,
        vestFocus: [0, 1, 2, 3, 4, 4],
        helmetFocus: [0, 1, 2, 3, 4, 4],
        vestOther: 5,
        helmetOther: 3,
      ),
      ..._week(
        weekStart(8),
        8,
        vestFocus: [1, 1, 2, 3, 4, 4],
        helmetFocus: [1, 1, 2, 3, 4, 4],
        vestOther: 5,
        helmetOther: 3,
      ),
    ];

    drafts.sort((a, b) => a.at.compareTo(b.at));
    final cases = <AnalyticsCase>[];
    for (final (index, draft) in drafts.indexed) {
      cases.add(
        AnalyticsCase(
          id: 'AN-${(index + 1).toString().padLeft(4, '0')}',
          inspectionId: _inspectionAt(inspections, draft.at),
          at: draft.at,
          sector: draft.sector,
          kind: draft.kind,
          review: draft.at.isBefore(friday)
              ? CaseReview.confirmed
              : CaseReview.pending,
        ),
      );
    }
    return AnalyticsCalculator(
      project: project,
      cases: cases,
      inspections: inspections,
    );
  }

  static String _inspectionAt(List<AnalyticsInspection> all, DateTime at) {
    final sameDay = [
      for (final i in all)
        if (_sameDay(i.startedAt, at)) i,
    ]..sort((a, b) => a.startedAt.compareTo(b.startedAt));
    if (sameDay.isEmpty) return 'INS-NONE';
    AnalyticsInspection chosen = sameDay.first;
    for (final i in sameDay) {
      if (!i.startedAt.isAfter(at)) chosen = i;
    }
    return chosen.id;
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static const _vestFocusTimes = [
    '14:05',
    '14:12',
    '14:20',
    '14:30',
    '14:40',
    '14:50',
    '15:00',
    '15:05',
  ];
  static const _helmetFocusTimes = [
    '09:35',
    '09:50',
    '10:05',
    '10:22',
    '10:34',
    '10:48',
  ];

  /// Monday to Friday of the week that holds the figures of the mockup.
  static List<_Draft> _currentWeekCases(DateTime monday) {
    _Draft d(int day, String time, String sector, PpeKind kind) =>
        _Draft(_at(monday, day, time), sector, kind);
    return [
      d(0, '14:12', acopio, PpeKind.vest),
      d(1, '14:20', acopio, PpeKind.vest),
      d(2, '14:05', acopio, PpeKind.vest),
      d(2, '14:40', acopio, PpeKind.vest),
      d(3, '15:05', acopio, PpeKind.vest),
      d(4, '14:18', acopio, PpeKind.vest),
      d(4, '14:20', acopio, PpeKind.vest),
      d(4, '14:24', acopio, PpeKind.vest),
      d(4, '14:26', acopio, PpeKind.vest),
      d(0, '12:30', facade, PpeKind.vest),
      d(1, '09:10', facade, PpeKind.vest),
      d(1, '16:05', storage, PpeKind.vest),
      d(2, '15:15', facade, PpeKind.vest),
      d(2, '13:00', level3, PpeKind.vest),
      d(2, '09:25', storage, PpeKind.vest),
      d(3, '17:05', facade, PpeKind.vest),
      d(3, '16:10', level3, PpeKind.vest),
      d(0, '09:40', level3, PpeKind.helmet),
      d(1, '10:05', level3, PpeKind.helmet),
      d(2, '09:50', level3, PpeKind.helmet),
      d(2, '10:30', level3, PpeKind.helmet),
      d(4, '10:22', level3, PpeKind.helmet),
      d(4, '10:34', level3, PpeKind.helmet),
      d(3, '15:20', facade, PpeKind.helmet),
    ];
  }

  /// A past week: the recurring cases (on the given weekdays) plus scattered
  /// ones in other sectors and hours, so only two patterns appear.
  static List<_Draft> _week(
    DateTime monday,
    int weeksBack, {
    required List<int> vestFocus,
    required List<int> helmetFocus,
    required int vestOther,
    required int helmetOther,
  }) {
    return [
      for (final (n, day) in vestFocus.indexed)
        _Draft(
          _at(monday, day, _vestFocusTimes[(n + weeksBack) % 8]),
          acopio,
          PpeKind.vest,
        ),
      for (final (n, day) in helmetFocus.indexed)
        _Draft(
          _at(monday, day, _helmetFocusTimes[(n + weeksBack) % 6]),
          level3,
          PpeKind.helmet,
        ),
      for (var n = 0; n < vestOther; n++)
        _Draft(
          _scattered(monday, weeksBack, n, 17),
          const [facade, level3, storage][n % 3],
          PpeKind.vest,
        ),
      for (var n = 0; n < helmetOther; n++)
        _Draft(
          _scattered(monday, weeksBack, n, 53),
          const [facade, storage][n % 2],
          PpeKind.helmet,
        ),
    ];
  }

  static DateTime _scattered(DateTime monday, int weeksBack, int n, int seed) {
    final minute = 420 + (n * 131 + weeksBack * 71 + seed) % 600;
    final day = (n + weeksBack) % 5;
    return DateTime(
      monday.year,
      monday.month,
      monday.day + day,
      minute ~/ 60,
      minute % 60,
    );
  }

  static DateTime _at(DateTime monday, int day, String time) => DateTime(
    monday.year,
    monday.month,
    monday.day + day,
    int.parse(time.substring(0, 2)),
    int.parse(time.substring(3)),
  );

  static const _measure = {PpeKind.helmet: 0.05, PpeKind.vest: 0.09};

  static AnalyticsInspection _inspection(
    String id,
    DateTime start,
    int minutes,
    String sector,
  ) => AnalyticsInspection(
    id: id,
    startedAt: start,
    duration: Duration(minutes: minutes),
    sector: sector,
    nonCompliantShare: _measure,
    unknownShare: 0.1,
  );

  /// 48 inspections and 16 h 40 min; Friday has 12 in 4 h 12 min, with the
  /// two that hold the findings of the mockup (#042 and #043).
  static List<AnalyticsInspection> _thisWeek(DateTime monday) {
    final sectors = [facade, acopio, level3, storage];
    final result = <AnalyticsInspection>[];
    const totals = [190, 180, 190, 188];
    for (var day = 0; day < 4; day++) {
      final day0 = DateTime(monday.year, monday.month, monday.day + day);
      for (var n = 0; n < 9; n++) {
        final minutes = totals[day] ~/ 9 + (n < totals[day] % 9 ? 1 : 0);
        result.add(
          _inspection(
            'INS-${_key(day0)}-$n',
            day0.add(Duration(hours: 8, minutes: n * 50)),
            minutes,
            sectors[n % 4],
          ),
        );
      }
    }
    final fri = DateTime(monday.year, monday.month, monday.day + 4);
    const starts = [
      '08:00',
      '08:35',
      '09:10',
      '09:45',
      '11:00',
      '11:35',
      '12:10',
      '12:45',
      '13:20',
      '15:00',
    ];
    for (final (n, time) in starts.indexed) {
      result.add(
        _inspection(
          'INS-${_key(fri)}-$n',
          _at(monday, 4, time),
          21,
          sectors[n % 4],
        ),
      );
    }
    result
      ..add(_inspection('INS-0042', _at(monday, 4, '10:15'), 24, level3))
      ..add(_inspection('INS-0043', _at(monday, 4, '14:10'), 18, acopio));
    return result;
  }

  static List<AnalyticsInspection> _plainWeek(DateTime monday) => [
    for (var day = 0; day < 5; day++)
      for (var n = 0; n < 8; n++)
        _inspection(
          'INS-${_key(DateTime(monday.year, monday.month, monday.day + day))}-$n',
          DateTime(monday.year, monday.month, monday.day + day, 8, n * 55),
          20,
          [facade, acopio, level3, storage][n % 4],
        ),
  ];

  static String _key(DateTime d) =>
      '${d.year}${d.month.toString().padLeft(2, '0')}'
      '${d.day.toString().padLeft(2, '0')}';
}

class _Draft {
  const _Draft(this.at, this.sector, this.kind);

  final DateTime at;
  final String sector;
  final PpeKind kind;
}
