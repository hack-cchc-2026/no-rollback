import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/theme/app_theme.dart';
import 'package:obravision_mobile/core/widgets/obra_dialogs.dart';

Future<void> _pumpHost(
  WidgetTester tester,
  Future<void> Function(BuildContext context) onTap,
) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => onTap(context),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('confirm dialog returns true only on confirm', (tester) async {
    bool? result;
    await _pumpHost(tester, (context) async {
      result = await showObraConfirmDialog(
        context,
        title: 'Finalizar inspección',
        message: 'Se generará el informe.',
        confirmLabel: 'Finalizar',
      );
    });

    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Finalizar inspección'), findsOneWidget);
    await tester.tap(find.text('Finalizar'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('cancel and dismissing both return false', (tester) async {
    bool? result;
    await _pumpHost(tester, (context) async {
      result = await showObraConfirmDialog(
        context,
        title: 'Descartar hallazgo',
        message: 'No se incluirá en el informe.',
        confirmLabel: 'Descartar',
        destructive: true,
      );
    });

    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(result, isFalse);

    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(result, isFalse);
  });

  testWidgets('bottom sheet shows content and closes with the back button', (
    tester,
  ) async {
    await _pumpHost(tester, (context) async {
      await showObraBottomSheet<void>(
        context,
        title: 'Detalle de incidencia',
        builder: (context) => const Text('Contenido'),
      );
    });

    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Detalle de incidencia'), findsOneWidget);
    expect(find.text('Contenido'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Contenido'), findsNothing);
  });
}
