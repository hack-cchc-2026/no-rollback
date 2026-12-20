import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/app/native_providers.dart';
import 'package:obravision_mobile/app/repository_providers.dart';
import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/core/native/camera_gateway.dart';
import 'package:obravision_mobile/core/native/permission_flow.dart';
import 'package:obravision_mobile/core/native/permission_service.dart';
import 'package:obravision_mobile/core/theme/app_dimens.dart';
import 'package:obravision_mobile/core/utils/clock.dart';
import 'package:obravision_mobile/core/utils/formatters.dart';
import 'package:obravision_mobile/core/widgets/async_value_view.dart';
import 'package:obravision_mobile/core/widgets/obra_button.dart';
import 'package:obravision_mobile/core/widgets/obra_dialogs.dart';
import 'package:obravision_mobile/core/widgets/skeleton.dart';
import 'package:obravision_mobile/core/widgets/state_views.dart';
import 'package:obravision_mobile/core/widgets/status_chip.dart';
import 'package:obravision_mobile/features/inspection/models/evidence.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';
import 'package:obravision_mobile/features/inspection/providers/inspection_providers.dart';
import 'package:obravision_mobile/features/inspection/providers/live_providers.dart';

enum _CaptureMode { photo, video }

/// Photo and video evidence with the phone camera. Pops with the ids of the
/// evidence saved during the visit.
class CaptureScreen extends ConsumerWidget {
  const CaptureScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(activeInspectionProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Evidencia')),
      body: SafeArea(
        top: false,
        child: AsyncValueView<Inspection?>(
          value: active,
          loading: const Padding(
            padding: EdgeInsets.all(AppSpacing.pageMargin),
            child: SkeletonCard(),
          ),
          onRetry: () => ref.invalidate(activeInspectionProvider),
          data: (inspection) => inspection == null
              ? const EmptyState(
                  title: 'No hay una inspección en curso',
                  message: 'La evidencia se guarda dentro de una inspección.',
                )
              : _CaptureBody(inspection: inspection),
        ),
      ),
    );
  }
}

class _CaptureBody extends ConsumerStatefulWidget {
  const _CaptureBody({required this.inspection});

  final Inspection inspection;

  @override
  ConsumerState<_CaptureBody> createState() => _CaptureBodyState();
}

class _CaptureBodyState extends ConsumerState<_CaptureBody>
    with WidgetsBindingObserver {
  CameraSession? _session;
  _CaptureMode _mode = _CaptureMode.photo;
  bool _opening = false;
  bool _busy = false;
  bool _denied = false;
  bool _silentVideo = false;
  String? _error;
  String? _message;
  final _saved = <String>[];
  Timer? _recordingTimer;
  Duration _recorded = Duration.zero;

  bool get _recording => _session?.isRecordingVideo ?? false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _recordingTimer?.cancel();
    final session = _session;
    _session = null;
    if (session != null) unawaited(_closeSession(session));
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_session == null && !_opening && !_denied) unawaited(_open());
    } else {
      unawaited(_release());
    }
  }

  /// Saves a recording in progress, then frees the camera.
  Future<void> _release() async {
    if (_recording) await _stopVideo();
    final session = _session;
    if (session == null) return;
    _session = null;
    if (mounted) setState(() {});
    await _closeSession(session);
  }

  Future<void> _closeSession(CameraSession session) async {
    try {
      await session.dispose();
    } on Object {
      // The camera is gone either way.
    }
  }

  Future<void> _open({bool? withAudio}) async {
    if (_opening || !mounted) return;
    setState(() {
      _opening = true;
      _error = null;
    });
    try {
      if (!await ensurePermission(context, ref, AppPermission.camera)) {
        if (mounted) setState(() => _denied = true);
        return;
      }
      final audio =
          withAudio ??
          (_mode == _CaptureMode.video &&
              await ref
                      .read(permissionServiceProvider)
                      .status(AppPermission.microphone) ==
                  PermissionResult.granted);
      final session = await ref
          .read(cameraGatewayProvider)
          .open(withAudio: audio);
      if (!mounted) {
        await _closeSession(session);
        return;
      }
      setState(() {
        _session = session;
        _denied = false;
        _silentVideo = _mode == _CaptureMode.video && !audio;
      });
    } on AppFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _selectMode(_CaptureMode mode) async {
    if (_recording || mode == _mode) return;
    setState(() => _mode = mode);
    if (mode == _CaptureMode.video) {
      // Sound is optional: ask once and continue without it if refused.
      final permissions = ref.read(permissionServiceProvider);
      var mic = await permissions.status(AppPermission.microphone);
      if (mic == PermissionResult.denied) {
        mic = await permissions.request(AppPermission.microphone);
      }
      final session = _session;
      _session = null;
      if (session != null) await _closeSession(session);
      await _open(withAudio: mic == PermissionResult.granted);
    } else if (_silentVideo || _session != null) {
      final session = _session;
      _session = null;
      if (session != null) await _closeSession(session);
      await _open(withAudio: false);
    }
  }

  String _stamp() => ref
      .read(clockProvider)()
      .toIso8601String()
      .replaceAll(RegExp('[^0-9]'), '');

  Future<void> _saveEvidence(
    EvidenceKind kind,
    String tempPath, {
    bool unprotectedFaces = false,
  }) async {
    final id = widget.inspection.id;
    final name = kind == EvidenceKind.photo
        ? 'foto-${_stamp()}.jpg'
        : 'video-${_stamp()}.mp4';
    final path = await ref.read(mediaStorageProvider).adopt(id, tempPath, name);
    final evidence = await ref
        .read(inspectionRepositoryProvider)
        .addEvidence(
          inspectionId: id,
          kind: kind,
          path: path,
          unprotectedFaces: unprotectedFaces,
        );
    _saved.add(evidence.id);
    ref.invalidate(inspectionEvidenceProvider(id));
  }

  /// Shown inline: a snack bar would cover the capture buttons.
  void _toast(String message) {
    if (mounted) setState(() => _message = message);
  }

  Future<void> _takePhoto() async {
    final session = _session;
    if (session == null || _busy) return;
    setState(() => _busy = true);
    try {
      final temp = await session.takePicture();
      await _saveEvidence(EvidenceKind.photo, temp);
      _toast('Foto guardada');
    } on AppFailure catch (failure) {
      _toast(failure.message);
    } on Object {
      _toast('No se pudo guardar la foto');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startVideo() async {
    final session = _session;
    if (session == null || _busy) return;
    final consent = await showObraConfirmDialog(
      context,
      title: 'Grabar video de evidencia',
      message:
          'Avisa a las personas que puedan aparecer. El video se guarda solo '
          'en este teléfono, queda marcado "Sin protección de rostros" y no '
          'se usa en informes.',
      confirmLabel: 'Grabar',
    );
    if (!consent || !mounted) return;
    setState(() => _busy = true);
    try {
      await session.startVideoRecording();
      _recorded = Duration.zero;
      _recordingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _recorded += const Duration(seconds: 1));
      });
    } on Object {
      _toast('No se pudo iniciar la grabación');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stopVideo() async {
    final session = _session;
    if (session == null || !session.isRecordingVideo) return;
    _recordingTimer?.cancel();
    if (mounted) setState(() => _busy = true);
    try {
      final temp = await session.stopVideoRecording();
      await _saveEvidence(EvidenceKind.video, temp, unprotectedFaces: true);
      _toast('Video guardado en este teléfono');
    } on Object {
      _toast('No se pudo guardar el video');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final session = _session;

    Widget stage;
    if (_denied) {
      stage = ErrorState(
        message: 'Sin permiso de cámara no se puede capturar evidencia.',
        onRetry: _open,
      );
    } else if (_error != null) {
      stage = ErrorState(message: _error, onRetry: _open);
    } else if (session == null) {
      stage = const Center(child: CircularProgressIndicator());
    } else {
      stage = ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: Colors.black, child: session.buildPreview()),
            if (_recording)
              Positioned(
                top: AppSpacing.sm,
                left: AppSpacing.sm,
                child: StatusChip(
                  label: 'REC ${formatClock(_recorded)}',
                  tone: StatusTone.danger,
                  icon: LucideIcons.circle,
                  filled: true,
                ),
              ),
            if (_mode == _CaptureMode.video)
              Positioned(
                bottom: AppSpacing.sm,
                left: AppSpacing.sm,
                child: StatusChip(
                  label: _silentVideo
                      ? 'Sin protección de rostros · sin audio'
                      : 'Sin protección de rostros',
                  tone: StatusTone.warning,
                ),
              ),
          ],
        ),
      );
    }

    return PopScope<List<String>>(
      canPop: !_recording,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageMargin,
          AppSpacing.sm,
          AppSpacing.pageMargin,
          AppSpacing.pageMargin,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<_CaptureMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: _CaptureMode.photo,
                  label: Text('Foto'),
                  icon: Icon(LucideIcons.camera),
                ),
                ButtonSegment(
                  value: _CaptureMode.video,
                  label: Text('Video'),
                  icon: Icon(LucideIcons.video),
                ),
              ],
              selected: {_mode},
              onSelectionChanged: _recording
                  ? null
                  : (value) => unawaited(_selectMode(value.first)),
            ),
            const SizedBox(height: AppSpacing.md),
            Expanded(child: stage),
            const SizedBox(height: AppSpacing.md),
            Text(
              _saved.isEmpty
                  ? 'Aún no hay evidencia en esta visita.'
                  : '${_saved.length} guardada${_saved.length == 1 ? '' : 's'} '
                        'en esta visita.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (_message != null)
              Text(
                _message!,
                key: const Key('capture-message'),
                textAlign: TextAlign.center,
                style: theme.textTheme.labelMedium,
              ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: ObraButton.secondary(
                    label: 'Listo',
                    icon: LucideIcons.check,
                    onPressed: _recording || _busy
                        ? null
                        : () => context.pop(List<String>.of(_saved)),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: _mode == _CaptureMode.photo
                      ? ObraButton.primary(
                          label: 'Tomar foto',
                          icon: LucideIcons.camera,
                          onPressed: session == null || _busy
                              ? null
                              : _takePhoto,
                        )
                      : _recording
                      ? ObraButton.danger(
                          label: 'Detener',
                          icon: LucideIcons.square,
                          onPressed: _busy ? null : _stopVideo,
                        )
                      : ObraButton.primary(
                          label: 'Grabar',
                          icon: LucideIcons.circle,
                          onPressed: session == null || _busy
                              ? null
                              : _startVideo,
                        ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
