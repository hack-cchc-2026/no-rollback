import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/theme/obra_colors.dart';

enum StatusTone { danger, warning, safe, info, neutral }

/// Pill that communicates severity or state. [filled] is used for severity
/// (solid), the default tinted style for lifecycle states.
class StatusChip extends StatelessWidget {
  const StatusChip({
    required this.label,
    required this.tone,
    this.icon,
    this.filled = false,
    super.key,
  });

  final String label;
  final StatusTone tone;
  final IconData? icon;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = context.obraColors;

    final (Color base, Color onBase) = switch (tone) {
      StatusTone.danger => (colors.danger, colors.onDanger),
      StatusTone.warning => (colors.warning, colors.onWarning),
      StatusTone.safe => (colors.safe, colors.onSafe),
      StatusTone.info => (colors.info, colors.onInfo),
      StatusTone.neutral => (scheme.onSurfaceVariant, scheme.surface),
    };

    final Color background = filled
        ? base
        : base.withValues(alpha: tone == StatusTone.neutral ? 0.12 : 0.15);
    final Color foreground = filled ? onBase : base;
    final Color? borderColor = filled ? null : base.withValues(alpha: 0.35);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(9999),
        border: borderColor == null ? null : Border.all(color: borderColor),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xs,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: foreground),
              const SizedBox(width: AppSpacing.xs),
            ],
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(color: foreground),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
