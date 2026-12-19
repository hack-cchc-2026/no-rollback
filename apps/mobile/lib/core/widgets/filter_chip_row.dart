import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';

/// Single-line filter chips that scroll sideways instead of wrapping, so a
/// lone chip never ends up on its own line on narrow screens or large fonts.
class FilterChipRow<T> extends StatelessWidget {
  const FilterChipRow({
    required this.options,
    required this.selected,
    required this.labelOf,
    required this.onSelected,
    super.key,
  });

  final List<T> options;
  final T selected;
  final String Function(T option) labelOf;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          for (final option in options) ...[
            ChoiceChip(
              label: Text(labelOf(option)),
              selected: option == selected,
              onSelected: (_) => onSelected(option),
            ),
            if (option != options.last) const SizedBox(width: AppSpacing.sm),
          ],
        ],
      ),
    );
  }
}
