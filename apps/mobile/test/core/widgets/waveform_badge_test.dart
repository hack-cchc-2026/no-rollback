import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/theme/app_theme.dart';
import 'package:obravision_mobile/core/widgets/audio_waveform.dart';
import 'package:obravision_mobile/core/widgets/simulated_badge.dart';

Widget _host(Widget child) {
  return MaterialApp(
    theme: AppTheme.dark,
    home: Scaffold(body: SizedBox(width: 300, child: child)),
  );
}

void main() {
  testWidgets('waveform animates only while active', (tester) async {
    await tester.pumpWidget(_host(const AudioWaveform(active: false)));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);

    await tester.pumpWidget(_host(const AudioWaveform(active: true)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.hasRunningAnimations, isTrue);

    await tester.pumpWidget(_host(const AudioWaveform(active: false)));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('waveform releases its ticker on dispose', (tester) async {
    await tester.pumpWidget(_host(const AudioWaveform(active: true)));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('waveform is quiet with reduced motion', (tester) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: _host(const AudioWaveform(active: true)),
      ),
    );
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('simulated badge is labelled', (tester) async {
    await tester.pumpWidget(_host(const SimulatedBadge()));
    expect(find.text('Simulado'), findsOneWidget);
  });
}
