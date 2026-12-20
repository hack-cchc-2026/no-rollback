import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:obravision_mobile/core/errors/app_failure.dart';

/// A local file sent as one part of a multipart request.
class UploadFile {
  const UploadFile(this.field, this.path);

  final String field;
  final String path;
}

/// Thin JSON client for the ObraVision API. Turns transport and HTTP errors
/// into [AppFailure] with Spanish messages that screens can show as they are.
class ApiClient {
  ApiClient({
    required String baseUrl,
    http.Client? client,
    this.timeout = const Duration(seconds: 25),
  }) : _base = Uri.parse(baseUrl.endsWith('/') ? baseUrl : '$baseUrl/'),
       _client = client ?? http.Client();

  final Uri _base;
  final http.Client _client;
  final Duration timeout;

  Uri uri(String path, [Map<String, String>? query]) => _base
      .resolve(path.startsWith('/') ? path.substring(1) : path)
      .replace(queryParameters: query);

  Future<Object?> get(String path, {Map<String, String>? query}) =>
      _send('GET', path, query: query);

  /// [conflictMessage] replaces the generic text for a 409 of this call.
  ///
  /// [wait] replaces the default time limit for calls the server answers
  /// slowly, such as closing an inspection.
  Future<Object?> post(
    String path, {
    Object? body,
    String? conflictMessage,
    Duration? wait,
  }) => _send(
    'POST',
    path,
    body: body,
    conflictMessage: conflictMessage,
    wait: wait,
  );

  Future<Object?> patch(String path, {Object? body}) =>
      _send('PATCH', path, body: body);

  Future<Object?> put(String path, {Object? body, String? conflictMessage}) =>
      _send('PUT', path, body: body, conflictMessage: conflictMessage);

  /// `multipart/form-data` upload: text [fields] plus local [files].
  Future<Object?> postMultipart(
    String path, {
    Map<String, String> fields = const {},
    List<UploadFile> files = const [],
  }) async {
    final request = http.MultipartRequest('POST', uri(path))
      ..fields.addAll(fields);
    for (final file in files) {
      request.files.add(
        await http.MultipartFile.fromPath(file.field, file.path),
      );
    }
    return _transmit(request, timeout * 6);
  }

  Future<Object?> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
    String? conflictMessage,
    Duration? wait,
  }) async {
    final request = http.Request(method, uri(path, query));
    if (body != null) {
      request.headers['content-type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    return _transmit(request, wait ?? timeout, conflictMessage);
  }

  Future<Object?> _transmit(
    http.BaseRequest request,
    Duration limit, [
    String? conflictMessage,
  ]) async {
    final http.Response response;
    try {
      response = await http.Response.fromStream(
        await _client.send(request).timeout(limit),
      ).timeout(limit);
    } on TimeoutException {
      throw const AppFailure.offline();
    } on http.ClientException {
      throw const AppFailure.offline();
    }
    return _decode(response, conflictMessage);
  }

  Object? _decode(http.Response response, [String? conflictMessage]) {
    final code = response.statusCode;
    if (code >= 200 && code < 300) {
      if (response.bodyBytes.isEmpty) return null;
      return jsonDecode(utf8.decode(response.bodyBytes));
    }
    throw switch (code) {
      404 => const AppFailure(
        'No se encontró lo que se pidió',
        kind: FailureKind.notFound,
      ),
      409 => AppFailure(
        conflictMessage ??
            'La acción no es posible ahora: el kit ya tiene una inspección '
                'en curso o el estado no lo permite',
      ),
      503 => const AppFailure(
        'El servidor de visión no está disponible',
        kind: FailureKind.server,
      ),
      _ => AppFailure(
        'El servidor respondió con un error ($code)',
        kind: FailureKind.server,
      ),
    };
  }

  void close() => _client.close();
}
