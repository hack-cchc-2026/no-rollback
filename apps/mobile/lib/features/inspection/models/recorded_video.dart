import 'package:obravision_mobile/features/inspection/models/evidence.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';

/// The video the server recorded, with faces covered. Only exists once the
/// inspection has finished.
Evidence? recordedVideoOf(Inspection inspection) {
  final url = inspection.videoUrl;
  if (url == null) return null;
  return Evidence(
    id: 'VID-${inspection.id}',
    inspectionId: inspection.id,
    kind: EvidenceKind.video,
    storage: EvidenceStorage.network,
    path: url,
    capturedAt: inspection.startedAt,
  );
}

/// How long before an incident the video starts, to see what led to it.
const incidentLeadIn = Duration(seconds: 3);

/// Where to start the video for an incident that began [startedMs] into the
/// inspection: three seconds earlier, never before the start.
Duration videoStartFor(int startedMs) {
  final start = Duration(milliseconds: startedMs) - incidentLeadIn;
  return start.isNegative ? Duration.zero : start;
}
