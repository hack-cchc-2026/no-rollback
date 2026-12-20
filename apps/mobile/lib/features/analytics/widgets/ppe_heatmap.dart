import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/theme/app_typography.dart';
import 'package:obravision_mobile/core/theme/obra_colors.dart';
import 'package:obravision_mobile/core/utils/formatters.dart';
import 'package:obravision_mobile/features/analytics/models/ppe_kind.dart';
import 'package:obravision_mobile/features/analytics/models/safety_patterns.dart';
import 'package:obravision_mobile/features/analytics/widgets/ppe_bar_chart.dart';

/// Cases at one weekday and hour, all sectors together.
class HeatSlot {
  const HeatSlot({
    required this.weekday,
    required this.hour,
    required this.cells,
  });

  final int weekday;
  final int hour;
  final List<HeatmapCell> cells;

  int get total => cells.fold(0, (sum, c) => sum + c.count);

  int of(PpeKind kind) =>
      cells.where((c) => c.kind == kind).fold(0, (sum, c) => sum + c.count);

  /// The kind with more cases; vest on a tie.
  PpeKind get dominant =>
      of(PpeKind.helmet) > of(PpeKind.vest) ? PpeKind.helmet : PpeKind.vest;
}

/// Hours (rows) by weekday (columns). Only hours that have cells are shown.
/// An empty square means no cases or no inspection: it is not a safe hour.
class PpeHeatmap extends StatelessWidget {
  const PpeHeatmap({
    required this.cells,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final List<HeatmapCell> cells;

  /// (weekday, hour) of the chosen square.
  final ({int weekday, int hour})? selected;
  final ValueChanged<({int weekday, int hour})> onSelected;

  static const _labelWidth = 32.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final slots = <(int, int), List<HeatmapCell>>{};
    for (final c in cells) {
      slots.putIfAbsent((c.weekday, c.hour), () => []).add(c);
    }
    final hours = {for (final c in cells) c.hour}.toList()..sort();
    final peak = slots.values.fold<int>(
      1,
      (max, l) => l.fold(0, (s, c) => s + c.count) > max
          ? l.fold(0, (s, c) => s + c.count)
          : max,
    );
    final muted = ObraMono.small.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    const letters = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];
    return Column(
      children: [
        Row(
          children: [
            const SizedBox(width: _labelWidth),
            for (final l in letters)
              Expanded(
                child: Center(child: Text(l, style: muted)),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        for (final hour in hours)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                SizedBox(
                  width: _labelWidth,
                  child: Text(
                    '${hour.toString().padLeft(2, '0')}h',
                    style: muted,
                  ),
                ),
                for (var d = 1; d <= 7; d++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: _Square(
                        slot: HeatSlot(
                          weekday: d,
                          hour: hour,
                          cells: slots[(d, hour)] ?? const [],
                        ),
                        peak: peak,
                        isSelected:
                            selected?.weekday == d && selected?.hour == hour,
                        onTap: () => onSelected((weekday: d, hour: hour)),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Square extends StatelessWidget {
  const _Square({
    required this.slot,
    required this.peak,
    required this.isSelected,
    required this.onTap,
  });

  final HeatSlot slot;
  final int peak;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final empty = slot.total == 0;
    final color = empty
        ? context.obraColors.surfaceElevated
        : slot.dominant
              .color(context)
              .withValues(alpha: 0.25 + 0.75 * slot.total / peak);
    return Semantics(
      button: true,
      selected: isSelected,
      label: '${slotLabel(slot.weekday, slot.hour)}: ${slot.total} casos',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: ExcludeSemantics(
          child: Container(
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(4),
              border: isSelected
                  ? Border.all(color: scheme.onSurface, width: 2)
                  : null,
            ),
            child: empty
                ? null
                : Text(
                    '${slot.total}',
                    style: ObraMono.small.copyWith(color: scheme.surface),
                  ),
          ),
        ),
      ),
    );
  }
}

const _weekdayNames = [
  'Lunes',
  'Martes',
  'Miércoles',
  'Jueves',
  'Viernes',
  'Sábado',
  'Domingo',
];

/// "Miércoles 14:00".
String slotLabel(int weekday, int hour) =>
    '${_weekdayNames[weekday - 1]} ${formatHourOfDay(hour.toDouble())}';

/// Text under the heatmap for the chosen square.
String slotReadout(HeatSlot slot) {
  final label = slotLabel(slot.weekday, slot.hour);
  if (slot.total == 0) {
    return '$label · sin casos registrados (puede que no se haya inspeccionado)';
  }
  final parts = [
    if (slot.of(PpeKind.vest) > 0) '${slot.of(PpeKind.vest)} sin chaleco',
    if (slot.of(PpeKind.helmet) > 0) '${slot.of(PpeKind.helmet)} sin casco',
  ];
  final bySector = <String, int>{};
  for (final c in slot.cells) {
    bySector[c.sector] = (bySector[c.sector] ?? 0) + c.count;
  }
  final top = bySector.entries.reduce((a, b) => b.value > a.value ? b : a);
  return '$label · ${parts.join(' · ')} · más en ${top.key}';
}
