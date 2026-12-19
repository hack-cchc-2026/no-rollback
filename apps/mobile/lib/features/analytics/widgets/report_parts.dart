import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/theme/app_typography.dart';
import 'package:obravision_mobile/core/widgets/async_value_view.dart';
import 'package:obravision_mobile/core/widgets/metric_card.dart';
import 'package:obravision_mobile/core/widgets/obra_card.dart';
import 'package:obravision_mobile/core/widgets/status_chip.dart';
import 'package:obravision_mobile/features/analytics/models/period_summary.dart';
import 'package:obravision_mobile/features/analytics/models/ppe_kind.dart';
import 'package:obravision_mobile/features/analytics/providers/analytics_providers.dart';
import 'package:obravision_mobile/features/analytics/widgets/ppe_bar_chart.dart';

/// Loads the summary of one period and lays its [children] out in a
/// pull-to-refresh list, leaving room for the bottom bar.
class SummaryListView extends ConsumerWidget {
  const SummaryListView({
    required this.period,
    required this.date,
    required this.children,
    super.key,
  });

  final SummaryPeriod period;
  final DateTime date;
  final List<Widget> Function(BuildContext context, PeriodSummary summary)
  children;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (period: period, date: date);
    return RefreshIndicator(
      onRefresh: () => ref.refresh(periodSummaryProvider(key).future),
      child: AsyncValueView(
        value: ref.watch(periodSummaryProvider(key)),
        onRetry: () => ref.invalidate(periodSummaryProvider(key)),
        data: (summary) => ListView(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.pageMargin,
            AppSpacing.md,
            AppSpacing.pageMargin,
            AppSpacing.bottomBarSpace(context),
          ),
          children: [
            for (final child in children(context, summary)) ...[
              child,
              const SizedBox(height: AppSpacing.lg),
            ],
          ],
        ),
      ),
    );
  }
}

/// Helmet and vest counters side by side, in their own colours.
class PpeCountCards extends StatelessWidget {
  const PpeCountCards({required this.counts, super.key});

  final PpeCounts counts;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: MetricCard(
              label: 'Falta de casco',
              value: '${counts.helmet}',
              valueColor: PpeKind.helmet.color(context),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: MetricCard(
              label: 'Falta de chaleco',
              value: '${counts.vest}',
              valueColor: PpeKind.vest.color(context),
            ),
          ),
        ],
      ),
    );
  }
}

class MetricPair extends StatelessWidget {
  const MetricPair({
    required this.leftLabel,
    required this.leftValue,
    required this.rightLabel,
    required this.rightValue,
    super.key,
  });

  final String leftLabel;
  final String leftValue;
  final String rightLabel;
  final String rightValue;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: MetricCard(label: leftLabel, value: leftValue),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: MetricCard(label: rightLabel, value: rightValue),
          ),
        ],
      ),
    );
  }
}

/// Card with a title, the helmet/vest legend and a chart.
class ChartCard extends StatelessWidget {
  const ChartCard({
    required this.title,
    required this.child,
    this.footer,
    super.key,
  });

  final String title;
  final Widget child;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ObraCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              Text(title, style: theme.textTheme.titleMedium),
              const PpeLegend(),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          child,
          if (footer != null) ...[
            const SizedBox(height: AppSpacing.md),
            Divider(height: 1, color: theme.colorScheme.outlineVariant),
            const SizedBox(height: AppSpacing.sm),
            footer!,
          ],
        ],
      ),
    );
  }
}

/// "+13%", "-36%" or "0%".
String percentLabel(double fraction) {
  final value = (fraction * 100).round();
  return value > 0 ? '+$value%' : '$value%';
}

/// More cases is worse (warning), fewer is better (safe).
StatusTone changeTone(double fraction) => switch (fraction) {
  > 0 => StatusTone.warning,
  < 0 => StatusTone.safe,
  _ => StatusTone.neutral,
};

class MonoCaption extends StatelessWidget {
  const MonoCaption(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: ObraMono.small.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );
}
