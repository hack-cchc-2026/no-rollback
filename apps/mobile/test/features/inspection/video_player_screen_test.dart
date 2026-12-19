import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/theme/app_theme.dart';
import 'package:obravision_mobile/features/inspection/models/evidence.dart';
import 'package:obravision_mobile/features/inspection/screens/video_player_screen.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

// ignore: always_use_package_imports
import '../../helpers/load_fonts.dart';

/// Stands in for the native player: reports a 10 s video and records calls.
class _FakeVideoPlatform extends VideoPlayerPlatform {
  _FakeVideoPlatform({this.failOnCreate = false});

  final bool failOnCreate;
  final calls = <String>[];
  final _events = StreamController<VideoEvent>();
  Duration position = Duration.zero;

  @override
  Future<void> init() async {}

  @override
  Future<int?> create(DataSource dataSource) async {
    if (failOnCreate) throw PlatformException(code: 'no-file');
    _events.add(
      VideoEvent(
        eventType: VideoEventType.initialized,
        duration: const Duration(seconds: 10),
        size: const Size(1280, 720),
      ),
    );
    return 1;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => _events.stream;

  @override
  Future<void> play(int playerId) async => calls.add('play');

  @override
  Future<void> pause(int playerId) async => calls.add('pause');

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async {}

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Future<void> seekTo(int playerId, Duration position) async {
    this.position = position;
    calls.add('seek ${position.inSeconds}');
  }

  @override
  Future<Duration> getPosition(int playerId) async => position;

  @override
  Future<void> dispose(int playerId) async => calls.add('dispose');

  @override
  Widget buildView(int playerId) => const SizedBox.expand();
}

final _video = Evidence(
  id: 'ev-1',
  inspectionId: 'ins-1',
  kind: EvidenceKind.video,
  storage: EvidenceStorage.file,
  path: '/tmp/clip.mp4',
  capturedAt: DateTime(2026, 12, 18, 11),
  unprotectedFaces: true,
);

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(412, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      home: VideoPlayerScreen(evidence: _video),
    ),
  );
  await tester.pump();
}

void main() {
  setUpAll(loadAppFonts);

  late _FakeVideoPlatform platform;
  late VideoPlayerPlatform previous;

  void install(_FakeVideoPlatform fake) {
    previous = VideoPlayerPlatform.instance;
    platform = fake;
    VideoPlayerPlatform.instance = fake;
    addTearDown(() => VideoPlayerPlatform.instance = previous);
  }

  testWidgets('shows the controls and plays and pauses', (tester) async {
    install(_FakeVideoPlatform());
    await _pump(tester);
    await tester.pump();

    expect(find.text('Video de evidencia'), findsOneWidget);
    expect(find.text('00:00 / 00:10'), findsOneWidget);
    expect(find.textContaining('Sin protección de rostros'), findsOneWidget);

    await tester.tap(find.byTooltip('Reproducir video'));
    await tester.pump();
    expect(platform.calls, contains('play'));
    expect(find.byTooltip('Pausar video'), findsOneWidget);

    await tester.tap(find.byTooltip('Pausar video'));
    await tester.pump();
    expect(platform.calls, contains('pause'));
  });

  testWidgets('releases the native player when the screen closes', (
    tester,
  ) async {
    install(_FakeVideoPlatform());
    await _pump(tester);
    await tester.pump();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    expect(platform.calls, contains('dispose'));
  });

  testWidgets('offers a retry when the file cannot be opened', (tester) async {
    install(_FakeVideoPlatform(failOnCreate: true));
    await _pump(tester);
    await tester.pump();

    expect(find.text('No se pudo reproducir'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
  });
}
