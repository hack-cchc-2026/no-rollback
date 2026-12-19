import 'package:obravision_mobile/features/inspection/models/inspection.dart';
import 'package:obravision_mobile/features/inspection/models/observation.dart';

/// A voice observation of an inspection: the audio plus its transcript.
class Recording {
  const Recording({required this.observation, required this.inspection});

  final Observation observation;
  final Inspection inspection;

  String get id => observation.id;
  String get audioPath => observation.audioPath!;
  String get transcript => observation.text;
  DateTime get at => observation.createdAt;
  bool get transcriptSimulated => observation.transcriptSimulated;
}
