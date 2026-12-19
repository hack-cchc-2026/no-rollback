import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/core/network/api_client.dart';
import 'package:obravision_mobile/data_mock/mock_analytics_data.dart';
import 'package:obravision_mobile/data_mock/mock_analytics_repository.dart';
import 'package:obravision_mobile/data_mock/mock_simulation.dart';
import 'package:obravision_mobile/data_remote/remote_analytics_repository.dart';
import 'package:obravision_mobile/features/analytics/models/period_summary.dart';
import 'package:obravision_mobile/features/analytics/models/ppe_kind.dart';

String _body(String name) =>
    File('test/features/analytics/fixtures/$name').readAsStringSync();

void main() {
  test(
    'asks for a summary with the project, period, date and filters',
    () async {
      late Uri asked;
      final api = ApiClient(
        baseUrl: 'http://api',
        client: MockClient((request) async {
          asked = request.url;
          return http.Response.bytes(
            utf8.encode(_body('summary_week.json')),
            200,
          );
        }),
      );

      final summary = await RemoteAnalyticsRepository(api).summary(
        project: 'Obra Demo (datos simulados)',
        period: SummaryPeriod.week,
        date: DateTime(2026, 12, 18),
        ppe: PpeKind.vest,
      );

      expect(asked.path, '/api/summaries');
      expect(asked.queryParameters, {
        'project': 'Obra Demo (datos simulados)',
        'period': 'WEEK',
        'date': '2026-12-18',
        'ppe': 'VEST',
      });
      expect(summary.incidents.total, 13);
    },
  );

  test('asks for patterns with inclusive days and a sector', () async {
    late Uri asked;
    final api = ApiClient(
      baseUrl: 'http://api',
      client: MockClient((request) async {
        asked = request.url;
        return http.Response.bytes(utf8.encode(_body('patterns.json')), 200);
      }),
    );

    final result = await RemoteAnalyticsRepository(api).patterns(
      project: 'P',
      from: DateTime(2026, 11, 21),
      to: DateTime(2026, 12, 18),
      sector: 'Sector B · Acopio',
    );

    expect(asked.queryParameters['from'], '2026-11-21');
    expect(asked.queryParameters['to'], '2026-12-18');
    expect(asked.queryParameters['sector'], 'Sector B · Acopio');
    expect(asked.queryParameters.containsKey('ppe'), isFalse);
    expect(result.patterns, isNotEmpty);
  });

  test('an unknown project is a not found failure, as in the API', () async {
    final repository = MockAnalyticsRepository(
      MockAnalyticsData.build(DateTime(2026, 12, 19)),
      MockSimulation.instant(),
    );

    expect(
      repository.summary(
        project: 'Otra obra',
        period: SummaryPeriod.day,
        date: DateTime(2026, 12, 18),
      ),
      throwsA(
        isA<AppFailure>().having((f) => f.kind, 'kind', FailureKind.notFound),
      ),
    );
  });
}
