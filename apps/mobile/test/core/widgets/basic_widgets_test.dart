import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/theme/app_theme.dart';
import 'package:obravision_mobile/core/theme/obra_colors.dart';
import 'package:obravision_mobile/core/widgets/metric_card.dart';
import 'package:obravision_mobile/core/widgets/obra_button.dart';
import 'package:obravision_mobile/core/widgets/obra_card.dart';
import 'package:obravision_mobile/core/widgets/obra_header.dart';
import 'package:obravision_mobile/core/widgets/section_header.dart';
import 'package:obravision_mobile/core/widgets/status_chip.dart';

Widget _host(Widget child) {
  return MaterialApp(
    theme: AppTheme.dark,
    home: Scaffold(body: Center(child: child)),
  );
}

void main() {
  group('ObraButton', () {
    testWidgets('meets the 48 px touch target and fires onPressed', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          ObraButton.primary(
            label: 'Iniciar inspección',
            icon: LucideIcons.video,
            expand: false,
            onPressed: () => taps++,
          ),
        ),
      );
      expect(tester.getSize(find.byType(FilledButton)).height, 48);
      await tester.tap(find.text('Iniciar inspección'));
      expect(taps, 1);
    });

    testWidgets('does not fire when disabled or loading', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          Column(
            children: [
              const ObraButton.secondary(label: 'Off', onPressed: null),
              ObraButton.primary(
                label: 'Cargando',
                loading: true,
                onPressed: () => taps++,
              ),
            ],
          ),
        ),
      );
      await tester.tap(find.text('Off'), warnIfMissed: false);
      await tester.tap(find.text('Cargando'), warnIfMissed: false);
      expect(taps, 0);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('icon button exposes its label to accessibility', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          ObraIconButton(
            icon: LucideIcons.bell,
            label: 'Notificaciones de obra',
            onPressed: () {},
            showBadge: true,
          ),
        ),
      );
      expect(find.bySemanticsLabel('Notificaciones de obra'), findsOneWidget);
      expect(tester.getSize(find.byType(ObraIconButton)), const Size(48, 48));
    });
  });

  group('StatusChip', () {
    testWidgets('filled chip uses the severity color', (tester) async {
      await tester.pumpWidget(
        _host(
          const StatusChip(
            label: 'Crítico',
            tone: StatusTone.danger,
            filled: true,
            icon: LucideIcons.shieldAlert,
          ),
        ),
      );
      final box = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(StatusChip),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      expect((box.decoration as BoxDecoration).color, ObraColors.dark.danger);
      expect(find.text('Crítico'), findsOneWidget);
    });

    testWidgets('tinted chip is translucent', (tester) async {
      await tester.pumpWidget(
        _host(const StatusChip(label: 'En progreso', tone: StatusTone.info)),
      );
      final box = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(StatusChip),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      expect((box.decoration as BoxDecoration).color!.a, lessThan(0.5));
    });
  });

  testWidgets('ObraCard and MetricCard render and react to taps', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      _host(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ObraCard(onTap: () => taps++, child: const Text('Tarjeta')),
            const SizedBox(
              width: 120,
              child: MetricCard(label: 'Inspecciones', value: '4'),
            ),
          ],
        ),
      ),
    );
    await tester.tap(find.text('Tarjeta'));
    expect(taps, 1);
    expect(find.text('Inspecciones'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
  });

  testWidgets('SectionHeader shows its action only when it has a callback', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      _host(
        SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SectionHeader(
                title: 'Incidencias recientes',
                actionLabel: 'Ver todas',
                onAction: () => taps++,
              ),
              const SectionHeader(
                title: 'Resumen de hoy',
                monoTrailing: '18 DIC',
                actionLabel: 'Oculta',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('Ver todas'));
    expect(taps, 1);
    expect(find.text('Oculta'), findsNothing);
    expect(find.text('18 DIC'), findsOneWidget);
  });

  testWidgets('ObraHeader shows brand, notification button and avatar', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        SizedBox(
          width: 360,
          child: ObraHeader(
            hasUnread: true,
            onNotifications: () {},
            avatar: const ObraAvatar(initials: 'CM'),
          ),
        ),
      ),
    );
    expect(find.text('obravision'), findsOneWidget);
    expect(find.text('CM'), findsOneWidget);
    expect(find.bySemanticsLabel('Notificaciones de obra'), findsOneWidget);
  });
}
