/// Where the server is with turning the audio into text.
enum TranscriptionStatus {
  /// Typed note, or nothing to transcribe.
  none,
  pending,
  running,
  done,
  failed;

  bool get inProgress => this == pending || this == running;
}

class Observation {
  const Observation({
    required this.id,
    required this.inspectionId,
    required this.text,
    required this.createdAt,
    this.audioPath,
    this.audioDuration,
    this.transcriptSimulated = false,
    this.transcription = TranscriptionStatus.none,
    this.transcriptionError,
    this.evidenceIds = const [],
  });

  factory Observation.fromJson(Map<String, dynamic> json) => Observation(
    id: json['id'] as String,
    inspectionId: json['inspectionId'] as String,
    text: json['text'] as String,
    createdAt: DateTime.parse(json['createdAt'] as String),
    audioPath: json['audioPath'] as String?,
    audioDuration: json['audioDurationMs'] == null
        ? null
        : Duration(milliseconds: json['audioDurationMs'] as int),
    transcriptSimulated: json['transcriptSimulated'] as bool? ?? false,
    transcription: TranscriptionStatus.values.byName(
      json['transcription'] as String? ?? 'none',
    ),
    transcriptionError: json['transcriptionError'] as String?,
    evidenceIds: (json['evidenceIds'] as List<dynamic>? ?? const [])
        .cast<String>(),
  );

  final String id;
  final String inspectionId;
  final String text;
  final DateTime createdAt;

  /// Path relative to the app documents directory; null for typed notes.
  final String? audioPath;
  final Duration? audioDuration;

  /// True while the text is a placeholder transcript, not real speech-to-text.
  final bool transcriptSimulated;

  /// Server-side transcription. While it is in progress [text] is empty.
  final TranscriptionStatus transcription;
  final String? transcriptionError;
  final List<String> evidenceIds;

  Observation copyWith({String? text}) => Observation(
    id: id,
    inspectionId: inspectionId,
    text: text ?? this.text,
    createdAt: createdAt,
    audioPath: audioPath,
    audioDuration: audioDuration,
    transcriptSimulated: text == null ? transcriptSimulated : false,
    transcription: transcription,
    transcriptionError: transcriptionError,
    evidenceIds: evidenceIds,
  );

  /// Shows [placeholder] as the text without claiming it is a real
  /// transcript; used only while the server is still transcribing.
  Observation withPlaceholder(String placeholder) => Observation(
    id: id,
    inspectionId: inspectionId,
    text: placeholder,
    createdAt: createdAt,
    audioPath: audioPath,
    audioDuration: audioDuration,
    transcriptSimulated: true,
    transcription: transcription,
    transcriptionError: transcriptionError,
    evidenceIds: evidenceIds,
  );

  Observation asPending() => Observation(
    id: id,
    inspectionId: inspectionId,
    text: text,
    createdAt: createdAt,
    audioPath: audioPath,
    audioDuration: audioDuration,
    transcription: TranscriptionStatus.pending,
    evidenceIds: evidenceIds,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'inspectionId': inspectionId,
    'text': text,
    'createdAt': createdAt.toIso8601String(),
    'audioPath': audioPath,
    'audioDurationMs': audioDuration?.inMilliseconds,
    'transcriptSimulated': transcriptSimulated,
    'transcription': transcription.name,
    'transcriptionError': transcriptionError,
    'evidenceIds': evidenceIds,
  };
}
