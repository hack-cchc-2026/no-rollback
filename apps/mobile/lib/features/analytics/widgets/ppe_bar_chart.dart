import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/theme/app_typography.dart';
import 'package:obravision_mobile/core/theme/obra_colors.dart';
import 'package:obravision_mobile/features/analytics/models/ppe_kind.dart';

/// Helmet is blue (info) and vest is yellow (primary), everywhere.
extension PpeKindColor on PpeKind {
  Color color(BuildContext context) => switch (this) {
    PpeKind.helmet => context.obraColors.info,
    PpeKind.vest => Theme.of(context).colorScheme.primary,
  };
}

class PpeBarGroup {
  const PpeBarGroup({required this.label, required this.counts});

  final String label;
  final PpeCounts counts;
}

/// Two bars per group (helmet and vest). Groups without cases keep a short
/// stub so the axis stays readable. Tapping a group reports its index.
class PpeBarChart extends StatelessWidget {
  const PpeBarChart({
    required this.groups,
    this.selectedIndex,
    this.onSelected,
    this.barAreaHeight = 80,
    super.key,
  });

  final List<PpeBarGroup> groups;
  final int? selectedIndex;
  final ValueChanged<int>? onSelected;
  final double barAreaHeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final peak = groups.fold<int>(
      0,
      (max, g) =>
          [max, g.counts.helmet, g.counts.vest].reduce((a, b) => a > b ? a : b),
    );
    return Row(
      children: [
        for (var i = 0; i < groups.length; i++)
          Expanded(
            child: Semantics(
              button: onSelected != null,
              selected: i == selectedIndex,
              label:
                  '${groups[i].label}: ${groups[i].counts.helmet} sin casco, '
                  '${groups[i].counts.vest} sin chaleco',
              child: InkWell(
                onTap: onSelected == null ? null : () => onSelected!(i),
                child: ExcludeSemantics(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        height: barAreaHeight,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            _Bar(
                              kind: PpeKind.helmet,
                              count: groups[i].counts.helmet,
                              peak: peak,
                              maxHeight: barAreaHeight,
                            ),
                            const SizedBox(width: 2),
                            _Bar(
                              kind: PpeKind.vest,
                              count: groups[i].counts.vest,
                              peak: peak,
                              maxHeight: barAreaHeight,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        groups[i].label,
                        maxLines: 1,
                        style: ObraMono.small.copyWith(
                          color: i == selectedIndex
                              ? theme.colorScheme.onSurface
                              : theme.colorScheme.onSurfaceVariant,
                          fontWeight: i == selectedIndex
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.kind,
    required this.count,
    required this.peak,
    required this.maxHeight,
  });

  final PpeKind kind;
  final int count;
  final int peak;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    const stub = 4.0;
    final height = count == 0 || peak == 0
        ? stub
        : stub + (maxHeight - stub) * count / peak;
    return Container(
      width: 8,
      height: height,
      decoration: BoxDecoration(
        color: count == 0
            ? context.obraColors.surfaceElevated
            : kind.color(context),
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}

class PpeLegend extends StatelessWidget {
  const PpeLegend({super.key});

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final kind in PpeKind.values) ...[
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: kind.color(context),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Text(kind.label, style: style),
          if (kind != PpeKind.values.last) const SizedBox(width: AppSpacing.md),
        ],
      ],
    );
  }
}
