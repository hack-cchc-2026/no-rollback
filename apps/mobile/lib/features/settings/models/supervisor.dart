class Supervisor {
  const Supervisor({
    required this.id,
    required this.name,
    required this.role,
    required this.email,
    required this.credential,
    this.language = 'Español (Chile)',
    this.autoBackup = true,
  });

  factory Supervisor.fromJson(Map<String, dynamic> json) => Supervisor(
    id: json['id'] as String,
    name: json['name'] as String,
    role: json['role'] as String,
    email: json['email'] as String,
    credential: json['credential'] as String,
    language: json['language'] as String? ?? 'Español (Chile)',
    autoBackup: json['autoBackup'] as bool? ?? true,
  );

  final String id;
  final String name;
  final String role;
  final String email;
  final String credential;
  final String language;
  final bool autoBackup;

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'role': role,
    'email': email,
    'credential': credential,
    'language': language,
    'autoBackup': autoBackup,
  };
}
