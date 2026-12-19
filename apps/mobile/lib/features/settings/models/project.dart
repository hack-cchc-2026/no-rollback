class Project {
  const Project({
    required this.id,
    required this.name,
    required this.sector,
    this.level,
  });

  factory Project.fromJson(Map<String, dynamic> json) => Project(
    id: json['id'] as String,
    name: json['name'] as String,
    sector: json['sector'] as String,
    level: json['level'] as String?,
  );

  final String id;
  final String name;
  final String sector;
  final String? level;

  String get location => level == null ? sector : '$sector · $level';

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'sector': sector,
    'level': level,
  };
}
