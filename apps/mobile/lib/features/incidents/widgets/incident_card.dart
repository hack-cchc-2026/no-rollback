import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/utils/formatters.dart';
import 'package:obravision_mobile/core/widgets/obra_card.dart';
import 'package:obravision_mobile/core/widgets/status_chip.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';

StatusTone severityTone(Incident incident) {
  if (incident.isResolved) return StatusTone.safe;
  return switch (incident.severity) {
    IncidentSeverity.critical => StatusTone.danger,
    IncidentSeverity.warning => StatusTone.warning,
  };
}

String severityLabel(IncidentSeverity severity) => switch (severity) {
  IncidentSeverity.critical => 'Crítica',
  IncidentSeverity.warning => 'Advertencia',
};

String statusLabel(IncidentStatus status) => switch (status) {
  IncidentStatus.pending => 'Pendiente',
  IncidentStatus.inProgress => 'En curso',
  IncidentStatus.resolved => 'Resuelta',
};

class IncidentCard extends StatelessWidget {
  const IncidentCard({
    required this.incident,
    required this.now,
    required this.onTap,
    super.key,
  });

  final Incident incident;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Semantics(
      button: true,
      label:
          '${incident.title}, ${severityLabel(incident.severity)}, '
          '${statusLabel(incident.status)}',
      child: ObraCard(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                StatusChip(
                  label: severityLabel(incident.severity),
                  tone: severityTone(incident),
                  icon: incident.severity == IncidentSeverity.critical
                      ? LucideIcons.octagonAlert
                      : LucideIcons.triangleAlert,
                ),
                StatusChip(
                  label: statusLabel(incident.status),
                  tone: incident.isResolved
                      ? StatusTone.safe
                      : StatusTone.neutral,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(incident.title, style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                Icon(LucideIcons.mapPin, size: 14, color: muted),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    incident.location,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(color: muted),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  formatMoment(incident.detectedAt, now),
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
