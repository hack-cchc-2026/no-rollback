import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/streaming/live_video_source.dart';
import 'package:obravision_mobile/core/theme/app_theme.dart';
import 'package:obravision_mobile/core/widgets/live_video_view.dart';
import 'package:obravision_mobile/features/inspection/screens/live_video_zoom_screen.dart';

// ignore: always_use_package_imports
import '../../helpers/fake_video_source.dart';
// ignore: always_use_package_imports
import '../../helpers/load_fonts.dart';

Widget _host(Widget child) => MaterialApp(
  theme: AppTheme.dark,
  home: Scaffold(body: child),
);

double _scale(WidgetTester tester) {
  final viewer = tester.widget<InteractiveViewer>(
    find.byType(InteractiveViewer),
  );
  return viewer.transformationController!.value.getMaxScaleOnAxis();
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('the expand button opens the zoomable video', (tester) async {
    final source = FakeVideoSource();
    await tester.pumpWidget(
      _host(
        Builder(
          builder: (context) => LiveVideoView(
            source: source,
            onExpand: () => LiveVideoZoomScreen.open(context, source),
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Ampliar video'));
    await tester.pumpAndSettle();

    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(find.textContaining('Pellizca para acercar'), findsOneWidget);
  });

  testWidgets('double tap zooms in and a second one goes back', (tester) async {
    final source = FakeVideoSource()..statusNotifier.value = VideoStatus.live;
    await tester.pumpWidget(_host(LiveVideoZoomScreen(source: source)));
    expect(_scale(tester), 1);

    final center = tester.getCenter(find.byType(InteractiveViewer));
    await tester.tap(find.byType(InteractiveViewer));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(center);
    await tester.pumpAndSettle();
    expect(_scale(tester), greaterThan(2));

    await tester.tap(find.byType(InteractiveViewer));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(center);
    await tester.pumpAndSettle();
    expect(_scale(tester), 1);
  });

  testWidgets('the reset button restores the whole picture', (tester) async {
    final source = FakeVideoSource()..statusNotifier.value = VideoStatus.live;
    await tester.pumpWidget(_host(LiveVideoZoomScreen(source: source)));
    final center = tester.getCenter(find.byType(InteractiveViewer));
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(center);
    await tester.pumpAndSettle();
    expect(_scale(tester), greaterThan(2));

    await tester.tap(find.byTooltip('Restablecer zoom'));
    await tester.pumpAndSettle();

    expect(_scale(tester), 1);
  });
}
