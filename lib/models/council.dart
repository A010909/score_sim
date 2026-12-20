class Council {
  final int? id;
  final String name;
  final String? logoPath;
  final DateTime createdAt;

  const Council({
    this.id,
    required this.name,
    this.logoPath,
    required this.createdAt,
  });

  Council copyWith({
    int? id,
    String? name,
    String? logoPath,
    bool clearLogo = false,
    DateTime? createdAt,
  }) {
    return Council(
      id: id ?? this.id,
      name: name ?? this.name,
      logoPath: clearLogo ? null : (logoPath ?? this.logoPath),
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'logo_path': logoPath,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory Council.fromMap(Map<String, dynamic> map) {
    return Council(
      id: map['id'] as int?,
      name: map['name'] as String,
      logoPath: map['logo_path'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}
