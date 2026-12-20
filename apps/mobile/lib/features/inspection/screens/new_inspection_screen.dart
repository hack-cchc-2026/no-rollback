import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/repository_providers.dart';
import 'package:obravision_mobile/app/routes.dart';
import 'package:obravision_mobile/core/config/app_config.dart';
import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/widgets/async_value_view.dart';
import 'package:obravision_mobile/core/widgets/obra_button.dart';
import 'package:obravision_mobile/core/widgets/obra_card.dart';
import 'package:obravision_mobile/core/widgets/skeleton.dart';
import 'package:obravision_mobile/features/inspection/data/inspection_repository.dart';
import 'package:obravision_mobile/features/inspection/models/camera_source.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';
import 'package:obravision_mobile/features/inspection/providers/live_providers.dart';
import 'package:obravision_mobile/features/settings/models/app_preferences.dart';
import 'package:obravision_mobile/features/settings/models/project.dart';
import 'package:obravision_mobile/features/settings/providers/settings_providers.dart';

class NewInspectionScreen extends ConsumerWidget {
  const NewInspectionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(activeInspectionProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Nueva inspección')),
      body: AsyncValueView<Inspection?>(
        value: active,
        loading: const Padding(
          padding: EdgeInsets.all(AppSpacing.pageMargin),
          child: SkeletonCard(),
        ),
        onRetry: () => ref.invalidate(activeInspectionProvider),
        data: (inspection) =>
            inspection == null ? const _FormLoader() : _InProgress(inspection),
      ),
    );
  }
}

class _InProgress extends StatelessWidget {
  const _InProgress(this.inspection);

  final Inspection inspection;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.pageMargin),
      children: [
        ObraCard(
          elevated: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Ya hay una inspección en curso',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                '${inspection.name} · ${inspection.location}. Finalízala '
                'antes de iniciar otra.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              ObraButton.primary(
                label: 'Continuar inspección',
                icon: LucideIcons.play,
                onPressed: () => context.push(AppRoutes.liveInspection),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FormLoader extends ConsumerWidget {
  const _FormLoader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projects = ref.watch(projectsProvider);
    final active = ref.watch(activeProjectProvider);
    final preferences = ref.watch(preferencesProvider);
    for (final source in [projects, active, preferences]) {
      if (source.hasError) {
        return AsyncValueView<Object?>(
          value: AsyncError(source.error!, source.stackTrace!),
          data: (_) => const SizedBox.shrink(),
          onRetry: () {
            ref
              ..invalidate(projectsProvider)
              ..invalidate(activeProjectProvider)
              ..invalidate(preferencesProvider);
          },
        );
      }
    }
    if (!projects.hasValue || !active.hasValue || !preferences.hasValue) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.pageMargin),
        child: SkeletonCard(),
      );
    }
    return _InspectionForm(
      projects: projects.requireValue,
      initialProject: active.requireValue,
      preferences: preferences.requireValue,
    );
  }
}

class _InspectionForm extends ConsumerStatefulWidget {
  const _InspectionForm({
    required this.projects,
    required this.initialProject,
    required this.preferences,
  });

  final List<Project> projects;
  final Project initialProject;
  final AppPreferences preferences;

  @override
  ConsumerState<_InspectionForm> createState() => _InspectionFormState();
}

class _InspectionFormState extends ConsumerState<_InspectionForm> {
  final _formKey = GlobalKey<FormState>();
  late Project _project = widget.initialProject;
  late final TextEditingController _name = TextEditingController(
    text: 'Recorrido ${widget.initialProject.sector}',
  );
  late final TextEditingController _sector = TextEditingController(
    text: widget.initialProject.sector,
  );
  late final TextEditingController _level = TextEditingController(
    text: widget.initialProject.level,
  );
  late CameraSource _source = widget.preferences.defaultSource;
  bool _creating = false;
  String? _error;

  /// The server created the inspection but could not start it. The next
  /// attempt starts that same one, on whichever camera is chosen then.
  StartFailure? _startFailure;
  String? _failedProjectId;
  String? _failedSector;

  @override
  void dispose() {
    _name.dispose();
    _sector.dispose();
    _level.dispose();
    super.dispose();
  }

  void _selectProject(Project project) {
    setState(() {
      _project = project;
      _sector.text = project.sector;
      _level.text = project.level ?? '';
    });
  }

  /// The inspection to start again, unless the form no longer describes it.
  String? _retryOf(String sector) {
    final failure = _startFailure;
    final same = _failedProjectId == _project.id && _failedSector == sector;
    return failure != null && same ? failure.inspectionId : null;
  }

  Future<void> _submit({CameraSource? source}) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      if (source != null) _source = source;
      _creating = true;
      _error = null;
    });
    var created = false;
    try {
      final level = _level.text.trim();
      final sector = _sector.text.trim();
      await ref
          .read(inspectionActionsProvider)
          .create(
            NewInspection(
              name: _name.text.trim(),
              projectId: _project.id,
              sector: sector,
              level: level.isEmpty ? null : level,
              source: _source,
              retryOf: _retryOf(sector),
            ),
          );
      _startFailure = null;
      created = true;
    } on StartFailure catch (failure) {
      _failedProjectId = _project.id;
      _failedSector = _sector.text.trim();
      if (mounted) {
        setState(() {
          _startFailure = failure;
          _error = failure.message;
        });
      }
    } on AppFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _creating = false);
    }
    // Not awaited: the live view is replaced by the report when the
    // inspection ends, so that call would never return and the button would
    // stay blocked.
    if (created && mounted) unawaited(context.push(AppRoutes.liveInspection));
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Este dato es obligatorio' : null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isMock = ref.watch(appConfigProvider).isMock;
    final serverHost = Uri.tryParse(ref.watch(apiBaseUrlProvider))?.host ?? '';
    return Form(
      key: _formKey,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.pageMargin,
          AppSpacing.sm,
          AppSpacing.pageMargin,
          AppSpacing.bottomBarSpace(context),
        ),
        children: [
          Text(
            'Define dónde vas a inspeccionar. Podrás pausar y finalizar la '
            'sesión desde la vista en vivo.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Nombre'),
            validator: _required,
          ),
          const SizedBox(height: AppSpacing.md),
          if (widget.projects.length > 1)
            DropdownButtonFormField<String>(
              initialValue: _project.id,
              decoration: const InputDecoration(labelText: 'Proyecto'),
              items: [
                for (final p in widget.projects)
                  DropdownMenuItem(value: p.id, child: Text(p.name)),
              ],
              onChanged: (id) {
                if (id != null) {
                  _selectProject(widget.projects.firstWhere((p) => p.id == id));
                }
              },
            )
          else
            InputDecorator(
              decoration: const InputDecoration(labelText: 'Proyecto'),
              child: Text(_project.name),
            ),
          const SizedBox(height: AppSpacing.md),
          TextFormField(
            controller: _sector,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Sector'),
            validator: _required,
          ),
          const SizedBox(height: AppSpacing.md),
          TextFormField(
            controller: _level,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Nivel (opcional)'),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text('Fuente de cámara', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          SegmentedButton<CameraSource>(
            showSelectedIcon: false,
            segments: [
              for (final source in CameraSource.values)
                ButtonSegment(value: source, label: Text(source.label)),
            ],
            selected: {_source},
            onSelectionChanged: (value) =>
                setState(() => _source = value.first),
          ),
          if (_source == CameraSource.phone && !isMock) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Abre http://$serverHost:8001/camera en Chrome del otro '
              'teléfono y toca "Iniciar cámara".',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              _error!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ],
          if (_startFailure?.source == CameraSource.helmet) ...[
            const SizedBox(height: AppSpacing.sm),
            ObraButton.secondary(
              label: 'Usar cámara del celular',
              icon: LucideIcons.smartphone,
              onPressed: _creating
                  ? null
                  : () => unawaited(_submit(source: CameraSource.phone)),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          ObraButton.primary(
            label: 'Iniciar inspección',
            icon: LucideIcons.play,
            loading: _creating,
            onPressed: _creating ? null : _submit,
          ),
        ],
      ),
    );
  }
}
