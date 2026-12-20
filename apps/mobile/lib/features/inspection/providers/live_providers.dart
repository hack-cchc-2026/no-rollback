import 'dart:async';
import 'dart:ui' show Rect;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obravision_mobile/app/repository_providers.dart';
import 'package:obravision_mobile/core/config/app_config.dart';
import 'package:obravision_mobile/core/streaming/live_video_source.dart';
import 'package:obravision_mobile/core/streaming/mjpeg_video_source.dart';
import 'package:obravision_mobile/core/streaming/simulated_video_source.dart';
import 'package:obravision_mobile/core/streaming/unavailable_video_source.dart';
import 'package:obravision_mobile/core/utils/clock.dart';
import 'package:obravision_mobile/features/incidents/data/incident_repository.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';
import 'package:obravision_mobile/features/incidents/providers/incident_providers.dart';
import 'package:obravision_mobile/features/inspection/data/inspection_repository.dart';
import 'package:obravision_mobile/features/inspection/models/camera_source.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';
import 'package:obravision_mobile/features/inspection/models/live_detection.dart';
import 'package:obravision_mobile/features/inspection/providers/inspection_providers.dart';
import 'package:obravision_mobile/features/reports/providers/report_providers.dart';
import 'package:obravision_mobile/features/settings/providers/settings_providers.dart';

/// The inspection that is active or paused, if any.
final activeInspectionProvider = FutureProvider<Inspection?>(
  (ref) => ref.watch(inspectionRepositoryProvider).findActive(),
);

/// With the real backend the active session brings its own video URL. Then
/// the preference set in Settings, then the build-time `STREAM_URL`.
final streamUrlProvider = FutureProvider<String?>((ref) async {
  final preferences = await ref.watch(preferencesProvider.future);
  final active = await ref.watch(activeInspectionProvider.future);
  return active?.streamUrl ??
      preferences.streamUrl ??
      ref.watch(appConfigProvider).streamUrl;
});

/// Without a configured URL the app falls back to the simulated source.
final liveVideoSourceProvider = FutureProvider.autoDispose<LiveVideoSource>((
  ref,
) async {
  final url = await ref.watch(streamUrlProvider.future);
  final uri = url == null ? null : Uri.tryParse(url);
  final noUrl = uri == null || !uri.hasScheme;
  final LiveVideoSource source = !noUrl
      ? MjpegVideoSource(uri)
      : ref.watch(appConfigProvider).isMock
      ? SimulatedVideoSource()
      : UnavailableVideoSource();
  ref.onDispose(() => unawaited(source.dispose()));
  return source;
});

const _simulatedFrames = [
  [
    DetectionBox(
      rect: Rect.fromLTWH(0.12, 0.25, 0.22, 0.55),
      label: 'Casco y chaleco',
      isViolation: false,
    ),
    DetectionBox(
      rect: Rect.fromLTWH(0.55, 0.3, 0.2, 0.5),
      label: 'Posible falta de chaleco',
      isViolation: true,
    ),
  ],
  [
    DetectionBox(
      rect: Rect.fromLTWH(0.18, 0.28, 0.24, 0.52),
      label: 'Casco y chaleco',
      isViolation: false,
    ),
  ],
];

/// Detections and counters, kept apart from the video so a change here never
/// repaints it. Simulated until the worker exposes an event channel.
final liveDetectionsProvider = StreamProvider.autoDispose<LiveDetections>((
  ref,
) async* {
  final url = await ref.watch(streamUrlProvider.future);
  // The inspection may have ended while the address was being read.
  if (!ref.mounted) return;
  if (url != null || !ref.watch(appConfigProvider).isMock) {
    yield LiveDetections.unavailable;
    return;
  }
  LiveDetections frame(int index) => LiveDetections(
    boxes: _simulatedFrames[index % _simulatedFrames.length],
    simulated: true,
  );
  yield frame(0);
  // The periodic stream's timer is cancelled with the subscription.
  yield* Stream.periodic(
    const Duration(milliseconds: 1800),
    (count) => frame(count + 1),
  );
});

/// One value per second for the elapsed-time label.
final secondTickProvider = StreamProvider.autoDispose<DateTime>((ref) {
  final now = ref.watch(clockProvider);
  return Stream.periodic(const Duration(seconds: 1), (_) => now());
});

final inspectionIncidentsProvider =
    Provider.family<AsyncValue<List<Incident>>, String>(
      (ref, inspectionId) => ref
          .watch(incidentsProvider)
          .whenData(
            (all) => [
              for (final i in all)
                if (i.inspectionId == inspectionId) i,
            ],
          ),
    );

class InspectionActions {
  InspectionActions(this._ref);

  final Ref _ref;

  InspectionRepository get _repo => _ref.read(inspectionRepositoryProvider);

  void _refresh([String? id]) {
    _ref
      ..invalidate(activeInspectionProvider)
      ..invalidate(inspectionsProvider);
    if (id != null) _ref.invalidate(inspectionProvider(id));
  }

  Future<Inspection> create(NewInspection draft) async {
    final inspection = await _repo.create(draft);
    _refresh();
    return inspection;
  }

  Future<void> pause(String id) async {
    await _repo.pause(id);
    _refresh(id);
  }

  Future<void> resume(String id) async {
    await _repo.resume(id);
    _refresh(id);
  }

  Future<void> changeSource(String id, CameraSource source) async {
    await _repo.changeSource(id, source);
    _refresh(id);
  }

  /// Closes the inspection. With the real backend the report waits until the
  /// supervisor has reviewed every incident; the simulated one prepares its
  /// draft right away.
  Future<void> finish(String id) async {
    await _repo.finish(id);
    if (_ref.read(appConfigProvider).isMock) {
      await _ref.read(reportActionsProvider).generateDraft(id);
    }
    _refresh(id);
  }

  Future<Incident> addManualIncident(NewIncident draft) async {
    final incident = await _ref.read(incidentRepositoryProvider).add(draft);
    _ref.invalidate(incidentsProvider);
    return incident;
  }
}

final inspectionActionsProvider = Provider<InspectionActions>(
  InspectionActions.new,
);
