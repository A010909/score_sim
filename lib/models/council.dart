class Council {
  final int? id;
  final String name;
  final String? logoPath;
  final int foundedYear;
  final DateTime createdAt;

  const Council({
    this.id,
    required this.name,
    this.logoPath,
    this.foundedYear = 2025,
    required this.createdAt,
  });

  Council copyWith({
    int? id,
    String? name,
    String? logoPath,
    bool clearLogo = false,
    int? foundedYear,
    DateTime? createdAt,
  }) {
    return Council(
      id: id ?? this.id,
      name: name ?? this.name,
      logoPath: clearLogo ? null : (logoPath ?? this.logoPath),
      foundedYear: foundedYear ?? this.foundedYear,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'logo_path': logoPath,
      'founded_year': foundedYear,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory Council.fromMap(Map<String, dynamic> map) {
    return Council(
      id: map['id'] as int?,
      name: map['name'] as String,
      logoPath: map['logo_path'] as String?,
      foundedYear: (map['founded_year'] as int?) ?? 2025,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}
