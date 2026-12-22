enum TournamentStatus {
  ongoing,
  completed;

  String get label => switch (this) {
    TournamentStatus.ongoing => 'Ongoing',
    TournamentStatus.completed => 'Completed',
  };

  static TournamentStatus fromString(String value) {
    return TournamentStatus.values.firstWhere(
      (e) => e.name == value,
      orElse: () => TournamentStatus.ongoing,
    );
  }
}

/// Permanent tournament brand inside a council (e.g. APL, World Cup).
class Competition {
  final int? id;
  final int councilId;
  final String name;
  final DateTime createdAt;

  const Competition({
    this.id,
    required this.councilId,
    required this.name,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'council_id': councilId,
      'name': name,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory Competition.fromMap(Map<String, dynamic> map) {
    return Competition(
      id: map['id'] as int?,
      councilId: map['council_id'] as int,
      name: map['name'] as String,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}

/// A specific season of a [Competition] played in a specific app-level [year].
class TournamentEdition {
  final int? id;
  final int competitionId;
  final int councilId;
  final String name;
  final int year;
  final int seasonNumber;
  final String? imagePath;
  final TournamentStatus status;
  final int? winnerTeamId;
  final String? winnerTeamName;
  final DateTime createdAt;

  const TournamentEdition({
    this.id,
    required this.competitionId,
    required this.councilId,
    required this.name,
    required this.year,
    required this.seasonNumber,
    this.imagePath,
    this.status = TournamentStatus.ongoing,
    this.winnerTeamId,
    this.winnerTeamName,
    required this.createdAt,
  });

  bool get isCompleted => status == TournamentStatus.completed;
  bool get isOngoing => status == TournamentStatus.ongoing;

  TournamentEdition copyWith({
    int? id,
    int? competitionId,
    int? councilId,
    String? name,
    int? year,
    int? seasonNumber,
    String? imagePath,
    bool clearImage = false,
    TournamentStatus? status,
    int? winnerTeamId,
    String? winnerTeamName,
    DateTime? createdAt,
  }) {
    return TournamentEdition(
      id: id ?? this.id,
      competitionId: competitionId ?? this.competitionId,
      councilId: councilId ?? this.councilId,
      name: name ?? this.name,
      year: year ?? this.year,
      seasonNumber: seasonNumber ?? this.seasonNumber,
      imagePath: clearImage ? null : (imagePath ?? this.imagePath),
      status: status ?? this.status,
      winnerTeamId: winnerTeamId ?? this.winnerTeamId,
      winnerTeamName: winnerTeamName ?? this.winnerTeamName,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toEditionMap() {
    return {
      'id': id,
      'competition_id': competitionId,
      'year': year,
      'season_number': seasonNumber,
      'image_path': imagePath,
      'status': status.name,
      'winner_team_id': winnerTeamId,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory TournamentEdition.fromJoinedMap(Map<String, dynamic> map) {
    return TournamentEdition(
      id: map['id'] as int?,
      competitionId: map['competition_id'] as int,
      councilId: map['council_id'] as int,
      name: map['competition_name'] as String,
      year: map['year'] as int,
      seasonNumber: map['season_number'] as int,
      imagePath: map['image_path'] as String?,
      status: TournamentStatus.fromString(
        (map['status'] as String?) ?? 'ongoing',
      ),
      winnerTeamId: map['winner_team_id'] as int?,
      winnerTeamName: map['winner_team_name'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}
