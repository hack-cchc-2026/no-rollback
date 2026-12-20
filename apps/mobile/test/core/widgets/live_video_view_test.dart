import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/streaming/live_video_source.dart';
import 'package:obravision_mobile/core/theme/app_theme.dart';
import 'package:obravision_mobile/core/widgets/live_video_view.dart';

// ignore: always_use_package_imports
import '../../helpers/fake_video_source.dart';
// ignore: always_use_package_imports
import '../../helpers/load_fonts.dart';

Widget _host(Widget child) => MaterialApp(
  theme: AppTheme.dark,
  home: Scaffold(body: Center(child: child)),
);

void main() {
  setUpAll(loadAppFonts);

  testWidgets('shows each non-live state and never a stale frame', (
    tester,
  ) async {
    final source = FakeVideoSource();
    await tester.pumpWidget(_host(LiveVideoView(source: source)));
    expect(find.text('Video detenido'), findsOneWidget);

    source.statusNotifier.value = VideoStatus.connecting;
    await tester.pump();
    expect(find.text('Conectando…'), findsOneWidget);

    source.statusNotifier.value = VideoStatus.stalled;
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.textContaining('Sin señal'), findsNothing);
    expect(find.text('Video detenido'), findsNothing);
    expect(find.byType(Image), findsNothing);

    source.statusNotifier.value = VideoStatus.live;
    await tester.pump();
    expect(find.textContaining('Sin señal'), findsNothing);
  });

  testWidgets('error offers retry', (tester) async {
    final source = FakeVideoSource()..statusNotifier.value = VideoStatus.error;
    var retries = 0;
    await tester.pumpWidget(
      _host(LiveVideoView(source: source, onRetry: () => retries++)),
    );
    await tester.tap(find.text('Reintentar'));
    expect(retries, 1);
  });

  testWidgets('paused hides the signal with its own message', (tester) async {
    final source = FakeVideoSource()..statusNotifier.value = VideoStatus.live;
    await tester.pumpWidget(_host(LiveVideoView(source: source, paused: true)));
    expect(find.text('Inspección en pausa'), findsOneWidget);
  });

  testWidgets('the simulated source is always badged', (tester) async {
    final source = FakeVideoSource(isSimulated: true)
      ..statusNotifier.value = VideoStatus.live;
    await tester.pumpWidget(_host(LiveVideoView(source: source)));
    expect(find.text('SIMULADO'), findsOneWidget);
  });

  testWidgets('overlay only shows while live', (tester) async {
    final source = FakeVideoSource()..statusNotifier.value = VideoStatus.live;
    await tester.pumpWidget(
      _host(LiveVideoView(source: source, overlay: const Text('cajas'))),
    );
    expect(find.text('cajas'), findsOneWidget);
    source.statusNotifier.value = VideoStatus.stalled;
    await tester.pump();
    expect(find.text('cajas'), findsNothing);
  });

  testWidgets('a new frame does not rebuild the parent', (tester) async {
    final source = FakeVideoSource()..statusNotifier.value = VideoStatus.live;
    var parentBuilds = 0;
    await tester.pumpWidget(
      _host(
        Builder(
          builder: (context) {
            parentBuilds++;
            return LiveVideoView(source: source);
          },
        ),
      ),
    );
    final baseline = parentBuilds;

    final bytes = Uint8List.fromList(List.filled(8, 0));
    for (var i = 0; i < 5; i++) {
      source.frameNotifier.value = MemoryImage(
        Uint8List.fromList([...bytes, i]),
      );
      await tester.pump();
    }
    expect(parentBuilds, baseline);
  });
}
