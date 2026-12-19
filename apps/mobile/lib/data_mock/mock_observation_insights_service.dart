import 'package:obravision_mobile/features/recordings/data/observation_insights_service.dart';
import 'package:obravision_mobile/features/recordings/models/observation_insights.dart';

/// Reads a transcript with simple Spanish rules so the flow can be shown
/// before the backend exists. It is deterministic and always `simulated`.
class RuleBasedInsightsService implements ObservationInsightsService {
  const RuleBasedInsightsService();

  static const _numbers = {
    'un': 1,
    'uno': 1,
    'una': 1,
    'dos': 2,
    'tres': 3,
    'cuatro': 4,
    'cinco': 5,
    'seis': 6,
    'siete': 7,
    'ocho': 8,
    'nueve': 9,
    'diez': 10,
  };

  static final _missing = RegExp(
    r'(\d+|un|uno|una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez)\b'
    r'[^.;]*?\bsin (chaleco|casco)',
    caseSensitive: false,
  );
  static final _place = RegExp(
    r'\b(nivel \d+|sector [a-z]\b)',
    caseSensitive: false,
  );
  static final _lead = RegExp(
    r'^(como nota adicional|además|ademas|también|tambien),?\s*',
    caseSensitive: false,
  );

  @override
  Future<ObservationInsights> analyze(
    String transcript, {
    Duration? audioLength,
  }) async {
    final text = transcript.trim();
    if (text.isEmpty) return const ObservationInsights.empty();
    final sentences = [
      for (final m in RegExp(r'[^.!?]+[.!?]?').allMatches(text))
        if (m.group(0)!.trim().isNotEmpty) m,
    ];
    final found = <ExtractedObservation>[];
    var needsVest = false;
    var needsHelmet = false;
    for (final sentence in sentences) {
      final raw = sentence.group(0)!.trim();
      final at = audioLength == null
          ? Duration.zero
          : Duration(
              milliseconds:
                  (audioLength.inMilliseconds * sentence.start / text.length)
                      .round(),
            );
      final hits = _missing.allMatches(raw).toList();
      final place = _place.firstMatch(raw)?.group(1);
      for (var i = 0; i < hits.length; i++) {
        final hit = hits[i];
        // The place belongs to the clause of this finding, up to the next.
        final end = i + 1 < hits.length ? hits[i + 1].start : raw.length;
        final where = _place
            .firstMatch(raw.substring(hit.start, end))
            ?.group(1);
        final count = _count(hit.group(1)!);
        final vest = hit.group(2)!.toLowerCase() == 'chaleco';
        found.add(
          ExtractedObservation(
            kind: vest ? SpokenKind.vest : SpokenKind.helmet,
            summary: '$count sin ${vest ? 'chaleco' : 'casco'}',
            count: count,
            location: where == null ? null : _capitalize(where),
            fragment: raw,
            at: at,
          ),
        );
        if (vest) {
          needsVest = true;
        } else {
          needsHelmet = true;
        }
      }
      if (hits.isEmpty) {
        final note = _capitalize(raw.replaceFirst(_lead, ''))
            .replaceFirst(RegExp(r'[.!?]+$'), '');
        if (note.length > 3) {
          found.add(
            ExtractedObservation(
              kind: SpokenKind.other,
              summary: note,
              fragment: raw,
              at: at,
              location: place == null ? null : _capitalize(place),
            ),
          );
        }
      }
    }
    return ObservationInsights(
      observations: found,
      simulated: true,
      actions: [
        if (needsVest)
          const SuggestedAction(
            text: 'Entregar chalecos reflectantes en la garita de acopio.',
            kind: SpokenKind.vest,
          ),
        if (needsHelmet)
          const SuggestedAction(
            text: 'Verificar el uso de casco al ingreso del sector.',
            kind: SpokenKind.helmet,
          ),
        for (final o in found)
          if (o.kind == SpokenKind.other)
            SuggestedAction(text: '${o.summary}.', kind: SpokenKind.other),
      ],
    );
  }

  int _count(String word) =>
      int.tryParse(word) ?? _numbers[word.toLowerCase()] ?? 1;

  String _capitalize(String value) =>
      value.isEmpty ? value : value[0].toUpperCase() + value.substring(1);
}
