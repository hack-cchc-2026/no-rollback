import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/widgets/obra_button.dart';
import 'package:obravision_mobile/core/widgets/obra_card.dart';
import 'package:obravision_mobile/core/widgets/section_header.dart';
import 'package:obravision_mobile/core/widgets/simulated_badge.dart';
import 'package:obravision_mobile/core/widgets/status_chip.dart';
import 'package:obravision_mobile/features/analytics/models/ppe_kind.dart';
import 'package:obravision_mobile/features/analytics/widgets/report_parts.dart';
import 'package:obravision_mobile/features/recommendations/models/recommendation.dart';
import 'package:obravision_mobile/features/recommendations/providers/recommendation_providers.dart';
import 'package:obravision_mobile/features/recommendations/screens/recommendation_detail_screen.dart';

/// Recommendations of one day, as cards that open their detail.
class DayRecommendations extends ConsumerWidget {
  const DayRecommendations({required this.date, super.key});

  final DateTime date;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref
        .watch(
          recommendationsProvider((
            scope: RecommendationScope.day,
            periodStart: date,
          )),
        )
        .asData
        ?.value;
    if (list == null || list.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Recomendaciones IA'),
        const SizedBox(height: AppSpacing.sm),
        for (final r in list) ...[
          RecommendationCard(rec: r),
          const SizedBox(height: AppSpacing.sm),
        ],
      ],
    );
  }
}

class RecommendationCard extends StatelessWidget {
  const RecommendationCard({required this.rec, super.key});

  final Recommendation rec;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final kind = rec.ppe;
    final scope = kind == null ? 'EPP' : '${kind.label}s';
    return ObraCard(
      onTap: () => context.push(AppRoutes.recommendationOf(rec.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    StatusChip(
                      label: '$scope · ${rec.priority.label}',
                      tone: kind == PpeKind.helmet
                          ? StatusTone.info
                          : StatusTone.warning,
                    ),
                    if (rec.status != RecommendationStatus.pending)
                      StatusChip(
                        label: rec.status.label,
                        tone: statusTone(rec.status),
                      ),
                  ],
                ),
              ),
              MonoCaption('${rec.sources.length} fuentes'),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            rec.text,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Text(
                'Ver fuentes y validar',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Icon(
                LucideIcons.chevronRight,
                size: 16,
                color: theme.colorScheme.primary,
              ),
              const Spacer(),
              if (rec.simulated) const SimulatedBadge(),
            ],
          ),
        ],
      ),
    );
  }
}

/// Preventive plan of a week, with the button that validates it.
class WeeklyPlan extends ConsumerWidget {
  const WeeklyPlan({required this.weekStart, super.key});

  final DateTime weekStart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref
        .watch(
          recommendationsProvider((
            scope: RecommendationScope.week,
            periodStart: weekStart,
          )),
        )
        .asData
        ?.value
        .firstOrNull;
    if (plan == null) return const SizedBox.shrink();
    final approved = plan.status == RecommendationStatus.validated;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Plan preventivo semanal IA'),
        const SizedBox(height: AppSpacing.sm),
        RecommendationCard(rec: plan),
        const SizedBox(height: AppSpacing.sm),
        if (plan.status != RecommendationStatus.discarded)
          ObraButton.primary(
            label: approved ? 'Plan semanal aprobado' : 'Aprobar plan semanal',
            icon: LucideIcons.circleCheck,
            onPressed: approved
                ? null
                : () => updateRecommendation(
                    ref,
                    plan.id,
                    status: RecommendationStatus.validated,
                  ),
          ),
      ],
    );
  }
}
