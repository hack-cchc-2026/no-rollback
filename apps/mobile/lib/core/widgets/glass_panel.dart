import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/theme/obra_colors.dart';

/// Translucent blurred surface. Only for floating camera controls, the bottom
/// bar, status indicators and contextual sheets; never for long text, forms,
/// reports or critical alerts.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(AppRadius.card)),
    this.padding = EdgeInsets.zero,
    this.blur = 12,
    this.fill,
    super.key,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry padding;
  final double blur;
  final Color? fill;

  @override
  Widget build(BuildContext context) {
    final colors = context.obraColors;
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: fill ?? colors.glassFill,
            borderRadius: borderRadius,
            border: Border.all(color: colors.glassBorder),
          ),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}
