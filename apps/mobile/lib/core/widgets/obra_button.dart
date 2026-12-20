import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/theme/obra_colors.dart';

enum ObraButtonVariant { primary, secondary, danger }

class ObraButton extends StatelessWidget {
  const ObraButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.variant = ObraButtonVariant.primary,
    this.expand = true,
    this.loading = false,
    super.key,
  });

  const ObraButton.primary({
    required String label,
    required VoidCallback? onPressed,
    IconData? icon,
    bool expand = true,
    bool loading = false,
    Key? key,
  }) : this(
         label: label,
         onPressed: onPressed,
         icon: icon,
         expand: expand,
         loading: loading,
         key: key,
       );

  const ObraButton.secondary({
    required String label,
    required VoidCallback? onPressed,
    IconData? icon,
    bool expand = true,
    Key? key,
  }) : this(
         label: label,
         onPressed: onPressed,
         icon: icon,
         expand: expand,
         variant: ObraButtonVariant.secondary,
         key: key,
       );

  const ObraButton.danger({
    required String label,
    required VoidCallback? onPressed,
    IconData? icon,
    bool expand = true,
    Key? key,
  }) : this(
         label: label,
         onPressed: onPressed,
         icon: icon,
         expand: expand,
         variant: ObraButtonVariant.danger,
         key: key,
       );

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final ObraButtonVariant variant;
  final bool expand;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = context.obraColors;
    final enabled = onPressed != null && !loading;

    final (
      Color background,
      Color foreground,
      BorderSide? border,
    ) = switch (variant) {
      ObraButtonVariant.primary => (scheme.primary, scheme.onPrimary, null),
      ObraButtonVariant.secondary => (
        colors.surfaceElevated,
        scheme.onSurface,
        BorderSide(color: scheme.outline),
      ),
      ObraButtonVariant.danger => (colors.danger, colors.onDanger, null),
    };

    final style = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(
        Size(expand ? double.infinity : 0, AppSpacing.touchTarget),
      ),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      ),
      backgroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? background.withValues(alpha: 0.35)
            : background,
      ),
      foregroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? foreground.withValues(alpha: 0.6)
            : foreground,
      ),
      side: WidgetStatePropertyAll(border),
      elevation: const WidgetStatePropertyAll(0),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.button),
        ),
      ),
      textStyle: WidgetStatePropertyAll(Theme.of(context).textTheme.labelLarge),
    );

    final Widget leading = loading
        ? SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: foreground),
          )
        : (icon != null ? Icon(icon, size: 20) : const SizedBox.shrink());

    return FilledButton(
      onPressed: enabled ? onPressed : null,
      style: style,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (loading || icon != null) ...[
            leading,
            const SizedBox(width: AppSpacing.sm),
          ],
          Flexible(
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );
  }
}

/// Square icon button with a mandatory semantic label (no unlabeled icons).
class ObraIconButton extends StatelessWidget {
  const ObraIconButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.showBadge = false,
    this.size = AppSpacing.touchTarget,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool showBadge;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: label,
      child: ExcludeSemantics(
        child: SizedBox(
          width: size,
          height: size,
          child: Material(
            color: scheme.surfaceContainer,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.button),
              side: BorderSide(color: scheme.outline),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPressed,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Icon(icon, size: 20, color: scheme.onSurfaceVariant),
                  if (showBadge)
                    Positioned(
                      top: 12,
                      right: 12,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: context.obraColors.danger,
                          shape: BoxShape.circle,
                        ),
                        child: const SizedBox(width: 8, height: 8),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
