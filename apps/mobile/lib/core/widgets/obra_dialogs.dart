import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/widgets/glass_panel.dart';
import 'package:obravision_mobile/core/widgets/obra_button.dart';

/// Returns true only when the user explicitly confirms.
Future<bool> showObraConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Cancelar',
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actionsPadding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      actions: [
        Row(
          children: [
            Expanded(
              child: ObraButton.secondary(
                label: cancelLabel,
                onPressed: () => Navigator.of(context).pop(false),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: destructive
                  ? ObraButton.danger(
                      label: confirmLabel,
                      onPressed: () => Navigator.of(context).pop(true),
                    )
                  : ObraButton.primary(
                      label: confirmLabel,
                      onPressed: () => Navigator.of(context).pop(true),
                    ),
            ),
          ],
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Contextual sheet with the glass surface, drag handle and safe-area padding.
Future<T?> showObraBottomSheet<T>(
  BuildContext context, {
  required Widget Function(BuildContext context) builder,
  String? title,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    // Tab screens live inside the shell: without the root navigator the
    // sheet would open underneath the bottom bar.
    useRootNavigator: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    elevation: 0,
    builder: (context) => _SheetFrame(title: title, child: builder(context)),
  );
}

class _SheetFrame extends StatelessWidget {
  const _SheetFrame({required this.child, this.title});

  final Widget child;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: GlassPanel(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.lg),
        ),
        fill: theme.colorScheme.surfaceContainer.withValues(alpha: 0.92),
        // The sheet draws under the system navigation bar, so it leaves
        // room for it.
        padding: EdgeInsets.fromLTRB(
          AppSpacing.pageMargin,
          AppSpacing.sm,
          AppSpacing.pageMargin,
          AppSpacing.lg + MediaQuery.paddingOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.outline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                  child: const SizedBox(width: 36, height: 4),
                ),
              ),
              if (title != null) ...[
                const SizedBox(height: AppSpacing.md),
                Text(title!, style: theme.textTheme.titleMedium),
              ],
              const SizedBox(height: AppSpacing.md),
              // The glass panel paints a background; list tiles need their
              // own Material to draw ink on.
              Material(type: MaterialType.transparency, child: child),
            ],
          ),
        ),
      ),
    );
  }
}
