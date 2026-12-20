import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/theme/app_typography.dart';

/// Previous / next control with the period label in the middle.
class PeriodStepper extends StatelessWidget {
  const PeriodStepper({
    required this.label,
    required this.onPrevious,
    required this.onNext,
    super.key,
  });

  final String label;
  final VoidCallback onPrevious;

  /// Null disables the button (there is nothing after the latest period).
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      children: [
        IconButton(
          tooltip: 'Período anterior',
          onPressed: onPrevious,
          icon: const Icon(LucideIcons.chevronLeft),
        ),
        Expanded(
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: ObraMono.medium.copyWith(color: muted),
          ),
        ),
        IconButton(
          tooltip: 'Período siguiente',
          onPressed: onNext,
          icon: const Icon(LucideIcons.chevronRight),
        ),
        const SizedBox(width: AppSpacing.xs),
      ],
    );
  }
}
