import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/core/network/api_client.dart';

ApiClient _client(MockClientHandler handler) =>
    ApiClient(baseUrl: 'http://host:8000', client: MockClient(handler));

void main() {
  test('builds URLs from the base and sends JSON bodies', () async {
    late http.Request seen;
    final api = _client((request) async {
      seen = request;
      return http.Response(jsonEncode({'ok': true}), 201);
    });

    final result = await api.post('/api/inspections', body: {'kitId': 'K'});

    expect(result, {'ok': true});
    expect(seen.url.toString(), 'http://host:8000/api/inspections');
    expect(seen.headers['content-type'], contains('application/json'));
    expect(jsonDecode(seen.body), {'kitId': 'K'});
  });

  test('passes query parameters and tolerates empty bodies', () async {
    late Uri seen;
    final api = _client((request) async {
      seen = request.url;
      return http.Response('', 204);
    });

    expect(await api.get('/x', query: {'limit': '5'}), isNull);
    expect(seen.query, 'limit=5');
  });

  test('maps HTTP errors to failures with clear messages', () async {
    Future<AppFailure> failure(int code) async {
      final api = _client((_) async => http.Response('{}', code));
      try {
        await api.get('/x');
      } on AppFailure catch (e) {
        return e;
      }
      fail('expected a failure for $code');
    }

    expect((await failure(404)).message, contains('No se encontró'));
    expect((await failure(409)).message, contains('inspección en curso'));
    expect((await failure(503)).message, contains('visión'));
    expect((await failure(500)).kind, FailureKind.server);
  });

  test('network problems and timeouts become offline failures', () async {
    final down = _client((_) async => throw http.ClientException('refused'));
    await expectLater(
      down.get('/x'),
      throwsA(
        isA<AppFailure>().having((e) => e.kind, 'kind', FailureKind.offline),
      ),
    );

    final slow = ApiClient(
      baseUrl: 'http://host:8000',
      timeout: const Duration(milliseconds: 10),
      client: MockClient((_) => Completer<http.Response>().future),
    );
    await expectLater(
      slow.get('/x'),
      throwsA(
        isA<AppFailure>().having((e) => e.kind, 'kind', FailureKind.offline),
      ),
    );
  });
}
