import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/widgets/obra_button.dart';

/// Brand header used on the tab screens: wordmark, notifications and avatar.
class ObraHeader extends StatelessWidget {
  const ObraHeader({
    this.onNotifications,
    this.hasUnread = false,
    this.avatar,
    super.key,
  });

  final VoidCallback? onNotifications;
  final bool hasUnread;
  final Widget? avatar;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Text(
          'obravision',
          style: theme.textTheme.titleMedium?.copyWith(letterSpacing: -0.2),
        ),
        const SizedBox(width: AppSpacing.xs),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: theme.colorScheme.primary,
              shape: BoxShape.circle,
            ),
            child: const SizedBox(width: 8, height: 8),
          ),
        ),
        const Spacer(),
        ObraIconButton(
          icon: LucideIcons.bell,
          label: 'Notificaciones de obra',
          onPressed: onNotifications,
          showBadge: hasUnread,
        ),
        if (avatar != null) ...[const SizedBox(width: AppSpacing.sm), avatar!],
      ],
    );
  }
}

/// Square avatar with initials fallback.
class ObraAvatar extends StatelessWidget {
  const ObraAvatar({
    required this.initials,
    this.image,
    this.onTap,
    this.size = AppSpacing.touchTarget,
    super.key,
  });

  final String initials;
  final ImageProvider? image;
  final VoidCallback? onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: onTap != null,
      label: 'Perfil del supervisor',
      child: ExcludeSemantics(
        child: SizedBox(
          width: size,
          height: size,
          child: Material(
            color: scheme.surfaceContainerHigh,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.button),
              side: BorderSide(color: scheme.outline),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: image != null
                  ? Image(image: image!, fit: BoxFit.cover)
                  : Center(
                      child: Text(
                        initials,
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
