/// The two kinds of PPE the MVP detects. Never grouped by person.
enum PpeKind {
  helmet('HELMET', 'POSSIBLE_MISSING_HELMET', 'Casco'),
  vest('VEST', 'POSSIBLE_MISSING_VEST', 'Chaleco');

  const PpeKind(this.apiCode, this.incidentCode, this.label);

  /// Value of the `ppe` query parameter.
  final String apiCode;

  /// Value of `type` in an incident and key of the summary totals.
  final String incidentCode;

  final String label;

  static PpeKind fromIncidentCode(String code) {
    for (final kind in values) {
      if (kind.incidentCode == code) return kind;
    }
    throw FormatException('Unknown incident type: $code');
  }
}

/// Possible incidents counted per kind of PPE.
class PpeCounts {
  const PpeCounts({this.helmet = 0, this.vest = 0});

  /// `{"helmet": 1, "vest": 2}`, as in the hour, sector and day buckets.
  factory PpeCounts.fromJson(Map<String, dynamic> json) => PpeCounts(
    helmet: json['helmet'] as int? ?? 0,
    vest: json['vest'] as int? ?? 0,
  );

  /// `{"POSSIBLE_MISSING_HELMET": 1, ...}`, as in the period totals.
  factory PpeCounts.fromIncidentTotals(Map<String, dynamic> json) => PpeCounts(
    helmet: json[PpeKind.helmet.incidentCode] as int? ?? 0,
    vest: json[PpeKind.vest.incidentCode] as int? ?? 0,
  );

  final int helmet;
  final int vest;

  int get total => helmet + vest;

  int of(PpeKind kind) => switch (kind) {
    PpeKind.helmet => helmet,
    PpeKind.vest => vest,
  };

  @override
  bool operator ==(Object other) =>
      other is PpeCounts && other.helmet == helmet && other.vest == vest;

  @override
  int get hashCode => Object.hash(helmet, vest);
}
