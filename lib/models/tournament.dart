import 'team.dart';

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

enum QualificationStatus {
  none,
  qualified,
  eliminated;

  String get suffix => switch (this) {
    QualificationStatus.none => '',
    QualificationStatus.qualified => ' (Q)',
    QualificationStatus.eliminated => ' (E)',
  };

  QualificationStatus get next => switch (this) {
    QualificationStatus.none => QualificationStatus.qualified,
    QualificationStatus.qualified => QualificationStatus.eliminated,
    QualificationStatus.eliminated => QualificationStatus.none,
  };

  static QualificationStatus fromString(String value) {
    return QualificationStatus.values.firstWhere(
      (e) => e.name == value,
      orElse: () => QualificationStatus.none,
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

  String get tourCode {
    final cleaned = name.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toLowerCase();
    final prefix = cleaned.length >= 4
        ? cleaned.substring(0, 4)
        : (cleaned.isNotEmpty ? cleaned : 'tour');
    return '$prefix#${id ?? 0}';
  }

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
    bool clearWinner = false,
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
      winnerTeamId: clearWinner ? null : (winnerTeamId ?? this.winnerTeamId),
      winnerTeamName: clearWinner
          ? null
          : (winnerTeamName ?? this.winnerTeamName),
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

/// A participating team inside a [TournamentEdition] with standings & (Q)/(E) status.
class EditionTeam {
  final int editionId;
  final Team team;
  final QualificationStatus qualificationStatus;
  final int matches;
  final int won;
  final int lost;
  final int noResult;
  final int points;
  final double nrr;

  const EditionTeam({
    required this.editionId,
    required this.team,
    this.qualificationStatus = QualificationStatus.none,
    this.matches = 0,
    this.won = 0,
    this.lost = 0,
    this.noResult = 0,
    this.points = 0,
    this.nrr = 0.0,
  });

  factory EditionTeam.fromJoinedMap(Map<String, dynamic> map) {
    return EditionTeam(
      editionId: map['edition_id'] as int,
      team: Team.fromMap(map),
      qualificationStatus: QualificationStatus.fromString(
        (map['qualification_status'] as String?) ?? 'none',
      ),
    );
  }
}

/// A team row inside a specific [TournamentGroup].
class GroupTeamStanding {
  final int groupId;
  final Team team;
  final QualificationStatus qualificationStatus;
  final int matches;
  final int won;
  final int lost;
  final int noResult;
  final int points;
  final double nrr;

  const GroupTeamStanding({
    required this.groupId,
    required this.team,
    this.qualificationStatus = QualificationStatus.none,
    this.matches = 0,
    this.won = 0,
    this.lost = 0,
    this.noResult = 0,
    this.points = 0,
    this.nrr = 0.0,
  });

  factory GroupTeamStanding.fromJoinedMap(Map<String, dynamic> map) {
    return GroupTeamStanding(
      groupId: map['group_id'] as int,
      team: Team.fromMap(map),
      qualificationStatus: QualificationStatus.fromString(
        (map['qualification_status'] as String?) ?? 'none',
      ),
    );
  }
}

/// A named group inside a tournament (e.g., GROUP A, GROUP B, SUPER 8).
class TournamentGroup {
  final int? id;
  final int editionId;
  final String name;
  final int displayOrder;
  final List<GroupTeamStanding> teams;

  const TournamentGroup({
    this.id,
    required this.editionId,
    required this.name,
    this.displayOrder = 0,
    this.teams = const [],
  });

  factory TournamentGroup.fromMap(
    Map<String, dynamic> map, {
    List<GroupTeamStanding> teams = const [],
  }) {
    return TournamentGroup(
      id: map['id'] as int?,
      editionId: map['edition_id'] as int,
      name: map['name'] as String,
      displayOrder: (map['display_order'] as int?) ?? 0,
      teams: teams,
    );
  }
}

/// Live aggregated Tournament Home highlights (from finalized matches only).
class TournamentHighlights {
  final String? topRunsPlayerName;
  final String? topRunsTeamName;
  final int topRuns;
  final String? topWicketsPlayerName;
  final String? topWicketsTeamName;
  final int topWickets;
  final int totalSixes;
  final int totalFours;

  const TournamentHighlights({
    this.topRunsPlayerName,
    this.topRunsTeamName,
    this.topRuns = 0,
    this.topWicketsPlayerName,
    this.topWicketsTeamName,
    this.topWickets = 0,
    this.totalSixes = 0,
    this.totalFours = 0,
  });
}
