import 'package:obravision_mobile/features/inspection/models/camera_source.dart';
import 'package:obravision_mobile/features/inspection/models/corrective_action.dart';
import 'package:obravision_mobile/features/inspection/models/evidence.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';
import 'package:obravision_mobile/features/inspection/models/observation.dart';
import 'package:obravision_mobile/core/errors/app_failure.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';

class NewInspection {
  const NewInspection({
    required this.name,
    required this.projectId,
    required this.sector,
    required this.source,
    this.level,
    this.retryOf,
  });

  final String name;
  final String projectId;
  final String sector;
  final String? level;
  final CameraSource source;

  /// Id of an inspection the server already created but could not start. The
  /// camera is started again on it instead of creating another inspection.
  final String? retryOf;
}

/// The server created the inspection but could not start it, for instance
/// because the helmet camera did not answer. The inspection can be started
/// again with the same [inspectionId], on this or another camera.
class StartFailure extends AppFailure {
  const StartFailure(
    super.message, {
    required this.inspectionId,
    required this.source,
  }) : super(kind: FailureKind.server);

  final String inspectionId;
  final CameraSource source;
}

abstract interface class InspectionRepository {
  /// Newest first.
  Future<List<Inspection>> list();
  Future<Inspection?> get(String id);

  /// The inspection that is active or paused, if any. Only one may exist.
  Future<Inspection?> findActive();

  /// Fails with `AppFailure` when another inspection is already in progress.
  Future<Inspection> create(NewInspection draft);
  Future<Inspection> pause(String id);
  Future<Inspection> resume(String id);
  Future<Inspection> finish(String id);
  Future<Inspection> changeSource(String id, CameraSource source);

  Future<List<Observation>> observations(String inspectionId);
  Future<Observation> addObservation({
    required String inspectionId,
    required String text,
    String? audioPath,
    Duration? audioDuration,
    bool transcriptSimulated = false,
  });
  Future<Observation> editObservation(String id, String text);

  /// Asks the server to transcribe again after a failed attempt.
  Future<Observation> retryTranscription(String id);

  Future<List<Evidence>> evidence(String inspectionId);
  Future<Evidence> addEvidence({
    required String inspectionId,
    required EvidenceKind kind,
    required String path,
    String? incidentId,
    bool unprotectedFaces = false,
  });

  Future<List<CorrectiveAction>> actions(String inspectionId);
  Future<CorrectiveAction> addAction({
    required String inspectionId,
    required String title,
    required String responsible,
    required IncidentSeverity severity,
    String? incidentId,
    DateTime? dueAt,
    bool confirmed = false,
  });
  Future<CorrectiveAction> confirmAction(String id);
  Future<CorrectiveAction> setActionCompleted(String id, {required bool value});
}
