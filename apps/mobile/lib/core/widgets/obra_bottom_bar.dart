import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';

class ObraNavItem {
  const ObraNavItem({required this.label, required this.icon});

  final String label;
  final IconData icon;
}

/// Five-item bottom bar. The [prominentIndex] item is the primary action and
/// is always drawn in the accent color.
class ObraBottomBar extends StatelessWidget {
  const ObraBottomBar({
    required this.items,
    required this.currentIndex,
    required this.onSelected,
    required this.prominentIndex,
    super.key,
  });

  final List<ObraNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onSelected;
  final int prominentIndex;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surfaceContainer.withValues(alpha: 0.9),
            border: Border(top: BorderSide(color: scheme.outline)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              child: ConstrainedBox(
                // Grows with large system fonts instead of clipping the labels.
                constraints: const BoxConstraints(minHeight: 64),
                child: Row(
                  children: [
                    for (var i = 0; i < items.length; i++)
                      Expanded(
                        child: _BarItem(
                          item: items[i],
                          selected: i == currentIndex,
                          prominent: i == prominentIndex,
                          onTap: () => onSelected(i),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BarItem extends StatelessWidget {
  const _BarItem({
    required this.item,
    required this.selected,
    required this.prominent,
    required this.onTap,
  });

  final ObraNavItem item;
  final bool selected;
  final bool prominent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = (selected || prominent)
        ? scheme.primary
        : scheme.onSurfaceVariant;

    final Widget icon = prominent
        ? DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.primary,
              borderRadius: BorderRadius.circular(AppRadius.button),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x66000000),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: SizedBox(
              width: 48,
              height: 40,
              child: Icon(item.icon, size: 20, color: scheme.onPrimary),
            ),
          )
        : Icon(item.icon, size: 20, color: color);

    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.button),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSpacing.touchTarget),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              icon,
              const SizedBox(height: AppSpacing.xs),
              ExcludeSemantics(
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
