import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/repository_providers.dart';
import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/theme/obra_colors.dart';
import 'package:obravision_mobile/core/widgets/async_value_view.dart';
import 'package:obravision_mobile/core/widgets/metric_card.dart';
import 'package:obravision_mobile/core/widgets/obra_button.dart';
import 'package:obravision_mobile/core/widgets/obra_card.dart';
import 'package:obravision_mobile/core/widgets/obra_dialogs.dart';
import 'package:obravision_mobile/core/widgets/obra_header.dart';
import 'package:obravision_mobile/core/widgets/section_header.dart';
import 'package:obravision_mobile/core/widgets/skeleton.dart';
import 'package:obravision_mobile/features/settings/models/supervisor.dart';
import 'package:obravision_mobile/features/settings/providers/profile_providers.dart';
import 'package:obravision_mobile/features/settings/providers/settings_providers.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final supervisor = ref.watch(supervisorProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Perfil del supervisor')),
      body: SafeArea(
        top: false,
        child: AsyncValueView<Supervisor>(
          value: supervisor,
          loading: const Padding(
            padding: EdgeInsets.all(AppSpacing.pageMargin),
            child: SkeletonCard(),
          ),
          onRetry: () => ref.invalidate(supervisorProvider),
          data: (value) => _ProfileBody(supervisor: value),
        ),
      ),
    );
  }
}

class _ProfileBody extends ConsumerWidget {
  const _ProfileBody({required this.supervisor});

  final Supervisor supervisor;

  Future<void> _reset(BuildContext context, WidgetRef ref) async {
    final confirmed = await showObraConfirmDialog(
      context,
      title: 'Restablecer datos simulados',
      message:
          'Se borran las inspecciones, incidencias e informes creados o '
          'modificados y se vuelve a los datos de ejemplo. Tus preferencias '
          'se conservan.',
      confirmLabel: 'Restablecer',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(settingsActionsProvider).resetDemoData();
      messenger.showSnackBar(
        const SnackBar(content: Text('Datos simulados restablecidos')),
      );
    } on AppFailure catch (failure) {
      messenger.showSnackBar(SnackBar(content: Text(failure.message)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final colors = context.obraColors;
    final project = ref.watch(activeProjectProvider).asData?.value;
    final stats = ref.watch(monthStatsProvider).asData?.value;
    final canReset = ref.watch(demoDataServiceProvider) != null;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageMargin,
        AppSpacing.md,
        AppSpacing.pageMargin,
        AppSpacing.xl,
      ),
      children: [
        Center(child: ObraAvatar(initials: supervisor.initials, size: 88)),
        const SizedBox(height: AppSpacing.md),
        Text(
          supervisor.name,
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall,
        ),
        Text(
          supervisor.role,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(color: muted),
        ),
        if (project != null)
          Text(
            '${project.name} — ${project.location}',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          ),
        const SizedBox(height: AppSpacing.lg),
        const SectionHeader(title: 'Estadísticas del mes'),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: MetricCard(
                label: 'Inspecciones',
                value: '${stats?.inspections ?? '–'}',
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: MetricCard(
                label: 'Hallazgos',
                value: '${stats?.findings ?? '–'}',
                valueColor: colors.warning,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: MetricCard(
                label: 'Resueltos',
                value: '${stats?.resolved ?? '–'}',
                valueColor: colors.safe,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        const SectionHeader(title: 'Información y cuenta'),
        const SizedBox(height: AppSpacing.sm),
        ObraCard(
          child: Column(
            children: [
              _InfoRow(label: 'Correo', value: supervisor.email),
              _InfoRow(label: 'Credencial obra', value: supervisor.credential),
              _InfoRow(label: 'Idioma', value: supervisor.language),
              _InfoRow(
                label: 'Respaldo automático',
                value: supervisor.autoBackup ? 'Activo' : 'Inactivo',
              ),
            ],
          ),
        ),
        if (canReset) ...[
          const SizedBox(height: AppSpacing.lg),
          ObraButton.danger(
            label: 'Restablecer datos simulados',
            icon: LucideIcons.rotateCcw,
            onPressed: () => _reset(context, ref),
          ),
        ],
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}
