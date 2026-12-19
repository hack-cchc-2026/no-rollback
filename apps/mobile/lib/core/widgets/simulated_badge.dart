import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/widgets/status_chip.dart';

/// Marks content that comes from mock data or a simulated source so it is
/// never mistaken for real backend output.
class SimulatedBadge extends StatelessWidget {
  const SimulatedBadge({this.label = 'Simulado', super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    return StatusChip(
      label: label,
      tone: StatusTone.info,
      icon: LucideIcons.flaskConical,
    );
  }
}
