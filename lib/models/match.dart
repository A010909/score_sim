typedef DbRow = Map<String, dynamic>;

enum CricketFormat {
  t20,
  odi,
  test;

  String get label => switch (this) {
    CricketFormat.t20 => 'T20',
    CricketFormat.odi => 'ODI',
    CricketFormat.test => 'Test',
  };

  int? get defaultOvers => switch (this) {
    CricketFormat.t20 => 20,
    CricketFormat.odi => 50,
    CricketFormat.test => null,
  };

  static CricketFormat fromString(String value) {
    return CricketFormat.values.firstWhere(
      (e) => e.name == value,
      orElse: () => CricketFormat.t20,
    );
  }
}

/// Structured match stage stored in SQLite for future stats filtering
/// (e.g. Finals stats, Knockouts vs Group Stage, Bilateral Series).
enum MatchStage {
  group,
  league,
  match,
  series,
  knockout,
  qualifier,
  eliminator,
  quarterFinal,
  semiFinal,
  finalMatch;

  String get label => switch (this) {
    MatchStage.group => 'Group Match',
    MatchStage.league => 'League Match',
    MatchStage.match => 'Match',
    MatchStage.series => 'Series Match',
    MatchStage.knockout => 'Knockout',
    MatchStage.qualifier => 'Qualifier',
    MatchStage.eliminator => 'Eliminator',
    MatchStage.quarterFinal => 'Quarter Final',
    MatchStage.semiFinal => 'Semi Final',
    MatchStage.finalMatch => 'Final',
  };

  bool get isKnockout => switch (this) {
    MatchStage.knockout ||
    MatchStage.qualifier ||
    MatchStage.eliminator ||
    MatchStage.quarterFinal ||
    MatchStage.semiFinal ||
    MatchStage.finalMatch => true,
    _ => false,
  };

  bool get isPointsTableStage =>
      this == MatchStage.group || this == MatchStage.league;

  static const List<MatchStage> otherStages = [
    MatchStage.match,
    MatchStage.series,
    MatchStage.knockout,
    MatchStage.qualifier,
    MatchStage.eliminator,
    MatchStage.quarterFinal,
    MatchStage.semiFinal,
    MatchStage.finalMatch,
  ];

  static MatchStage fromString(String value) {
    return MatchStage.values.firstWhere(
      (e) => e.name == value,
      orElse: () => MatchStage.match,
    );
  }
}

enum MatchStatus {
  scheduled,
  ongoing,
  completed,
  abandoned;

  String get label => switch (this) {
    MatchStatus.scheduled => 'Scheduled',
    MatchStatus.ongoing => 'Ongoing',
    MatchStatus.completed => 'Completed',
    MatchStatus.abandoned => 'Abandoned',
  };

  static MatchStatus fromString(String value) {
    return MatchStatus.values.firstWhere(
      (e) => e.name == value,
      orElse: () => MatchStatus.scheduled,
    );
  }
}

enum TossDecision {
  bat,
  bowl;

  String get label => switch (this) {
    TossDecision.bat => 'Bat',
    TossDecision.bowl => 'Bowl',
  };

  static TossDecision? fromString(String? value) {
    if (value == null) return null;
    for (final e in TossDecision.values) {
      if (e.name == value) return e;
    }
    return null;
  }
}

/// Holds a team's Playing XI selection + match-day Captain & Wicket-Keeper.
class SelectedMatchSquad {
  final Set<int> playingXiIds;
  final int? captainId;
  final int? viceCaptainId;
  final int? wkId;

  const SelectedMatchSquad({
    this.playingXiIds = const {},
    this.captainId,
    this.viceCaptainId,
    this.wkId,
  });

  bool get isValidXI => playingXiIds.length == 11;
}

class CricketMatch {
  final int? id;
  final int editionId;
  final int? groupId;
  final bool countsForPoints;
  final MatchStage matchStage;
  final String matchTitle;
  final CricketFormat format;
  final int? oversLimit;
  final int year;

  final int teamAId;
  final int teamBId;
  final String teamAName;
  final String teamAShortName;
  final String? teamALogoPath;
  final String teamBName;
  final String teamBShortName;
  final String? teamBLogoPath;

  final int? tossWinnerId;
  final TossDecision? tossDecision;

  final MatchStatus status;
  final String? resultType;
  final int? winnerTeamId;
  final String? winnerTeamName;
  final String? resultSummary;
  final int? potmPlayerId;

  final String? teamAScoreSummary;
  final String? teamBScoreSummary;

  final DateTime createdAt;
  final DateTime? completedAt;

  const CricketMatch({
    this.id,
    required this.editionId,
    this.groupId,
    required this.countsForPoints,
    required this.matchStage,
    required this.matchTitle,
    required this.format,
    this.oversLimit,
    required this.year,
    required this.teamAId,
    required this.teamBId,
    this.teamAName = '',
    this.teamAShortName = '',
    this.teamALogoPath,
    this.teamBName = '',
    this.teamBShortName = '',
    this.teamBLogoPath,
    this.tossWinnerId,
    this.tossDecision,
    this.status = MatchStatus.scheduled,
    this.resultType,
    this.winnerTeamId,
    this.winnerTeamName,
    this.resultSummary,
    this.potmPlayerId,
    this.teamAScoreSummary,
    this.teamBScoreSummary,
    required this.createdAt,
    this.completedAt,
  });

  bool get isScheduled => status == MatchStatus.scheduled;
  bool get isOngoing => status == MatchStatus.ongoing;
  bool get isFinished =>
      status == MatchStatus.completed || status == MatchStatus.abandoned;

  String get tossSummary {
    if (tossWinnerId == null || tossDecision == null) return '';
    final winnerName = tossWinnerId == teamAId ? teamAName : teamBName;
    final action = tossDecision == TossDecision.bat ? 'bat' : 'bowl';
    return '$winnerName won the toss & chose to $action';
  }

  factory CricketMatch.fromJoinedMap(
    Map<String, dynamic> map, {
    String? teamAScore,
    String? teamBScore,
  }) {
    return CricketMatch(
      id: map['id'] as int?,
      editionId: map['edition_id'] as int,
      groupId: map['group_id'] as int?,
      countsForPoints: (map['counts_for_points'] as int? ?? 0) == 1,
      matchStage: MatchStage.fromString(
        (map['match_stage'] as String?) ?? 'match',
      ),
      matchTitle: map['match_title'] as String,
      format: CricketFormat.fromString((map['format'] as String?) ?? 't20'),
      oversLimit: map['overs_limit'] as int?,
      year: map['year'] as int,
      teamAId: map['team_a_id'] as int,
      teamBId: map['team_b_id'] as int,
      teamAName: (map['team_a_name'] as String?) ?? '',
      teamAShortName: (map['team_a_short'] as String?) ?? '',
      teamALogoPath: map['team_a_logo'] as String?,
      teamBName: (map['team_b_name'] as String?) ?? '',
      teamBShortName: (map['team_b_short'] as String?) ?? '',
      teamBLogoPath: map['team_b_logo'] as String?,
      tossWinnerId: map['toss_winner_id'] as int?,
      tossDecision: TossDecision.fromString(map['toss_decision'] as String?),
      status: MatchStatus.fromString((map['status'] as String?) ?? 'scheduled'),
      resultType: map['result_type'] as String?,
      winnerTeamId: map['winner_team_id'] as int?,
      winnerTeamName: map['winner_team_name'] as String?,
      resultSummary: map['result_summary'] as String?,
      potmPlayerId: map['potm_player_id'] as int?,
      teamAScoreSummary: teamAScore,
      teamBScoreSummary: teamBScore,
      createdAt: DateTime.parse(map['created_at'] as String),
      completedAt: map['completed_at'] != null
          ? DateTime.parse(map['completed_at'] as String)
          : null,
    );
  }

  static String formatBallsAsOvers(int balls) {
    final completedOvers = balls ~/ 6;
    final remBalls = balls % 6;
    return remBalls == 0 ? '$completedOvers' : '$completedOvers.$remBalls';
  }
}
