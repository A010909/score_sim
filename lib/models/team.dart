class Team {
  final int? id;
  final int councilId;
  final String name;
  final String shortName;
  final String? logoPath;
  final DateTime createdAt;

  const Team({
    this.id,
    required this.councilId,
    required this.name,
    required this.shortName,
    this.logoPath,
    required this.createdAt,
  });

  Team copyWith({
    int? id,
    int? councilId,
    String? name,
    String? shortName,
    String? logoPath,
    bool clearLogo = false,
    DateTime? createdAt,
  }) {
    return Team(
      id: id ?? this.id,
      councilId: councilId ?? this.councilId,
      name: name ?? this.name,
      shortName: shortName ?? this.shortName,
      logoPath: clearLogo ? null : (logoPath ?? this.logoPath),
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'council_id': councilId,
      'name': name,
      'short_name': shortName,
      'logo_path': logoPath,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory Team.fromMap(Map<String, dynamic> map) {
    final name = map['name'] as String;
    final rawShort = (map['short_name'] as String?)?.trim() ?? '';
    final fallbackShort = name.length >= 3
        ? name.substring(0, 3).toUpperCase()
        : name.toUpperCase();

    return Team(
      id: map['id'] as int?,
      councilId: map['council_id'] as int,
      name: name,
      shortName: rawShort.isNotEmpty ? rawShort : fallbackShort,
      logoPath: map['logo_path'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}
