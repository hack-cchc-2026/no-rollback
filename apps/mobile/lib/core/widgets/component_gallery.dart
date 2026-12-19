import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/theme/obra_colors.dart';
import 'package:obravision_mobile/core/widgets/audio_waveform.dart';
import 'package:obravision_mobile/core/widgets/glass_panel.dart';
import 'package:obravision_mobile/core/widgets/metric_card.dart';
import 'package:obravision_mobile/core/widgets/obra_button.dart';
import 'package:obravision_mobile/core/widgets/obra_card.dart';
import 'package:obravision_mobile/core/widgets/obra_dialogs.dart';
import 'package:obravision_mobile/core/widgets/obra_header.dart';
import 'package:obravision_mobile/core/widgets/section_header.dart';
import 'package:obravision_mobile/core/widgets/simulated_badge.dart';
import 'package:obravision_mobile/core/widgets/skeleton.dart';
import 'package:obravision_mobile/core/widgets/state_views.dart';
import 'package:obravision_mobile/core/widgets/status_chip.dart';

/// Debug-only catalog to review every component and state in one place.
class ComponentGallery extends StatefulWidget {
  const ComponentGallery({super.key});

  @override
  State<ComponentGallery> createState() => _ComponentGalleryState();
}

class _ComponentGalleryState extends State<ComponentGallery> {
  bool _recording = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.obraColors;
    return Scaffold(
      appBar: AppBar(title: const Text('Componentes')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.pageMargin),
        children: [
          const ObraHeader(avatar: ObraAvatar(initials: 'CM'), hasUnread: true),
          _group('Botones'),
          ObraButton.primary(
            label: 'Iniciar inspección',
            icon: LucideIcons.video,
            onPressed: () {},
          ),
          const SizedBox(height: AppSpacing.sm),
          ObraButton.secondary(
            label: 'Probar conexión',
            icon: LucideIcons.wifi,
            onPressed: () {},
          ),
          const SizedBox(height: AppSpacing.sm),
          ObraButton.danger(label: 'Desvincular', onPressed: () {}),
          const SizedBox(height: AppSpacing.sm),
          const ObraButton.primary(label: 'Deshabilitado', onPressed: null),
          const SizedBox(height: AppSpacing.sm),
          ObraButton.primary(
            label: 'Cargando',
            loading: true,
            onPressed: () {},
          ),
          _group('Chips'),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              const StatusChip(
                label: 'Crítico',
                tone: StatusTone.danger,
                filled: true,
                icon: LucideIcons.shieldAlert,
              ),
              const StatusChip(
                label: 'Advertencia',
                tone: StatusTone.warning,
                filled: true,
                icon: LucideIcons.triangleAlert,
              ),
              const StatusChip(label: 'Resuelta', tone: StatusTone.safe),
              const StatusChip(label: 'En progreso', tone: StatusTone.info),
              const StatusChip(label: 'Pendiente', tone: StatusTone.neutral),
              const SimulatedBadge(),
            ],
          ),
          _group('Tarjetas'),
          const Row(
            children: [
              Expanded(
                child: MetricCard(label: 'Inspecciones', value: '4'),
              ),
              SizedBox(width: AppSpacing.sm),
              Expanded(
                child: MetricCard(label: 'Detectadas', value: '7'),
              ),
              SizedBox(width: AppSpacing.sm),
              Expanded(
                child: MetricCard(label: 'Resueltas', value: '5'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          ObraCard(onTap: () {}, child: const Text('Tarjeta interactiva')),
          const SizedBox(height: AppSpacing.md),
          ObraCard(
            elevated: true,
            borderColor: Theme.of(context).colorScheme.primary
                .withValues(alpha: 0.4),
            child: const Text('Tarjeta de acción'),
          ),
          const SizedBox(height: AppSpacing.md),
          SectionHeader(
            title: 'Incidencias recientes',
            actionLabel: 'Ver todas',
            onAction: () {},
          ),
          _group('Cristal'),
          Stack(
            children: [
              Container(
                height: 96,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  gradient: LinearGradient(
                    colors: [colors.warning, colors.danger, colors.info],
                  ),
                ),
              ),
              const Positioned.fill(
                child: Padding(
                  padding: EdgeInsets.all(AppSpacing.md),
                  child: GlassPanel(
                    padding: EdgeInsets.all(AppSpacing.md),
                    child: Center(child: Text('Inspección activa · 00:14:32')),
                  ),
                ),
              ),
            ],
          ),
          _group('Onda de audio'),
          AudioWaveform(active: _recording),
          ObraButton.secondary(
            label: _recording ? 'Detener' : 'Simular grabación',
            icon: LucideIcons.mic,
            onPressed: () => setState(() => _recording = !_recording),
          ),
          _group('Hojas y diálogos'),
          ObraButton.secondary(
            label: 'Abrir hoja inferior',
            onPressed: () => showObraBottomSheet<void>(
              context,
              title: 'Detalle de incidencia',
              builder: (_) => const Text('Contenido de la hoja'),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          ObraButton.secondary(
            label: 'Abrir confirmación',
            onPressed: () => showObraConfirmDialog(
              context,
              title: 'Finalizar inspección',
              message: 'Se generará el borrador del informe.',
              confirmLabel: 'Finalizar',
            ),
          ),
          _group('Estados'),
          const OfflineBanner(),
          const SizedBox(height: AppSpacing.md),
          const SizedBox(
            height: 280,
            child: EmptyState(
              title: 'Sin incidencias',
              message: 'No hay hallazgos en esta inspección.',
            ),
          ),
          SizedBox(
            height: 280,
            child: ErrorState(message: 'Intenta de nuevo.', onRetry: () {}),
          ),
          SizedBox(height: 280, child: OfflineState(onRetry: () {})),
          const SkeletonList(count: 2),
        ],
      ),
    );
  }

  Widget _group(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xl, bottom: AppSpacing.md),
      child: Text(title, style: Theme.of(context).textTheme.titleMedium),
    );
  }
}
