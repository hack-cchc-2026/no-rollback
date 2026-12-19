import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/theme/app_typography.dart';

class SectionHeader extends StatelessWidget {
  const SectionHeader({
    required this.title,
    this.actionLabel,
    this.onAction,
    this.monoTrailing,
    super.key,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// Small tabular text such as a date ("18 DIC").
  final String? monoTrailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(child: Text(title, style: theme.textTheme.titleMedium)),
        if (monoTrailing != null)
          Text(
            monoTrailing!,
            style: ObraMono.small.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        if (actionLabel != null && onAction != null)
          InkWell(
            onTap: onAction,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
              child: Align(
                alignment: Alignment.centerRight,
                child: Text(
                  actionLabel!,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
