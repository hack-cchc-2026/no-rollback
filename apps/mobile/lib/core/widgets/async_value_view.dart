import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/core/widgets/skeleton.dart';
import 'package:obravision_mobile/core/widgets/state_views.dart';

/// Resolves any [AsyncValue] into loading, error, offline, empty or data.
/// Stale data stays visible while a refresh is in flight.
class AsyncValueView<T> extends StatelessWidget {
  const AsyncValueView({
    required this.value,
    required this.data,
    this.isEmpty,
    this.emptyTitle = 'Sin datos',
    this.emptyMessage,
    this.onRetry,
    this.loading,
    super.key,
  });

  final AsyncValue<T> value;
  final Widget Function(T data) data;

  /// Decides when the loaded data counts as "nothing to show".
  final bool Function(T data)? isEmpty;
  final String emptyTitle;
  final String? emptyMessage;
  final VoidCallback? onRetry;
  final Widget? loading;

  @override
  Widget build(BuildContext context) {
    return value.when(
      skipLoadingOnReload: true,
      skipLoadingOnRefresh: true,
      loading: () => loading ?? const SkeletonList(),
      error: (error, _) {
        if (error is AppFailure && error.kind == FailureKind.offline) {
          return OfflineState(message: error.message, onRetry: onRetry);
        }
        return ErrorState(
          message: error is AppFailure ? error.message : null,
          onRetry: onRetry,
        );
      },
      data: (value) {
        if (isEmpty?.call(value) ?? false) {
          return EmptyState(title: emptyTitle, message: emptyMessage);
        }
        return data(value);
      },
    );
  }
}
