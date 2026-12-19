import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/core/theme/app_theme.dart';
import 'package:obravision_mobile/core/widgets/async_value_view.dart';
import 'package:obravision_mobile/core/widgets/skeleton.dart';
import 'package:obravision_mobile/core/widgets/state_views.dart';

Widget _host(Widget child) {
  return MaterialApp(
    theme: AppTheme.dark,
    home: Scaffold(body: child),
  );
}

Widget _view(AsyncValue<List<int>> value, {VoidCallback? onRetry}) {
  return _host(
    AsyncValueView<List<int>>(
      value: value,
      isEmpty: (items) => items.isEmpty,
      emptyTitle: 'Sin incidencias',
      onRetry: onRetry,
      data: (items) => Text('items: ${items.length}'),
    ),
  );
}

void main() {
  testWidgets('shows skeletons while loading', (tester) async {
    await tester.pumpWidget(_view(const AsyncValue.loading()));
    expect(find.byType(SkeletonList), findsOneWidget);
  });

  testWidgets('shows data', (tester) async {
    await tester.pumpWidget(_view(const AsyncValue.data([1, 2])));
    expect(find.text('items: 2'), findsOneWidget);
  });

  testWidgets('shows the empty state', (tester) async {
    await tester.pumpWidget(_view(const AsyncValue.data([])));
    expect(find.text('Sin incidencias'), findsOneWidget);
    expect(find.byType(EmptyState), findsOneWidget);
  });

  testWidgets('shows the error state with a working retry', (tester) async {
    var retries = 0;
    await tester.pumpWidget(
      _view(
        AsyncValue.error(const AppFailure('Falló la carga'), StackTrace.empty),
        onRetry: () => retries++,
      ),
    );
    expect(find.byType(ErrorState), findsOneWidget);
    expect(find.text('Falló la carga'), findsOneWidget);
    await tester.tap(find.text('Reintentar'));
    expect(retries, 1);
  });

  testWidgets('maps offline failures to the offline state', (tester) async {
    await tester.pumpWidget(
      _view(
        AsyncValue.error(const AppFailure.offline(), StackTrace.empty),
        onRetry: () {},
      ),
    );
    expect(find.byType(OfflineState), findsOneWidget);
    expect(find.text('Sin conexión'), findsOneWidget);
  });

  testWidgets('keeps stale data visible during a refresh', (tester) async {
    var calls = 0;
    final completer = Completer<List<int>>();
    final provider = FutureProvider<List<int>>((ref) {
      calls++;
      return calls == 1 ? Future.value([1]) : completer.future;
    });
    late WidgetRef widgetRef;

    await tester.pumpWidget(
      ProviderScope(
        child: _host(
          Consumer(
            builder: (context, ref, _) {
              widgetRef = ref;
              return AsyncValueView<List<int>>(
                value: ref.watch(provider),
                data: (items) => Text('items: ${items.length}'),
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('items: 1'), findsOneWidget);

    widgetRef.invalidate(provider);
    await tester.pump();
    expect(find.text('items: 1'), findsOneWidget);
    expect(find.byType(SkeletonList), findsNothing);
  });

  testWidgets('skeleton stops animating with reduced motion', (tester) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: _host(const SkeletonBox(width: 100)),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('offline banner announces itself', (tester) async {
    await tester.pumpWidget(_host(const OfflineBanner()));
    expect(find.textContaining('Sin conexión'), findsOneWidget);
  });
}
