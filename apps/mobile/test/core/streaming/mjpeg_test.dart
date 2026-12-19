import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:obravision_mobile/core/streaming/live_video_source.dart';
import 'package:obravision_mobile/core/streaming/mjpeg_frame_parser.dart';
import 'package:obravision_mobile/core/streaming/mjpeg_video_source.dart';
import 'package:obravision_mobile/core/streaming/simulated_video_source.dart';

List<int> _jpeg(int marker) => [0xFF, 0xD8, marker, marker, 0xFF, 0xD9];

List<int> _part(int marker) => [
  ...'--frame\r\nContent-Type: image/jpeg\r\nContent-Length: 6\r\n\r\n'
      .codeUnits,
  ..._jpeg(marker),
  ...'\r\n'.codeUnits,
];

Future<void> _until(bool Function() condition) async {
  final watch = Stopwatch()..start();
  while (!condition()) {
    if (watch.elapsed > const Duration(seconds: 3)) fail('timed out');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

class _Server {
  _Server();

  final connections = <StreamController<List<int>>>[];
  var clientsClosed = 0;
  var requests = 0;
  int statusCode = 200;

  MockClient client() => MockClient.streaming((request, body) async {
    requests++;
    final controller = StreamController<List<int>>();
    connections.add(controller);
    return http.StreamedResponse(controller.stream, statusCode);
  });
}

void main() {
  group('MjpegFrameParser', () {
    test('extracts frames and ignores multipart headers', () {
      final parser = MjpegFrameParser();
      final frames = parser.add([..._part(1), ..._part(2)]);
      expect(frames, hasLength(2));
      expect(frames[0], _jpeg(1));
      expect(frames[1], _jpeg(2));
    });

    test('joins a frame split across chunks, even inside a marker', () {
      final parser = MjpegFrameParser();
      final bytes = _part(7);
      final cut = bytes.indexOf(0xD9); // between 0xFF and 0xD9
      expect(parser.add(bytes.sublist(0, cut)), isEmpty);
      final frames = parser.add(bytes.sublist(cut));
      expect(frames.single, _jpeg(7));
    });

    test('drops an endless frame instead of growing forever', () {
      final parser = MjpegFrameParser(maxFrameBytes: 16);
      expect(parser.add([0xFF, 0xD8, ...List.filled(64, 1)]), isEmpty);
      expect(parser.add(_part(3)).single, _jpeg(3));
    });
  });

  group('MjpegVideoSource', () {
    late _Server server;
    late MjpegVideoSource source;

    MjpegVideoSource build({
      Duration stallAfter = const Duration(milliseconds: 80),
    }) => MjpegVideoSource(
      Uri.parse('http://10.0.0.5:8001/streams/S1/processed'),
      clientFactory: server.client,
      stallAfter: stallAfter,
      baseRetryDelay: const Duration(milliseconds: 20),
      maxRetryDelay: const Duration(milliseconds: 80),
    );

    setUp(() => server = _Server());

    tearDown(() async => source.dispose());

    test('goes connecting, then live with the first frame', () async {
      source = build();
      expect(source.status.value, VideoStatus.disconnected);
      await source.start();
      expect(source.status.value, VideoStatus.connecting);
      expect(source.frame.value, isNull);

      server.connections.single.add(_part(1));
      await _until(() => source.status.value == VideoStatus.live);
      expect(source.frame.value, isNotNull);
      expect(source.isSimulated, isFalse);
    });

    test(
      'without frames it becomes stalled and drops the last frame',
      () async {
        source = build();
        await source.start();
        server.connections.single.add(_part(1));
        await _until(() => source.status.value == VideoStatus.live);

        await _until(() => source.status.value == VideoStatus.stalled);
        expect(source.frame.value, isNull);
      },
    );

    test('reconnects after the stream ends and recovers', () async {
      source = build();
      await source.start();
      server.connections.first.add(_part(1));
      await _until(() => source.status.value == VideoStatus.live);

      await server.connections.first.close();
      await _until(() => server.requests == 2);
      server.connections.last.add(_part(2));
      await _until(
        () => source.status.value == VideoStatus.live && server.requests == 2,
      );
    });

    test('a non-200 response is an error and keeps retrying', () async {
      server.statusCode = 404;
      source = build(stallAfter: const Duration(seconds: 5));
      await source.start();
      await _until(() => source.status.value == VideoStatus.error);
      expect(source.frame.value, isNull);
      await _until(() => server.requests >= 2);
    });

    test('stop closes the connection and stops retrying', () async {
      source = build();
      await source.start();
      server.connections.single.add(_part(1));
      await _until(() => source.status.value == VideoStatus.live);

      await source.stop();
      expect(source.status.value, VideoStatus.disconnected);
      expect(source.frame.value, isNull);
      final requests = server.requests;
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(server.requests, requests);
    });

    test('can be started again after stop', () async {
      source = build();
      await source.start();
      await source.stop();
      await source.start();
      expect(source.status.value, VideoStatus.connecting);
      expect(server.requests, 2);
    });

    test('dispose releases the network client', () async {
      var closed = 0;
      final client = _CountingClient(onClose: () => closed++);
      source = MjpegVideoSource(
        Uri.parse('http://10.0.0.5:8001/s'),
        clientFactory: () => client,
      );
      await source.start();
      await source.dispose();
      expect(closed, greaterThanOrEqualTo(1));
    });
  });

  group('SimulatedVideoSource', () {
    test(
      'is live while started, flagged simulated, and clears on stop',
      () async {
        final source = SimulatedVideoSource(
          interval: const Duration(milliseconds: 10),
        );
        expect(source.isSimulated, isTrue);
        await source.start();
        expect(source.status.value, VideoStatus.live);
        final first = source.frame.value;
        await _until(() => source.frame.value != first);

        await source.stop();
        expect(source.status.value, VideoStatus.disconnected);
        expect(source.frame.value, isNull);
        await source.dispose();
      },
    );
  });
}

class _CountingClient extends http.BaseClient {
  _CountingClient({required this.onClose});

  final void Function() onClose;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      Completer<http.StreamedResponse>().future;

  @override
  void close() => onClose();
}
