import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/repository_providers.dart';
import 'package:obravision_mobile/core/config/app_config.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/widgets/async_value_view.dart';
import 'package:obravision_mobile/core/widgets/obra_button.dart';
import 'package:obravision_mobile/core/widgets/obra_card.dart';
import 'package:obravision_mobile/core/widgets/obra_dialogs.dart';
import 'package:obravision_mobile/core/widgets/obra_header.dart';
import 'package:obravision_mobile/core/widgets/section_header.dart';
import 'package:obravision_mobile/core/widgets/skeleton.dart';
import 'package:obravision_mobile/features/inspection/models/camera_source.dart';
import 'package:obravision_mobile/features/settings/models/app_preferences.dart';
import 'package:obravision_mobile/features/settings/providers/settings_providers.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preferences = ref.watch(preferencesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Configuración')),
      body: AsyncValueView<AppPreferences>(
        value: preferences,
        loading: const Padding(
          padding: EdgeInsets.all(AppSpacing.pageMargin),
          child: SkeletonCard(),
        ),
        onRetry: () => ref.invalidate(preferencesProvider),
        data: (value) => _SettingsList(preferences: value),
      ),
    );
  }
}

class _SettingsList extends ConsumerWidget {
  const _SettingsList({required this.preferences});

  final AppPreferences preferences;

  Future<void> _save(
    BuildContext context,
    WidgetRef ref,
    AppPreferences Function(AppPreferences current) change,
  ) async {
    try {
      await ref.read(settingsActionsProvider).update(change);
    } on AppFailure catch (failure) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(failure.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final supervisor = ref.watch(supervisorProvider).asData?.value;
    final project = ref.watch(activeProjectProvider).asData?.value;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.pageMargin,
        AppSpacing.sm,
        AppSpacing.pageMargin,
        AppSpacing.bottomBarSpace(context),
      ),
      children: [
        if (supervisor != null)
          ObraCard(
            onTap: () => context.push(AppRoutes.profile),
            child: Row(
              children: [
                ObraAvatar(initials: supervisor.initials),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(supervisor.name, style: theme.textTheme.titleMedium),
                      Text(
                        supervisor.role,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: muted,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(LucideIcons.chevronRight, size: 18, color: muted),
              ],
            ),
          ),
        const SizedBox(height: AppSpacing.lg),
        const SectionHeader(title: 'Proyecto activo'),
        const SizedBox(height: AppSpacing.sm),
        ObraCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      project?.name ?? 'Sin proyecto',
                      style: theme.textTheme.titleMedium,
                    ),
                    if (project != null)
                      Text(
                        project.location,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: muted,
                        ),
                      ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => _pickProject(context, ref, project?.id),
                child: const Text('Cambiar'),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        const SectionHeader(title: 'Apariencia'),
        const SizedBox(height: AppSpacing.sm),
        ObraCard(
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Tema de interfaz',
                  style: theme.textTheme.bodyLarge,
                ),
              ),
              SegmentedButton<ThemePreference>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: ThemePreference.dark,
                    label: Text('Oscuro'),
                  ),
                  ButtonSegment(
                    value: ThemePreference.light,
                    label: Text('Claro'),
                  ),
                ],
                selected: {preferences.theme},
                onSelectionChanged: (value) =>
                    _save(context, ref, (p) => p.copyWith(theme: value.first)),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        const SectionHeader(title: 'Cámara y asistente'),
        const SizedBox(height: AppSpacing.sm),
        ObraCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Fuente predeterminada', style: theme.textTheme.bodyLarge),
              const SizedBox(height: AppSpacing.sm),
              SegmentedButton<CameraSource>(
                showSelectedIcon: false,
                segments: [
                  for (final source in CameraSource.values)
                    ButtonSegment(value: source, label: Text(source.label)),
                ],
                selected: {preferences.defaultSource},
                onSelectionChanged: (value) => _save(
                  context,
                  ref,
                  (p) => p.copyWith(defaultSource: value.first),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              _SwitchRow(
                title: 'Superposición de detección',
                subtitle: 'Muestra los recuadros sobre el video en vivo.',
                value: preferences.detectionOverlay,
                onChanged: (v) =>
                    _save(context, ref, (p) => p.copyWith(detectionOverlay: v)),
              ),
              _SwitchRow(
                title: 'Transcripción automática',
                subtitle: ref.watch(appConfigProvider).isMock
                    ? 'Simulada: el MVP no transcribe audio real.'
                    : 'El servidor transcribe el audio al terminar la inspección.',
                value: preferences.autoTranscription,
                onChanged: (v) => _save(
                  context,
                  ref,
                  (p) => p.copyWith(autoTranscription: v),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        const SectionHeader(title: 'Alertas y dispositivos'),
        const SizedBox(height: AppSpacing.sm),
        ObraCard(
          child: Column(
            children: [
              _SwitchRow(
                title: 'Alertas críticas inmediatas',
                subtitle: 'Solo dentro de la app; sin notificaciones push.',
                value: preferences.criticalAlerts,
                onChanged: (v) =>
                    _save(context, ref, (p) => p.copyWith(criticalAlerts: v)),
              ),
              _SwitchRow(
                title: 'Sincronización sin conexión',
                subtitle: 'Preferencia guardada; aún no hay sincronización.',
                value: preferences.offlineSync,
                onChanged: (v) =>
                    _save(context, ref, (p) => p.copyWith(offlineSync: v)),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        // The kit has no endpoint: its devices are only shown when simulated.
        if (ref.watch(appConfigProvider).isMock) ...[
          ObraCard(
            onTap: () => context.push(AppRoutes.devices),
            child: Row(
              children: [
                const Icon(LucideIcons.cpu),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    'Gestionar dispositivos y ESP32',
                    style: theme.textTheme.bodyLarge,
                  ),
                ),
                Icon(LucideIcons.chevronRight, size: 18, color: muted),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        // Only the real backend has a server to point at.
        if (!ref.watch(appConfigProvider).isMock) ...[
          ObraCard(
            onTap: () => _editServerUrl(context, ref),
            child: Row(
              children: [
                const Icon(LucideIcons.server),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Dirección del servidor',
                        style: theme.textTheme.bodyLarge,
                      ),
                      Text(
                        ref.watch(apiBaseUrlProvider),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: muted,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(LucideIcons.chevronRight, size: 18, color: muted),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        ObraCard(
          onTap: () => _editStreamUrl(context, ref),
          child: Row(
            children: [
              const Icon(LucideIcons.video),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('URL del video', style: theme.textTheme.bodyLarge),
                    Text(
                      preferences.streamUrl ?? 'Sin configurar',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                  ],
                ),
              ),
              Icon(LucideIcons.chevronRight, size: 18, color: muted),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _pickProject(
    BuildContext context,
    WidgetRef ref,
    String? currentId,
  ) async {
    final projects = await ref.read(projectsProvider.future);
    if (!context.mounted) return;
    final chosen = await showObraBottomSheet<String>(
      context,
      title: 'Proyecto activo',
      builder: (sheet) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final project in projects)
            ListTile(
              title: Text(project.name),
              subtitle: Text(project.location),
              trailing: project.id == currentId
                  ? const Icon(LucideIcons.check)
                  : null,
              onTap: () => Navigator.of(sheet).pop(project.id),
            ),
        ],
      ),
    );
    if (chosen == null || chosen == currentId || !context.mounted) return;
    await _save(context, ref, (p) => p.copyWith(activeProjectId: chosen));
  }

  Future<void> _editServerUrl(BuildContext context, WidgetRef ref) async {
    final changed = await showObraBottomSheet<bool>(
      context,
      title: 'Dirección del servidor',
      builder: (sheet) => _ServerUrlForm(
        initial: preferences.serverUrl,
        fallback: ref.read(appConfigProvider).apiBaseUrl,
      ),
    );
    if (changed != true || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Dirección del servidor actualizada')),
    );
  }

  Future<void> _editStreamUrl(BuildContext context, WidgetRef ref) async {
    final result = await showObraBottomSheet<String>(
      context,
      title: 'URL del video',
      builder: (sheet) => _StreamUrlForm(initial: preferences.streamUrl),
    );
    if (result == null || !context.mounted) return;
    await _save(
      context,
      ref,
      (p) => result.isEmpty
          ? p.copyWith(clearStreamUrl: true)
          : p.copyWith(streamUrl: result),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: Text(subtitle),
      value: value,
      onChanged: onChanged,
    );
  }
}

class _StreamUrlForm extends StatefulWidget {
  const _StreamUrlForm({required this.initial});

  final String? initial;

  @override
  State<_StreamUrlForm> createState() => _StreamUrlFormState();
}

class _StreamUrlFormState extends State<_StreamUrlForm> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    final uri = Uri.tryParse(text);
    final valid =
        text.isEmpty ||
        (uri != null &&
            (uri.scheme == 'http' || uri.scheme == 'https') &&
            uri.host.isNotEmpty);
    if (!valid) {
      setState(() => _error = 'Ingresa una dirección http:// o https://');
      return;
    }
    Navigator.of(context).pop(text);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Dirección del video procesado del Vision Worker. '
          'Déjala vacía para usar la predeterminada.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          controller: _controller,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration: InputDecoration(
            labelText: 'URL',
            hintText: 'http://192.168.4.20:8001/streams/…/processed',
            errorText: _error,
          ),
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: AppSpacing.md),
        ObraButton.primary(label: 'Guardar', onPressed: _submit),
      ],
    );
  }
}

/// Checks the new address before saving it. An address that does not answer
/// is only kept when the person confirms it with a second press, because the
/// server is often not reachable yet right after switching networks.
class _ServerUrlForm extends ConsumerStatefulWidget {
  const _ServerUrlForm({required this.initial, required this.fallback});

  final String? initial;
  final String fallback;

  @override
  ConsumerState<_ServerUrlForm> createState() => _ServerUrlFormState();
}

class _ServerUrlFormState extends ConsumerState<_ServerUrlForm> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );
  String? _error;
  bool _checking = false;
  bool _keepUnreachable = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final text = _controller.text.trim().replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.tryParse(text);
    final valid =
        text.isEmpty ||
        (uri != null &&
            (uri.scheme == 'http' || uri.scheme == 'https') &&
            uri.host.isNotEmpty);
    if (!valid) {
      setState(() => _error = 'Ingresa una dirección http:// o https://');
      return;
    }
    if (text == (widget.initial ?? '')) {
      Navigator.of(context).pop(false);
      return;
    }
    setState(() {
      _checking = true;
      _error = null;
    });
    final server = ref.read(serverActionsProvider);
    if (await server.hasActiveInspection()) {
      _stop('Finaliza la inspección en curso antes de cambiar de servidor.');
      return;
    }
    if (text.isNotEmpty && !_keepUnreachable && !await server.responds(text)) {
      _keepUnreachable = true;
      _stop(
        'Ese servidor no responde. Revisa la dirección y que el teléfono '
        'esté en su red. Pulsa Guardar otra vez para usarla igual.',
      );
      return;
    }
    await server.change(text.isEmpty ? null : text);
    if (mounted) Navigator.of(context).pop(true);
  }

  void _stop(String message) {
    if (!mounted) return;
    setState(() {
      _checking = false;
      _error = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Dirección de la API de ObraVision. Cámbiala cuando el servidor '
          'esté en otra red. Déjala vacía para usar ${widget.fallback}.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          controller: _controller,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration: InputDecoration(
            labelText: 'Dirección',
            hintText: 'http://192.168.1.97:8000',
            errorText: _error,
            errorMaxLines: 4,
          ),
          onChanged: (_) => _keepUnreachable = false,
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: AppSpacing.md),
        ObraButton.primary(
          label: 'Guardar',
          loading: _checking,
          onPressed: _checking ? null : _submit,
        ),
      ],
    );
  }
}
