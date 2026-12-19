import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';

/// Example observations offered before the first message.
const assistantExamples = [
  'Falta baranda en el nivel 4',
  'Operario sin casco cerca del acopio',
  'Andamio sin arriostramiento en Sector B',
  'Cables sueltos en la zona de paso',
];

/// Intro of the assistant while the conversation is empty. Picking an example
/// only fills the text box: the person edits and sends it.
class AssistantEmptyState extends StatelessWidget {
  const AssistantEmptyState({required this.onPick, super.key});

  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xl, bottom: AppSpacing.xl),
      child: Column(
        children: [
          Icon(LucideIcons.sparkles, size: 40, color: scheme.primary),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Cuéntale al agente lo que ves',
            style: theme.textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Dicta o escribe lo que ves en terreno. El agente propone '
            'hallazgos y acciones; nada se crea hasta que lo confirmes.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Prueba con un ejemplo',
              style: theme.textTheme.labelLarge?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: AppSpacing.sm,
              // Each chip already keeps a 48 dp touch target around it.
              runSpacing: 0,
              children: [
                for (final example in assistantExamples)
                  ActionChip(
                    label: Text(example),
                    onPressed: () => onPick(example),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'También puedes usar el micrófono o adjuntar una foto.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
