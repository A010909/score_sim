import 'dart:convert';

import '../models/player.dart';
import '../models/council.dart';
import '../models/tournament.dart';
import '../database/database_helper.dart';
import '../models/match.dart';
import 'rating_engine.dart';
import '../wheel/wheel_selector.dart';

enum StatsScope { council, tournament, team }

enum StatsStageFilter {
  all,
  groupLeague,
  knockouts,
  finals;

  String get label => switch (this) {
    StatsStageFilter.all => 'All Stages',
    StatsStageFilter.groupLeague => 'Group / League',
    StatsStageFilter.knockouts => 'Knockouts',
    StatsStageFilter.finals => 'Finals',
  };
}

class StatsFilter {
  final StatsScope scope;
  final int? councilId;
  final int? editionId;
  final int? teamId;
  final CricketFormat? format; // null = All Formats
  final int? year; // null = All Time
  final StatsStageFilter stageFilter;

  const StatsFilter({
    required this.scope,
    this.councilId,
    this.editionId,
    this.teamId,
    this.format,
    this.year,
    this.stageFilter = StatsStageFilter.all,
  });

  bool get isAllTimeCouncil =>
      scope == StatsScope.council && year == null && editionId == null;
}

class StatEntry {
  final int entityId; // playerId or teamId
  final bool isTeam;
  final String name;
  final String subtitle;
  final String? imagePath;
  final int jerseyNumber;
  final String shortName;
  final String col1;
  final String col2;
  final String col3;

  const StatEntry({
    required this.entityId,
    required this.isTeam,
    required this.name,
    required this.subtitle,
    this.imagePath,
    this.jerseyNumber = 0,
    this.shortName = '',
    required this.col1,
    required this.col2,
    required this.col3,
  });
}

class StatLeaderboard {
  final String id;
  final String title;
  final String
  category; // 'Batting', 'Bowling', 'Fielding', 'Impact', 'Results', 'Rankings'
  final String col1Label;
  final String col2Label;
  final String col3Label;
  final List<StatEntry> entries;
  final String? cutoffNote;

  const StatLeaderboard({
    required this.id,
    required this.title,
    required this.category,
    required this.col1Label,
    required this.col2Label,
    required this.col3Label,
    required this.entries,
    this.cutoffNote,
  });
}

typedef PlayerQuickStatsMap = Map<int, PlayerQuickStats>;

class PlayerQuickStats {
  final int matches;
  final int runs;
  final int wickets;

  const PlayerQuickStats({this.matches = 0, this.runs = 0, this.wickets = 0});
}

class TeamWinLossSummary {
  final int matches;
  final int won;
  final int lost;
  final int tiedOrNr;

  const TeamWinLossSummary({
    this.matches = 0,
    this.won = 0,
    this.lost = 0,
    this.tiedOrNr = 0,
  });

  double get winPct => matches == 0 ? 0.0 : (won / matches) * 100.0;
  double get lossPct => matches == 0 ? 0.0 : (lost / matches) * 100.0;
}

class TeamTopPerformer {
  final int playerId;
  final String name;
  final String? photoPath;
  final int jerseyNumber;
  final int matches;
  final int runs;
  final int wickets;
  final double starScore;
  final double avgRating;

  const TeamTopPerformer({
    required this.playerId,
    required this.name,
    this.photoPath,
    this.jerseyNumber = 0,
    required this.matches,
    required this.runs,
    required this.wickets,
    required this.starScore,
    required this.avgRating,
  });
}

class TeamMatchHistoryItem {
  final CricketMatch match;
  final TournamentEdition edition;
  final String councilName;

  const TeamMatchHistoryItem({
    required this.match,
    required this.edition,
    required this.councilName,
  });
}

class TeamTournamentRecord {
  final TournamentEdition edition;
  final Council council;
  final int matches;
  final int won;
  final int lost;
  final int noResult;
  final bool isChampion;

  const TeamTournamentRecord({
    required this.edition,
    required this.council,
    required this.matches,
    required this.won,
    required this.lost,
    required this.noResult,
    required this.isChampion,
  });
}

class TeamComparisonData {
  final String teamAName;
  final String teamAShort;
  final String teamBName;
  final String teamBShort;

  final int matchesA;
  final int matchesB;
  final int wonA;
  final int wonB;
  final int lostA;
  final int lostB;
  final double winPctA;
  final double winPctB;
  final int highScoreA;
  final int highScoreB;
  final int lowScoreA;
  final int lowScoreB;

  final String mostRunsPlayerA;
  final int mostRunsA;
  final String mostRunsPlayerB;
  final int mostRunsB;

  final String mostWktsPlayerA;
  final int mostWktsA;
  final String mostWktsPlayerB;
  final int mostWktsB;

  const TeamComparisonData({
    required this.teamAName,
    required this.teamAShort,
    required this.teamBName,
    required this.teamBShort,
    this.matchesA = 0,
    this.matchesB = 0,
    this.wonA = 0,
    this.wonB = 0,
    this.lostA = 0,
    this.lostB = 0,
    this.winPctA = 0.0,
    this.winPctB = 0.0,
    this.highScoreA = 0,
    this.highScoreB = 0,
    this.lowScoreA = 0,
    this.lowScoreB = 0,
    this.mostRunsPlayerA = '-',
    this.mostRunsA = 0,
    this.mostRunsPlayerB = '-',
    this.mostRunsB = 0,
    this.mostWktsPlayerA = '-',
    this.mostWktsA = 0,
    this.mostWktsPlayerB = '-',
    this.mostWktsB = 0,
  });

  bool get isEmpty => matchesA == 0 && matchesB == 0;
}

typedef IntSet = Set<int>;

enum PlayerProfileScopeType { global, council, team, competition }

class PlayerScopeOption {
  final PlayerProfileScopeType type;
  final int? id;
  final String label;

  const PlayerScopeOption({required this.type, this.id, required this.label});

  String get key => '${type.name}_${id ?? 0}';
}

class PlayerProfileFilterOptions {
  final List<PlayerScopeOption> scopes;
  final List<int> years;
  final List<String> teamsRepresented;
  final IntSet councilIds;

  const PlayerProfileFilterOptions({
    this.scopes = const [],
    this.years = const [],
    this.teamsRepresented = const [],
    this.councilIds = const {},
  });
}

class PlayerRatingSnapshot {
  final int councilId;
  final String councilName;
  final CricketFormat format;
  final double batRating;
  final double batPeak;
  final double bowlRating;
  final double bowlPeak;
  final double arRating;
  final double arPeak;

  const PlayerRatingSnapshot({
    required this.councilId,
    required this.councilName,
    required this.format,
    this.batRating = 0.0,
    this.batPeak = 0.0,
    this.bowlRating = 0.0,
    this.bowlPeak = 0.0,
    this.arRating = 0.0,
    this.arPeak = 0.0,
  });

  bool get hasAny => batRating > 0 || bowlRating > 0 || arRating > 0;
}

class PlayerFormMatch {
  final int matchId;
  final String oppShort;
  final String formatLabel;
  final String batSummary;
  final String bowlSummary;
  final double matchRating;
  final bool isPotm;
  final bool teamWon;
  final TournamentEdition edition;
  final String councilName;

  const PlayerFormMatch({
    required this.matchId,
    required this.oppShort,
    required this.formatLabel,
    required this.batSummary,
    required this.bowlSummary,
    required this.matchRating,
    required this.isPotm,
    required this.teamWon,
    required this.edition,
    required this.councilName,
  });
}

class PlayerSplitMetrics {
  final String label;
  final int matches;
  final int batInnings;
  final int runs;
  final int ballsFaced;
  final int dismissals;
  final int wickets;
  final int runsConceded;
  final int ballsBowled;
  final double totalRating;

  const PlayerSplitMetrics({
    required this.label,
    this.matches = 0,
    this.batInnings = 0,
    this.runs = 0,
    this.ballsFaced = 0,
    this.dismissals = 0,
    this.wickets = 0,
    this.runsConceded = 0,
    this.ballsBowled = 0,
    this.totalRating = 0.0,
  });

  double get batAvg =>
      dismissals > 0 ? runs / dismissals : (runs > 0 ? runs.toDouble() : 0.0);
  double get batSr => ballsFaced > 0 ? (runs / ballsFaced) * 100.0 : 0.0;
  double get bowlEco =>
      ballsBowled > 0 ? (runsConceded * 6.0) / ballsBowled : 0.0;
  double get avgRating => matches > 0 ? totalRating / matches : 0.0;
}

class PlayerOpponentStat {
  final int teamId;
  final String teamName;
  final String teamShort;
  final int matches;
  final int batInnings;
  final int runs;
  final int ballsFaced;
  final int dismissals;
  final int wickets;
  final int runsConceded;
  final int ballsBowled;

  const PlayerOpponentStat({
    required this.teamId,
    required this.teamName,
    required this.teamShort,
    required this.matches,
    required this.batInnings,
    required this.runs,
    required this.ballsFaced,
    required this.dismissals,
    required this.wickets,
    required this.runsConceded,
    required this.ballsBowled,
  });

  double get batAvg =>
      dismissals > 0 ? runs / dismissals : (runs > 0 ? runs.toDouble() : 0.0);
  double get batSr => ballsFaced > 0 ? (runs / ballsFaced) * 100.0 : 0.0;
  double get bowlEco =>
      ballsBowled > 0 ? (runsConceded * 6.0) / ballsBowled : 0.0;
}

class PlayerDismissalCount {
  final String type;
  final String label;
  final int count;
  final double pct;

  const PlayerDismissalCount({
    required this.type,
    required this.label,
    required this.count,
    required this.pct,
  });
}

class PlayerInsightsData {
  final List<String> traitTags;
  final PlayerSplitMetrics groupStageSplit;
  final PlayerSplitMetrics knockoutSplit;
  final PlayerSplitMetrics winsSplit;
  final PlayerSplitMetrics lossesSplit;
  final PlayerOpponentStat? bestBatOpponent;
  final PlayerOpponentStat? toughestBatOpponent;
  final PlayerOpponentStat? bestBowlOpponent;
  final List<PlayerOpponentStat> allOpponents;
  final List<PlayerDismissalCount> dismissals;
  final double boundaryRunPct;
  final double runningRunPct;

  const PlayerInsightsData({
    this.traitTags = const [],
    this.groupStageSplit = const PlayerSplitMetrics(label: 'Group / League'),
    this.knockoutSplit = const PlayerSplitMetrics(label: 'Knockouts / Finals'),
    this.winsSplit = const PlayerSplitMetrics(label: 'In Wins'),
    this.lossesSplit = const PlayerSplitMetrics(label: 'In Losses'),
    this.bestBatOpponent,
    this.toughestBatOpponent,
    this.bestBowlOpponent,
    this.allOpponents = const [],
    this.dismissals = const [],
    this.boundaryRunPct = 0.0,
    this.runningRunPct = 0.0,
  });
}

class PlayerCareerSummary {
  final int matches;
  final int batInnings;
  final int notOuts;
  final int runs;
  final int ballsFaced;
  final int highScore;
  final bool highScoreNotOut;
  final String highScoreOpp;
  final int thirties;
  final int fifties;
  final int hundreds;
  final int fours;
  final int sixes;
  final int dotsFaced;
  final int ducks;

  final int bowlInnings;
  final int ballsBowled;
  final int maidens;
  final int runsConceded;
  final int wickets;
  final int bestBowlWkts;
  final int bestBowlRuns;
  final String bestBowlOpp;
  final int threeW;
  final int fourW;
  final int fiveW;
  final int dotsBowled;
  final int wides;
  final int noBalls;

  final int catches;
  final int stumpings;
  final int runOuts;
  final int bestFieldMatch;

  final int potmCount;
  final int titlesWon;
  final double avgMatchRating;
  final double bestMatchRating;

  final List<PlayerFormMatch> recentForm;
  final PlayerInsightsData insights;

  const PlayerCareerSummary({
    this.matches = 0,
    this.batInnings = 0,
    this.notOuts = 0,
    this.runs = 0,
    this.ballsFaced = 0,
    this.highScore = -1,
    this.highScoreNotOut = false,
    this.highScoreOpp = '',
    this.thirties = 0,
    this.fifties = 0,
    this.hundreds = 0,
    this.fours = 0,
    this.sixes = 0,
    this.dotsFaced = 0,
    this.ducks = 0,
    this.bowlInnings = 0,
    this.ballsBowled = 0,
    this.maidens = 0,
    this.runsConceded = 0,
    this.wickets = 0,
    this.bestBowlWkts = -1,
    this.bestBowlRuns = 0,
    this.bestBowlOpp = '',
    this.threeW = 0,
    this.fourW = 0,
    this.fiveW = 0,
    this.dotsBowled = 0,
    this.wides = 0,
    this.noBalls = 0,
    this.catches = 0,
    this.stumpings = 0,
    this.runOuts = 0,
    this.bestFieldMatch = 0,
    this.potmCount = 0,
    this.titlesWon = 0,
    this.avgMatchRating = 0.0,
    this.bestMatchRating = 0.0,
    this.recentForm = const [],
    this.insights = const PlayerInsightsData(),
  });

  int get dismissals => batInnings - notOuts;
  double get batAvg =>
      dismissals > 0 ? runs / dismissals : (runs > 0 ? runs.toDouble() : 0.0);
  double get batSr => ballsFaced > 0 ? (runs / ballsFaced) * 100.0 : 0.0;
  int get boundaryRuns => (fours * 4) + (sixes * 6);
  double get boundaryPct => runs > 0 ? (boundaryRuns / runs) * 100.0 : 0.0;
  double get dotFacedPct =>
      ballsFaced > 0 ? (dotsFaced / ballsFaced) * 100.0 : 0.0;
  String get highScoreText =>
      highScore < 0 ? '-' : '$highScore${highScoreNotOut ? '*' : ''}';

  String get oversText => '${ballsBowled ~/ 6}.${ballsBowled % 6}';
  double get bowlAvg => wickets > 0 ? runsConceded / wickets : 0.0;
  double get bowlEco =>
      ballsBowled > 0 ? (runsConceded * 6.0) / ballsBowled : 0.0;
  double get bowlSr => wickets > 0 ? ballsBowled / wickets : 0.0;
  double get dotBowledPct =>
      ballsBowled > 0 ? (dotsBowled / ballsBowled) * 100.0 : 0.0;
  String get bestBowlText =>
      bestBowlWkts < 0 ? '-' : '$bestBowlWkts/$bestBowlRuns';

  int get totalDismissals => catches + stumpings + runOuts;
}

class PlayerPickerItem {
  final int playerId;
  final String name;
  final PlayerRole role;
  final BatterRole battingStyle;
  final int jerseyNumber;
  final String? photoPath;
  final String teamSummary;
  final IntSet councilIds;

  const PlayerPickerItem({
    required this.playerId,
    required this.name,
    required this.role,
    required this.battingStyle,
    required this.jerseyNumber,
    this.photoPath,
    required this.teamSummary,
    required this.councilIds,
  });
}

class _SplitAcc {
  final String label;
  final IntSet matchIds = {};
  int batInnings = 0;
  int runs = 0;
  int ballsFaced = 0;
  int dismissals = 0;
  int wickets = 0;
  int runsConceded = 0;
  int ballsBowled = 0;
  double totalRating = 0.0;

  _SplitAcc(this.label);

  PlayerSplitMetrics build() => PlayerSplitMetrics(
    label: label,
    matches: matchIds.length,
    batInnings: batInnings,
    runs: runs,
    ballsFaced: ballsFaced,
    dismissals: dismissals,
    wickets: wickets,
    runsConceded: runsConceded,
    ballsBowled: ballsBowled,
    totalRating: totalRating,
  );
}

class _OppAcc {
  final int teamId;
  final String teamName;
  final String teamShort;
  final IntSet matchIds = {};
  int batInnings = 0;
  int runs = 0;
  int ballsFaced = 0;
  int dismissals = 0;
  int wickets = 0;
  int runsConceded = 0;
  int ballsBowled = 0;

  _OppAcc({
    required this.teamId,
    required this.teamName,
    required this.teamShort,
  });

  PlayerOpponentStat build() => PlayerOpponentStat(
    teamId: teamId,
    teamName: teamName,
    teamShort: teamShort,
    matches: matchIds.length,
    batInnings: batInnings,
    runs: runs,
    ballsFaced: ballsFaced,
    dismissals: dismissals,
    wickets: wickets,
    runsConceded: runsConceded,
    ballsBowled: ballsBowled,
  );
}

class _PlayerAgg {
  final int playerId;
  final String name;
  final String? photoPath;
  final int jerseyNumber;
  final String latestTeamShort;
  final int matches;

  final int batInnings;
  final int notOuts;
  final int runs;
  final int ballsFaced;
  final int fours;
  final int sixes;
  final int dotsFaced;
  final int thirties;
  final int fifties;
  final int hundreds;
  final int ducks;

  final int bowlInnings;
  final int ballsBowled;
  final int maidens;
  final int runsConceded;
  final int wickets;
  final int dotsBowled;
  final int threeW;
  final int fourW;
  final int fiveW;

  final int catches;
  final int stumpings;
  final int runOuts;

  final int potmCount;
  final double totalMatchRating;
  final double totalPottRating;
  double yearBatRating = 0.0;
  double yearBowlRating = 0.0;

  _PlayerAgg({
    required this.playerId,
    required this.name,
    this.photoPath,
    this.jerseyNumber = 0,
    this.latestTeamShort = '',
    required this.matches,
    required this.batInnings,
    required this.notOuts,
    required this.runs,
    required this.ballsFaced,
    required this.fours,
    required this.sixes,
    required this.dotsFaced,
    required this.thirties,
    required this.fifties,
    required this.hundreds,
    required this.ducks,
    required this.bowlInnings,
    required this.ballsBowled,
    required this.maidens,
    required this.runsConceded,
    required this.wickets,
    required this.dotsBowled,
    required this.threeW,
    required this.fourW,
    required this.fiveW,
    required this.catches,
    required this.stumpings,
    required this.runOuts,
    required this.potmCount,
    required this.totalMatchRating,
    required this.totalPottRating,
  });

  int get dismissals => batInnings - notOuts;
  double get batAvg =>
      dismissals > 0 ? runs / dismissals : (runs > 0 ? runs.toDouble() : 0.0);
  double get batSr => ballsFaced > 0 ? (runs / ballsFaced) * 100.0 : 0.0;
  int get totalBoundaries => fours + sixes;
  int get boundaryRuns => (fours * 4) + (sixes * 6);
  double get boundaryPct => runs > 0 ? (boundaryRuns / runs) * 100.0 : 0.0;

  double get bowlEco =>
      ballsBowled > 0 ? (runsConceded * 6.0) / ballsBowled : 999.0;
  double get bowlAvg => wickets > 0 ? runsConceded / wickets : 999.0;
  double get bowlSr => wickets > 0 ? ballsBowled / wickets : 999.0;
  double get bowlDotPct =>
      ballsBowled > 0 ? (dotsBowled / ballsBowled) * 100.0 : 0.0;

  int get totalFieldDismissals => catches + stumpings + runOuts;
  double get avgMatchRating => matches > 0 ? totalMatchRating / matches : 0.0;
  double get teamStarScore => RatingEngine.calculateTeamStarScore(
    totalMatchRating: totalMatchRating,
    matchesPlayed: matches,
  );
}

class _TeamAgg {
  final int teamId;
  String name;
  String shortName;
  String? logoPath;

  int matches = 0;
  int won = 0;
  int lost = 0;
  int tied = 0;
  int noResult = 0;
  int superOverWins = 0;
  int titles = 0;
  final Set<int> editionIds = {};

  int currentWinStreak = 0;
  int longestWinStreak = 0;

  int batInnings = 0;
  int runsFor = 0;
  int ballsFor = 0;
  int nrrRunsFor = 0;
  int nrrBallsFor = 0;
  int nrrRunsAgainst = 0;
  int nrrBallsAgainst = 0;

  int highTotal = -1;
  int highTotalWkts = 0;
  int highTotalBalls = 0;
  String highTotalOpp = '';

  int lowTotal = 99999;
  int lowTotalWkts = 0;
  int lowTotalBalls = 0;
  String lowTotalOpp = '';

  int bigTotalsCount = 0;

  int highestChaseScore = -1;
  int highestChaseWkts = 0;
  int highestChaseTarget = 0;
  String highestChaseOpp = '';

  int lowestDefendedScore = 99999;
  int lowestDefendedWkts = 0;
  int lowestDefendedMargin = 0;
  String lowestDefendedOpp = '';

  int biggestRunWinMargin = -1;
  String biggestRunWinScore = '';
  String biggestRunWinOpp = '';

  int biggestWktWinMargin = -1;
  int biggestWktWinBallsLeft = -1;
  String biggestWktWinOpp = '';

  int bowlInnings = 0;
  int runsAgainst = 0;
  int ballsAgainst = 0;
  int wicketsTaken = 0;
  int allOutsCaused = 0;

  int teamSixes = 0;
  int teamFours = 0;

  _TeamAgg({
    required this.teamId,
    required this.name,
    required this.shortName,
    this.logoPath,
  });

  int get decidedMatches => won + lost + tied;
  double get winPct =>
      decidedMatches > 0 ? (won / decidedMatches) * 100.0 : 0.0;
  double get nrr {
    final rf = nrrBallsFor == 0 ? 0.0 : (nrrRunsFor * 6.0) / nrrBallsFor;
    final ra = nrrBallsAgainst == 0
        ? 0.0
        : (nrrRunsAgainst * 6.0) / nrrBallsAgainst;
    return rf - ra;
  }

  double get rpo => ballsFor > 0 ? (runsFor * 6.0) / ballsFor : 0.0;
  double get bowlEco =>
      ballsAgainst > 0 ? (runsAgainst * 6.0) / ballsAgainst : 999.0;
  double get bowlAvg => wicketsTaken > 0 ? runsAgainst / wicketsTaken : 999.0;
}

class StatsRepository {
  static const int maxLeaderboardSize = 100;

  static String _oversFmt(int balls) => '${balls ~/ 6}.${balls % 6}';

  static String _buildStageWhereClause(StatsStageFilter stageFilter) {
    return switch (stageFilter) {
      StatsStageFilter.all => '',
      StatsStageFilter.groupLeague =>
        " AND m.match_stage IN ('group', 'league')",
      StatsStageFilter.knockouts => " AND m.match_stage IN ('knockout', 'qualifier', 'eliminator', 'quarterFinal', 'semiFinal', 'finalMatch')",
      StatsStageFilter.finals => " AND m.match_stage = 'finalMatch'",
    };
  }

  // ===========================================================================
  // PLAYER LEADERBOARDS (ALL 36 TABS)
  // ===========================================================================
  static Future<List<StatLeaderboard>> loadPlayerLeaderboards(
    StatsFilter filter,
  ) async {
    final db = await DatabaseHelper.instance.database;

    final whereParts = <String>["m.status IN ('completed', 'abandoned')"];
    final args = <Object?>[];

    if (filter.councilId != null) {
      whereParts.add('c.council_id = ?');
      args.add(filter.councilId);
    }
    if (filter.editionId != null) {
      whereParts.add('m.edition_id = ?');
      args.add(filter.editionId);
    }
    if (filter.teamId != null) {
      whereParts.add('mps.team_id = ?');
      args.add(filter.teamId);
    }
    if (filter.format != null) {
      whereParts.add('m.format = ?');
      args.add(filter.format!.name);
    }
    if (filter.year != null) {
      whereParts.add('m.year = ?');
      args.add(filter.year);
    }

    final whereSql =
        '${whereParts.join(' AND ')}${_buildStageWhereClause(filter.stageFilter)}';

    // 1. Aggregate career/scoped totals in SQLite (returns 1 row per player, not 440k rows)
    final aggRows = await db.rawQuery('''
      SELECT mps.player_id,
             p.name AS player_name,
             p.photo_path AS player_photo,
             p.jersey_number AS player_jersey,
             (
               SELECT t2.short_name
               FROM match_player_stats m2
               INNER JOIN teams t2 ON m2.team_id = t2.id
               WHERE m2.player_id = mps.player_id
               ORDER BY m2.id DESC
               LIMIT 1
             ) AS team_short,
             COUNT(DISTINCT mps.match_id) AS matches,
             COALESCE(SUM(CASE WHEN mps.did_bat = 1 THEN 1 ELSE 0 END), 0) AS bat_innings,
             COALESCE(SUM(CASE WHEN mps.did_bat = 1 AND mps.is_not_out = 1 THEN 1 ELSE 0 END), 0) AS not_outs,
             COALESCE(SUM(mps.runs_scored), 0) AS runs,
             COALESCE(SUM(mps.balls_faced), 0) AS balls_faced,
             COALESCE(SUM(mps.fours), 0) AS fours,
             COALESCE(SUM(mps.sixes), 0) AS sixes,
             COALESCE(SUM(mps.dot_balls_faced), 0) AS dots_faced,
             COALESCE(SUM(CASE WHEN mps.did_bat = 1 AND mps.runs_scored >= 30 THEN 1 ELSE 0 END), 0) AS thirties,
             COALESCE(SUM(CASE WHEN mps.did_bat = 1 AND mps.runs_scored >= 50 AND mps.runs_scored < 100 THEN 1 ELSE 0 END), 0) AS fifties,
             COALESCE(SUM(CASE WHEN mps.did_bat = 1 AND mps.runs_scored >= 100 THEN 1 ELSE 0 END), 0) AS hundreds,
             COALESCE(SUM(CASE WHEN mps.did_bat = 1 AND mps.runs_scored = 0 AND mps.is_not_out = 0 THEN 1 ELSE 0 END), 0) AS ducks,
             COALESCE(SUM(CASE WHEN mps.balls_bowled > 0 THEN 1 ELSE 0 END), 0) AS bowl_innings,
             COALESCE(SUM(mps.balls_bowled), 0) AS balls_bowled,
             COALESCE(SUM(mps.maidens), 0) AS maidens,
             COALESCE(SUM(mps.runs_conceded), 0) AS runs_conceded,
             COALESCE(SUM(mps.wickets_taken), 0) AS wickets,
             COALESCE(SUM(mps.dot_balls_bowled), 0) AS dots_bowled,
             COALESCE(SUM(CASE WHEN mps.wickets_taken >= 3 THEN 1 ELSE 0 END), 0) AS three_w,
             COALESCE(SUM(CASE WHEN mps.wickets_taken >= 4 THEN 1 ELSE 0 END), 0) AS four_w,
             COALESCE(SUM(CASE WHEN mps.wickets_taken >= 5 THEN 1 ELSE 0 END), 0) AS five_w,
             COALESCE(SUM(mps.catches), 0) AS catches,
             COALESCE(SUM(mps.stumpings), 0) AS stumpings,
             COALESCE(SUM(mps.run_outs), 0) AS run_outs,
             COUNT(DISTINCT CASE WHEN m.potm_player_id = mps.player_id THEN mps.match_id END) AS potm_count,
             COALESCE(SUM(mps.match_rating), 0.0) AS total_match_rating,
             COALESCE(SUM(
               (mps.match_rating * CASE m.match_stage
                 WHEN 'finalMatch' THEN 1.25
                 WHEN 'knockout' THEN 1.15
                 WHEN 'qualifier' THEN 1.15
                 WHEN 'eliminator' THEN 1.15
                 WHEN 'quarterFinal' THEN 1.15
                 WHEN 'semiFinal' THEN 1.15
                 ELSE 1.0 END)
               + CASE WHEN mps.match_rating >= 35.0 THEN 2.5 ELSE 0.0 END
               + CASE WHEN m.potm_player_id = mps.player_id THEN 10.0 ELSE 0.0 END
             ), 0.0) AS total_pott_rating
      FROM match_player_stats mps
      INNER JOIN matches m ON mps.match_id = m.id
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      INNER JOIN players p ON mps.player_id = p.id
      WHERE $whereSql
      GROUP BY mps.player_id
    ''', args);

    final players = aggRows.map((r) {
      return _PlayerAgg(
        playerId: (r['player_id'] as num).toInt(),
        name: (r['player_name'] as String?) ?? 'Player',
        photoPath: r['player_photo'] as String?,
        jerseyNumber: (r['player_jersey'] as num?)?.toInt() ?? 0,
        latestTeamShort: (r['team_short'] as String?) ?? '',
        matches: (r['matches'] as num?)?.toInt() ?? 0,
        batInnings: (r['bat_innings'] as num?)?.toInt() ?? 0,
        notOuts: (r['not_outs'] as num?)?.toInt() ?? 0,
        runs: (r['runs'] as num?)?.toInt() ?? 0,
        ballsFaced: (r['balls_faced'] as num?)?.toInt() ?? 0,
        fours: (r['fours'] as num?)?.toInt() ?? 0,
        sixes: (r['sixes'] as num?)?.toInt() ?? 0,
        dotsFaced: (r['dots_faced'] as num?)?.toInt() ?? 0,
        thirties: (r['thirties'] as num?)?.toInt() ?? 0,
        fifties: (r['fifties'] as num?)?.toInt() ?? 0,
        hundreds: (r['hundreds'] as num?)?.toInt() ?? 0,
        ducks: (r['ducks'] as num?)?.toInt() ?? 0,
        bowlInnings: (r['bowl_innings'] as num?)?.toInt() ?? 0,
        ballsBowled: (r['balls_bowled'] as num?)?.toInt() ?? 0,
        maidens: (r['maidens'] as num?)?.toInt() ?? 0,
        runsConceded: (r['runs_conceded'] as num?)?.toInt() ?? 0,
        wickets: (r['wickets'] as num?)?.toInt() ?? 0,
        dotsBowled: (r['dots_bowled'] as num?)?.toInt() ?? 0,
        threeW: (r['three_w'] as num?)?.toInt() ?? 0,
        fourW: (r['four_w'] as num?)?.toInt() ?? 0,
        fiveW: (r['five_w'] as num?)?.toInt() ?? 0,
        catches: (r['catches'] as num?)?.toInt() ?? 0,
        stumpings: (r['stumpings'] as num?)?.toInt() ?? 0,
        runOuts: (r['run_outs'] as num?)?.toInt() ?? 0,
        potmCount: (r['potm_count'] as num?)?.toInt() ?? 0,
        totalMatchRating: (r['total_match_rating'] as num?)?.toDouble() ?? 0.0,
        totalPottRating: (r['total_pott_rating'] as num?)?.toDouble() ?? 0.0,
      );
    }).toList();

    // 2. Five single-innings/single-match Top-100 queries directly in SQLite
    final innSrMinBalls = switch (filter.format) {
      CricketFormat.odi => 25,
      CricketFormat.test => 40,
      _ => 10,
    };

    StatEntry rowEntry(DbRow r, String c1, String c2, String c3) => StatEntry(
      entityId: (r['player_id'] as num).toInt(),
      isTeam: false,
      name: (r['player_name'] as String?) ?? 'Player',
      subtitle: (r['team_short'] as String?) ?? '',
      imagePath: r['player_photo'] as String?,
      jerseyNumber: (r['player_jersey'] as num?)?.toInt() ?? 0,
      col1: c1,
      col2: c2,
      col3: c3,
    );

    final hsRows = await db.rawQuery('''
      SELECT mps.player_id, p.name AS player_name, p.photo_path AS player_photo,
             p.jersey_number AS player_jersey, t.short_name AS team_short,
             ot.short_name AS opp_short, mps.runs_scored, mps.balls_faced, mps.is_not_out,
             MAX(
               mps.runs_scored * 100000
               + mps.is_not_out * 10000
               + CASE WHEN mps.balls_faced < 9999 THEN 9999 - mps.balls_faced ELSE 0 END
             ) AS sort_key
      FROM match_player_stats mps
      INNER JOIN matches m ON mps.match_id = m.id
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      INNER JOIN players p ON mps.player_id = p.id
      INNER JOIN teams t ON mps.team_id = t.id
      INNER JOIN teams ot ON mps.opponent_team_id = ot.id
      WHERE $whereSql AND mps.did_bat = 1
      GROUP BY mps.player_id
      ORDER BY sort_key DESC
      LIMIT $maxLeaderboardSize
    ''', args);

    final bestSrRows = await db.rawQuery(
      '''
      SELECT mps.player_id, p.name AS player_name, p.photo_path AS player_photo,
             p.jersey_number AS player_jersey, t.short_name AS team_short,
             ot.short_name AS opp_short, mps.runs_scored, mps.balls_faced, mps.is_not_out,
             (mps.runs_scored * 100.0 / mps.balls_faced) AS inn_sr,
             MAX((mps.runs_scored * 100.0 / mps.balls_faced) * 100000.0 + mps.runs_scored) AS sort_key
      FROM match_player_stats mps
      INNER JOIN matches m ON mps.match_id = m.id
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      INNER JOIN players p ON mps.player_id = p.id
      INNER JOIN teams t ON mps.team_id = t.id
      INNER JOIN teams ot ON mps.opponent_team_id = ot.id
      WHERE $whereSql AND mps.did_bat = 1 AND mps.balls_faced >= ?
      GROUP BY mps.player_id
      ORDER BY sort_key DESC
      LIMIT $maxLeaderboardSize
    ''',
      [...args, innSrMinBalls],
    );

    final bbiRows = await db.rawQuery('''
      SELECT mps.player_id, p.name AS player_name, p.photo_path AS player_photo,
             p.jersey_number AS player_jersey, t.short_name AS team_short,
             ot.short_name AS opp_short, mps.wickets_taken, mps.runs_conceded, mps.balls_bowled,
             MAX(
               mps.wickets_taken * 100000
               + CASE WHEN mps.runs_conceded < 9999 THEN 9999 - mps.runs_conceded ELSE 0 END
             ) AS sort_key
      FROM match_player_stats mps
      INNER JOIN matches m ON mps.match_id = m.id
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      INNER JOIN players p ON mps.player_id = p.id
      INNER JOIN teams t ON mps.team_id = t.id
      INNER JOIN teams ot ON mps.opponent_team_id = ot.id
      WHERE $whereSql AND mps.balls_bowled > 0
      GROUP BY mps.player_id
      ORDER BY sort_key DESC
      LIMIT $maxLeaderboardSize
    ''', args);

    final bestFieldRows = await db.rawQuery('''
      SELECT mps.player_id, p.name AS player_name, p.photo_path AS player_photo,
             p.jersey_number AS player_jersey, t.short_name AS team_short,
             ot.short_name AS opp_short, mps.catches, mps.stumpings, mps.run_outs,
             MAX(mps.catches + mps.stumpings + mps.run_outs) AS best_dis
      FROM match_player_stats mps
      INNER JOIN matches m ON mps.match_id = m.id
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      INNER JOIN players p ON mps.player_id = p.id
      INNER JOIN teams t ON mps.team_id = t.id
      INNER JOIN teams ot ON mps.opponent_team_id = ot.id
      WHERE $whereSql AND (mps.catches + mps.stumpings + mps.run_outs) > 0
      GROUP BY mps.player_id
      ORDER BY best_dis DESC
      LIMIT $maxLeaderboardSize
    ''', args);

    final bestImpactRows = await db.rawQuery('''
      SELECT mps.player_id, p.name AS player_name, p.photo_path AS player_photo,
             p.jersey_number AS player_jersey, t.short_name AS team_short,
             ot.short_name AS opp_short, mps.did_bat, mps.runs_scored, mps.balls_faced,
             mps.is_not_out, mps.balls_bowled, mps.wickets_taken, mps.runs_conceded,
             MAX(mps.match_rating) AS best_rtg
      FROM match_player_stats mps
      INNER JOIN matches m ON mps.match_id = m.id
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      INNER JOIN players p ON mps.player_id = p.id
      INNER JOIN teams t ON mps.team_id = t.id
      INNER JOIN teams ot ON mps.opponent_team_id = ot.id
      WHERE $whereSql
      GROUP BY mps.player_id
      ORDER BY best_rtg DESC
      LIMIT $maxLeaderboardSize
    ''', args);

    final isCouncilAllTime = filter.isAllTimeCouncil;

    final minBatInn = isCouncilAllTime ? 5 : 2;
    final minBatDis = isCouncilAllTime ? 3 : 1;
    final minBatBalls = switch (filter.format) {
      CricketFormat.odi => isCouncilAllTime ? 120 : 40,
      CricketFormat.test => isCouncilAllTime ? 150 : 60,
      _ => isCouncilAllTime ? 60 : 20,
    };
    final minBowlBalls = switch (filter.format) {
      CricketFormat.odi => isCouncilAllTime ? 180 : 60,
      CricketFormat.test => isCouncilAllTime ? 240 : 90,
      _ => isCouncilAllTime ? 72 : 24,
    };
    final minBowlWkts = isCouncilAllTime ? 5 : 2;

    StatEntry pEntry(_PlayerAgg p, String c1, String c2, String c3) {
      return StatEntry(
        entityId: p.playerId,
        isTeam: false,
        name: p.name,
        subtitle: p.latestTeamShort,
        imagePath: p.photoPath,
        jerseyNumber: p.jerseyNumber,
        col1: c1,
        col2: c2,
        col3: c3,
      );
    }

    List<_PlayerAgg> applyCutoff(
      List<_PlayerAgg> source,
      bool Function(_PlayerAgg) strictTest,
      bool Function(_PlayerAgg) relaxedTest,
      void Function(bool relaxed) onRelaxed,
    ) {
      final strict = source.where(strictTest).toList();
      if (strict.length >= 3) {
        onRelaxed(false);
        return strict;
      }
      final relaxed = source.where(relaxedTest).toList();
      onRelaxed(relaxed.length > strict.length);
      return relaxed;
    }

    List<StatEntry> top100(
      List<_PlayerAgg> list,
      int Function(_PlayerAgg a, _PlayerAgg b) compare,
      StatEntry Function(_PlayerAgg p) mapFn,
    ) {
      final copy = List<_PlayerAgg>.from(list)..sort(compare);
      return copy.take(maxLeaderboardSize).map(mapFn).toList();
    }

    final boards = <StatLeaderboard>[];

    // --- BATTING (14 Tabs) ---
    boards.add(
      StatLeaderboard(
        id: 'most_runs',
        title: 'Most Runs',
        category: 'Batting',
        col1Label: 'Runs',
        col2Label: 'Inn',
        col3Label: 'Avg',
        entries: top100(
          players.where((p) => p.runs > 0).toList(),
          (a, b) {
            final c = b.runs.compareTo(a.runs);
            return c != 0 ? c : b.batAvg.compareTo(a.batAvg);
          },
          (p) => pEntry(
            p,
            '${p.runs}',
            '${p.batInnings}',
            p.batAvg.toStringAsFixed(1),
          ),
        ),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'most_50s',
        title: 'Most 50s',
        category: 'Batting',
        col1Label: '50s',
        col2Label: 'Inn',
        col3Label: 'Runs',
        entries: top100(players.where((p) => p.fifties > 0).toList(), (a, b) {
          final c = b.fifties.compareTo(a.fifties);
          return c != 0 ? c : b.runs.compareTo(a.runs);
        }, (p) => pEntry(p, '${p.fifties}', '${p.batInnings}', '${p.runs}')),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'most_100s',
        title: 'Most 100s',
        category: 'Batting',
        col1Label: '100s',
        col2Label: 'Inn',
        col3Label: 'Runs',
        entries: top100(players.where((p) => p.hundreds > 0).toList(), (a, b) {
          final c = b.hundreds.compareTo(a.hundreds);
          return c != 0 ? c : b.runs.compareTo(a.runs);
        }, (p) => pEntry(p, '${p.hundreds}', '${p.batInnings}', '${p.runs}')),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'highest_score',
        title: 'Highest Score',
        category: 'Batting',
        col1Label: 'HS',
        col2Label: 'Balls',
        col3Label: 'Opp',
        entries: hsRows.map((r) {
          final runs = (r['runs_scored'] as num?)?.toInt() ?? 0;
          final balls = (r['balls_faced'] as num?)?.toInt() ?? 0;
          final notOut = ((r['is_not_out'] as num?)?.toInt() ?? 0) == 1;
          return rowEntry(
            r,
            '$runs${notOut ? '*' : ''}',
            '$balls',
            (r['opp_short'] as String?) ?? '',
          );
        }).toList(),
      ),
    );

    bool batAvgRelaxed = false;
    final batAvgPool = applyCutoff(
      players,
      (p) =>
          p.batInnings >= minBatInn &&
          (p.dismissals >= minBatDis || p.runs >= 100),
      (p) => p.batInnings >= 1 && p.runs > 0,
      (r) => batAvgRelaxed = r,
    );
    boards.add(
      StatLeaderboard(
        id: 'bat_avg',
        title: 'Batting Average',
        category: 'Batting',
        col1Label: 'Avg',
        col2Label: 'Inn',
        col3Label: 'Runs',
        cutoffNote: batAvgRelaxed
            ? 'Early stats — min $minBatInn inn cutoff relaxes until 3+ qualify'
            : 'Min $minBatInn innings & $minBatDis dismissal${minBatDis == 1 ? '' : 's'}',
        entries: top100(
          batAvgPool,
          (a, b) {
            final c = b.batAvg.compareTo(a.batAvg);
            return c != 0 ? c : b.runs.compareTo(a.runs);
          },
          (p) => pEntry(
            p,
            p.batAvg.toStringAsFixed(1),
            '${p.batInnings}',
            '${p.runs}',
          ),
        ),
      ),
    );

    bool batSrRelaxed = false;
    final batSrPool = applyCutoff(
      players,
      (p) => p.ballsFaced >= minBatBalls,
      (p) => p.ballsFaced >= 6,
      (r) => batSrRelaxed = r,
    );
    boards.add(
      StatLeaderboard(
        id: 'bat_sr',
        title: 'Batting Strike Rate',
        category: 'Batting',
        col1Label: 'SR',
        col2Label: 'Balls',
        col3Label: 'Runs',
        cutoffNote: batSrRelaxed
            ? 'Early stats — min $minBatBalls balls cutoff relaxes until 3+ qualify'
            : 'Min $minBatBalls balls faced',
        entries: top100(
          batSrPool,
          (a, b) {
            final c = b.batSr.compareTo(a.batSr);
            return c != 0 ? c : b.runs.compareTo(a.runs);
          },
          (p) => pEntry(
            p,
            p.batSr.toStringAsFixed(1),
            '${p.ballsFaced}',
            '${p.runs}',
          ),
        ),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'most_sixes',
        title: 'Most Sixes',
        category: 'Batting',
        col1Label: '6s',
        col2Label: 'Inn',
        col3Label: 'Runs',
        entries: top100(players.where((p) => p.sixes > 0).toList(), (a, b) {
          final c = b.sixes.compareTo(a.sixes);
          return c != 0 ? c : a.ballsFaced.compareTo(b.ballsFaced);
        }, (p) => pEntry(p, '${p.sixes}', '${p.batInnings}', '${p.runs}')),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'most_fours',
        title: 'Most Fours',
        category: 'Batting',
        col1Label: '4s',
        col2Label: 'Inn',
        col3Label: 'Runs',
        entries: top100(players.where((p) => p.fours > 0).toList(), (a, b) {
          final c = b.fours.compareTo(a.fours);
          return c != 0 ? c : a.ballsFaced.compareTo(b.ballsFaced);
        }, (p) => pEntry(p, '${p.fours}', '${p.batInnings}', '${p.runs}')),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'most_boundaries',
        title: 'Most Boundaries',
        category: 'Batting',
        col1Label: '4s+6s',
        col2Label: '4s',
        col3Label: '6s',
        entries: top100(
          players.where((p) => p.totalBoundaries > 0).toList(),
          (a, b) {
            final c = b.totalBoundaries.compareTo(a.totalBoundaries);
            return c != 0 ? c : b.sixes.compareTo(a.sixes);
          },
          (p) => pEntry(p, '${p.totalBoundaries}', '${p.fours}', '${p.sixes}'),
        ),
      ),
    );

    bool bdryPctRelaxed = false;
    final bdryPctPool = applyCutoff(
      players,
      (p) => p.ballsFaced >= minBatBalls && p.runs > 0,
      (p) => p.ballsFaced >= 6 && p.runs > 0,
      (r) => bdryPctRelaxed = r,
    );
    boards.add(
      StatLeaderboard(
        id: 'boundary_pct',
        title: 'Boundary %',
        category: 'Batting',
        col1Label: 'Bdry%',
        col2Label: 'Bdry R',
        col3Label: 'Runs',
        cutoffNote: bdryPctRelaxed
            ? 'Early stats — min $minBatBalls balls cutoff relaxes until 3+ qualify'
            : 'Min $minBatBalls balls faced',
        entries: top100(
          bdryPctPool,
          (a, b) {
            final c = b.boundaryPct.compareTo(a.boundaryPct);
            return c != 0 ? c : b.runs.compareTo(a.runs);
          },
          (p) => pEntry(
            p,
            '${p.boundaryPct.toStringAsFixed(1)}%',
            '${p.boundaryRuns}',
            '${p.runs}',
          ),
        ),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'most_30s',
        title: 'Most 30+ Scores',
        category: 'Batting',
        col1Label: '30+',
        col2Label: 'Inn',
        col3Label: 'Runs',
        entries: top100(players.where((p) => p.thirties > 0).toList(), (a, b) {
          final c = b.thirties.compareTo(a.thirties);
          return c != 0 ? c : b.runs.compareTo(a.runs);
        }, (p) => pEntry(p, '${p.thirties}', '${p.batInnings}', '${p.runs}')),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'best_inn_sr',
        title: 'Best Innings SR',
        category: 'Batting',
        col1Label: 'SR',
        col2Label: 'Score',
        col3Label: 'Opp',
        cutoffNote: 'Min $innSrMinBalls balls faced in an innings',
        entries: bestSrRows.map((r) {
          final sr = (r['inn_sr'] as num?)?.toDouble() ?? 0.0;
          final runs = (r['runs_scored'] as num?)?.toInt() ?? 0;
          final balls = (r['balls_faced'] as num?)?.toInt() ?? 0;
          final notOut = ((r['is_not_out'] as num?)?.toInt() ?? 0) == 1;
          return rowEntry(
            r,
            sr.toStringAsFixed(1),
            '$runs${notOut ? '*' : ''}($balls)',
            (r['opp_short'] as String?) ?? '',
          );
        }).toList(),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'most_not_outs',
        title: 'Most Not Outs',
        category: 'Batting',
        col1Label: 'NO',
        col2Label: 'Inn',
        col3Label: 'Avg',
        entries: top100(
          players.where((p) => p.notOuts > 0).toList(),
          (a, b) {
            final c = b.notOuts.compareTo(a.notOuts);
            return c != 0 ? c : b.runs.compareTo(a.runs);
          },
          (p) => pEntry(
            p,
            '${p.notOuts}',
            '${p.batInnings}',
            p.batAvg.toStringAsFixed(1),
          ),
        ),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'most_ducks',
        title: 'Most Ducks',
        category: 'Batting',
        col1Label: 'Ducks',
        col2Label: 'Inn',
        col3Label: 'Runs',
        entries: top100(players.where((p) => p.ducks > 0).toList(), (a, b) {
          final c = b.ducks.compareTo(a.ducks);
          return c != 0 ? c : a.batInnings.compareTo(b.batInnings);
        }, (p) => pEntry(p, '${p.ducks}', '${p.batInnings}', '${p.runs}')),
      ),
    );

    // --- BOWLING (11 Tabs) ---
    boards.add(
      StatLeaderboard(
        id: 'most_wickets',
        title: 'Most Wickets',
        category: 'Bowling',
        col1Label: 'Wkts',
        col2Label: 'Inn',
        col3Label: 'Eco',
        entries: top100(
          players.where((p) => p.wickets > 0).toList(),
          (a, b) {
            final c = b.wickets.compareTo(a.wickets);
            return c != 0 ? c : a.bowlEco.compareTo(b.bowlEco);
          },
          (p) => pEntry(
            p,
            '${p.wickets}',
            '${p.bowlInnings}',
            p.bowlEco.toStringAsFixed(2),
          ),
        ),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'three_w_hauls',
        title: '3-Wicket Hauls',
        category: 'Bowling',
        col1Label: '3W+',
        col2Label: 'Inn',
        col3Label: 'Wkts',
        entries: top100(players.where((p) => p.threeW > 0).toList(), (a, b) {
          final c = b.threeW.compareTo(a.threeW);
          return c != 0 ? c : b.wickets.compareTo(a.wickets);
        }, (p) => pEntry(p, '${p.threeW}', '${p.bowlInnings}', '${p.wickets}')),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'four_w_hauls',
        title: '4-Wicket Hauls',
        category: 'Bowling',
        col1Label: '4W+',
        col2Label: 'Inn',
        col3Label: 'Wkts',
        entries: top100(players.where((p) => p.fourW > 0).toList(), (a, b) {
          final c = b.fourW.compareTo(a.fourW);
          return c != 0 ? c : b.wickets.compareTo(a.wickets);
        }, (p) => pEntry(p, '${p.fourW}', '${p.bowlInnings}', '${p.wickets}')),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'five_w_hauls',
        title: '5-Wicket Hauls',
        category: 'Bowling',
        col1Label: '5W+',
        col2Label: 'Inn',
        col3Label: 'Wkts',
        entries: top100(players.where((p) => p.fiveW > 0).toList(), (a, b) {
          final c = b.fiveW.compareTo(a.fiveW);
          return c != 0 ? c : b.wickets.compareTo(a.wickets);
        }, (p) => pEntry(p, '${p.fiveW}', '${p.bowlInnings}', '${p.wickets}')),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'best_bowling',
        title: 'Best Bowling (BBI)',
        category: 'Bowling',
        col1Label: 'BBI',
        col2Label: 'Ov',
        col3Label: 'Opp',
        entries: bbiRows.map((r) {
          final w = (r['wickets_taken'] as num?)?.toInt() ?? 0;
          final rc = (r['runs_conceded'] as num?)?.toInt() ?? 0;
          final bb = (r['balls_bowled'] as num?)?.toInt() ?? 0;
          return rowEntry(
            r,
            '$w/$rc',
            _oversFmt(bb),
            (r['opp_short'] as String?) ?? '',
          );
        }).toList(),
      ),
    );

    bool bowlAvgRelaxed = false;
    final bowlAvgPool = applyCutoff(
      players,
      (p) => p.wickets >= minBowlWkts,
      (p) => p.wickets >= 1,
      (r) => bowlAvgRelaxed = r,
    );
    boards.add(
      StatLeaderboard(
        id: 'bowl_avg',
        title: 'Bowling Average',
        category: 'Bowling',
        col1Label: 'Avg',
        col2Label: 'Wkts',
        col3Label: 'Runs',
        cutoffNote: bowlAvgRelaxed
            ? 'Early stats — min $minBowlWkts wickets cutoff relaxes until 3+ qualify'
            : 'Min $minBowlWkts wickets',
        entries: top100(
          bowlAvgPool,
          (a, b) {
            final c = a.bowlAvg.compareTo(b.bowlAvg);
            return c != 0 ? c : b.wickets.compareTo(a.wickets);
          },
          (p) => pEntry(
            p,
            p.bowlAvg.toStringAsFixed(1),
            '${p.wickets}',
            '${p.runsConceded}',
          ),
        ),
      ),
    );

    bool ecoRelaxed = false;
    final ecoPool = applyCutoff(
      players,
      (p) => p.ballsBowled >= minBowlBalls,
      (p) => p.ballsBowled >= 6,
      (r) => ecoRelaxed = r,
    );
    boards.add(
      StatLeaderboard(
        id: 'best_economy',
        title: 'Best Economy',
        category: 'Bowling',
        col1Label: 'Eco',
        col2Label: 'Ov',
        col3Label: 'Wkts',
        cutoffNote: ecoRelaxed
            ? 'Early stats — min ${minBowlBalls ~/ 6} overs cutoff relaxes until 3+ qualify'
            : 'Min ${minBowlBalls ~/ 6} overs bowled',
        entries: top100(
          ecoPool,
          (a, b) {
            final c = a.bowlEco.compareTo(b.bowlEco);
            return c != 0 ? c : b.ballsBowled.compareTo(a.ballsBowled);
          },
          (p) => pEntry(
            p,
            p.bowlEco.toStringAsFixed(2),
            _oversFmt(p.ballsBowled),
            '${p.wickets}',
          ),
        ),
      ),
    );

    bool bowlSrRelaxed = false;
    final bowlSrPool = applyCutoff(
      players,
      (p) => p.wickets >= minBowlWkts,
      (p) => p.wickets >= 1,
      (r) => bowlSrRelaxed = r,
    );
    boards.add(
      StatLeaderboard(
        id: 'bowl_sr',
        title: 'Bowling Strike Rate',
        category: 'Bowling',
        col1Label: 'SR',
        col2Label: 'Ov',
        col3Label: 'Wkts',
        cutoffNote: bowlSrRelaxed
            ? 'Early stats — min $minBowlWkts wickets cutoff relaxes until 3+ qualify'
            : 'Min $minBowlWkts wickets',
        entries: top100(
          bowlSrPool,
          (a, b) {
            final c = a.bowlSr.compareTo(b.bowlSr);
            return c != 0 ? c : b.wickets.compareTo(a.wickets);
          },
          (p) => pEntry(
            p,
            p.bowlSr.toStringAsFixed(1),
            _oversFmt(p.ballsBowled),
            '${p.wickets}',
          ),
        ),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'most_maidens',
        title: 'Most Maidens',
        category: 'Bowling',
        col1Label: 'Mdns',
        col2Label: 'Ov',
        col3Label: 'Eco',
        entries: top100(
          players.where((p) => p.maidens > 0).toList(),
          (a, b) {
            final c = b.maidens.compareTo(a.maidens);
            return c != 0 ? c : a.bowlEco.compareTo(b.bowlEco);
          },
          (p) => pEntry(
            p,
            '${p.maidens}',
            _oversFmt(p.ballsBowled),
            p.bowlEco.toStringAsFixed(2),
          ),
        ),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'most_dots',
        title: 'Most Dot Balls',
        category: 'Bowling',
        col1Label: 'Dots',
        col2Label: 'Ov',
        col3Label: 'Dot%',
        entries: top100(
          players.where((p) => p.dotsBowled > 0).toList(),
          (a, b) {
            final c = b.dotsBowled.compareTo(a.dotsBowled);
            return c != 0 ? c : b.bowlDotPct.compareTo(a.bowlDotPct);
          },
          (p) => pEntry(
            p,
            '${p.dotsBowled}',
            _oversFmt(p.ballsBowled),
            '${p.bowlDotPct.toStringAsFixed(0)}%',
          ),
        ),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'most_overs',
        title: 'Most Overs Bowled',
        category: 'Bowling',
        col1Label: 'Ov',
        col2Label: 'Inn',
        col3Label: 'Wkts',
        entries: top100(
          players.where((p) => p.ballsBowled > 0).toList(),
          (a, b) {
            final c = b.ballsBowled.compareTo(a.ballsBowled);
            return c != 0 ? c : b.wickets.compareTo(a.wickets);
          },
          (p) => pEntry(
            p,
            _oversFmt(p.ballsBowled),
            '${p.bowlInnings}',
            '${p.wickets}',
          ),
        ),
      ),
    );

    // --- FIELDING (5 Tabs) ---
    boards.add(
      StatLeaderboard(
        id: 'most_catches',
        title: 'Most Catches',
        category: 'Fielding',
        col1Label: 'Ct',
        col2Label: 'Mat',
        col3Label: 'Ct/M',
        entries: top100(
          players.where((p) => p.catches > 0).toList(),
          (a, b) {
            final c = b.catches.compareTo(a.catches);
            return c != 0 ? c : a.matches.compareTo(b.matches);
          },
          (p) => pEntry(
            p,
            '${p.catches}',
            '${p.matches}',
            (p.matches > 0 ? p.catches / p.matches : 0.0).toStringAsFixed(2),
          ),
        ),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'most_stumpings',
        title: 'Most Stumpings',
        category: 'Fielding',
        col1Label: 'St',
        col2Label: 'Mat',
        col3Label: 'Dis',
        entries: top100(
          players.where((p) => p.stumpings > 0).toList(),
          (a, b) {
            final c = b.stumpings.compareTo(a.stumpings);
            return c != 0 ? c : a.matches.compareTo(b.matches);
          },
          (p) => pEntry(
            p,
            '${p.stumpings}',
            '${p.matches}',
            '${p.totalFieldDismissals}',
          ),
        ),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'most_run_outs',
        title: 'Most Run Outs',
        category: 'Fielding',
        col1Label: 'RO',
        col2Label: 'Mat',
        col3Label: 'Dis',
        entries: top100(
          players.where((p) => p.runOuts > 0).toList(),
          (a, b) {
            final c = b.runOuts.compareTo(a.runOuts);
            return c != 0 ? c : a.matches.compareTo(b.matches);
          },
          (p) => pEntry(
            p,
            '${p.runOuts}',
            '${p.matches}',
            '${p.totalFieldDismissals}',
          ),
        ),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'total_dismissals',
        title: 'Total Dismissals',
        category: 'Fielding',
        col1Label: 'Dis',
        col2Label: 'Ct',
        col3Label: 'St+RO',
        entries: top100(
          players.where((p) => p.totalFieldDismissals > 0).toList(),
          (a, b) => b.totalFieldDismissals.compareTo(a.totalFieldDismissals),
          (p) => pEntry(
            p,
            '${p.totalFieldDismissals}',
            '${p.catches}',
            '${p.stumpings + p.runOuts}',
          ),
        ),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'best_field_match',
        title: 'Best Fielding (Match)',
        category: 'Fielding',
        col1Label: 'Dis',
        col2Label: 'Type',
        col3Label: 'Opp',
        entries: bestFieldRows.map((r) {
          final ct = (r['catches'] as num?)?.toInt() ?? 0;
          final st = (r['stumpings'] as num?)?.toInt() ?? 0;
          final ro = (r['run_outs'] as num?)?.toInt() ?? 0;
          final parts = <String>[];
          if (ct > 0) parts.add('${ct}c');
          if (st > 0) parts.add('${st}st');
          if (ro > 0) parts.add('${ro}ro');
          return rowEntry(
            r,
            '${ct + st + ro}',
            parts.join(' '),
            (r['opp_short'] as String?) ?? '',
          );
        }).toList(),
      ),
    );

    // --- IMPACT & AWARDS (3 Tabs) ---
    boards.add(
      StatLeaderboard(
        id: 'most_matches',
        title: 'Most Matches',
        category: 'Impact',
        col1Label: 'Mat',
        col2Label: 'Runs',
        col3Label: 'Wkts',
        entries: top100(players, (a, b) {
          final c = b.matches.compareTo(a.matches);
          return c != 0 ? c : b.runs.compareTo(a.runs);
        }, (p) => pEntry(p, '${p.matches}', '${p.runs}', '${p.wickets}')),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'most_potm',
        title: 'Most POTM Awards',
        category: 'Impact',
        col1Label: 'POTM',
        col2Label: 'Mat',
        col3Label: 'Avg Rtg',
        entries: top100(
          players.where((p) => p.potmCount > 0).toList(),
          (a, b) {
            final c = b.potmCount.compareTo(a.potmCount);
            return c != 0 ? c : b.avgMatchRating.compareTo(a.avgMatchRating);
          },
          (p) => pEntry(
            p,
            '${p.potmCount}',
            '${p.matches}',
            p.avgMatchRating.toStringAsFixed(1),
          ),
        ),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'best_match_impact',
        title: 'Best Match Impact',
        category: 'Impact',
        col1Label: 'Rtg',
        col2Label: 'Perf',
        col3Label: 'Opp',
        entries: bestImpactRows.map((r) {
          final rtg = (r['best_rtg'] as num?)?.toDouble() ?? 0.0;
          final didBat = ((r['did_bat'] as num?)?.toInt() ?? 0) == 1;
          final runs = (r['runs_scored'] as num?)?.toInt() ?? 0;
          final ballsF = (r['balls_faced'] as num?)?.toInt() ?? 0;
          final notOut = ((r['is_not_out'] as num?)?.toInt() ?? 0) == 1;
          final ballsB = (r['balls_bowled'] as num?)?.toInt() ?? 0;
          final wkts = (r['wickets_taken'] as num?)?.toInt() ?? 0;
          final runsC = (r['runs_conceded'] as num?)?.toInt() ?? 0;
          final perfParts = <String>[];
          if (didBat) perfParts.add('$runs${notOut ? '*' : ''}($ballsF)');
          if (ballsB > 0) perfParts.add('$wkts/$runsC');
          return rowEntry(
            r,
            rtg.toStringAsFixed(0),
            perfParts.isEmpty ? 'Field' : perfParts.join(' & '),
            (r['opp_short'] as String?) ?? '',
          );
        }).toList(),
      ),
    );

    // --- RANKINGS / RATINGS (Pinned at the End) ---
    if (filter.scope == StatsScope.council && filter.councilId != null) {
      final ratingFmt = filter.format ?? CricketFormat.t20;
      if (filter.year == null) {
        boards.addAll(
          await _loadCouncilPlayerRankings(
            councilId: filter.councilId!,
            format: ratingFmt,
          ),
        );
      } else {
        // Compute exact Year Batting & Bowling split ratings only for the selected single year
        final yearSplitRows = await db.rawQuery('''
          SELECT mps.player_id, mps.did_bat, mps.runs_scored, mps.balls_faced,
                 mps.fours, mps.sixes, mps.is_not_out, mps.balls_bowled,
                 mps.maidens, mps.runs_conceded, mps.wickets_taken,
                 mps.catches, mps.stumpings, mps.run_outs,
                 m.format AS match_format, m.match_stage
          FROM match_player_stats mps
          INNER JOIN matches m ON mps.match_id = m.id
          INNER JOIN tournament_editions te ON m.edition_id = te.id
          INNER JOIN competitions c ON te.competition_id = c.id
          WHERE $whereSql
        ''', args);

        final Map<int, _PlayerAgg> byId = {
          for (final p in players) p.playerId: p,
        };
        for (final r in yearSplitRows) {
          final agg = byId[(r['player_id'] as num).toInt()];
          if (agg == null) continue;
          final didBat = ((r['did_bat'] as num?)?.toInt() ?? 0) == 1;
          final ballsB = (r['balls_bowled'] as num?)?.toInt() ?? 0;
          final split = RatingEngine.calculateMatchRating(
            format: CricketFormat.fromString(
              (r['match_format'] as String?) ?? 't20',
            ),
            didBat: didBat,
            runs: (r['runs_scored'] as num?)?.toInt() ?? 0,
            ballsFaced: (r['balls_faced'] as num?)?.toInt() ?? 0,
            fours: (r['fours'] as num?)?.toInt() ?? 0,
            sixes: (r['sixes'] as num?)?.toInt() ?? 0,
            isOut: didBat && (((r['is_not_out'] as num?)?.toInt() ?? 0) != 1),
            ballsBowled: ballsB,
            maidens: (r['maidens'] as num?)?.toInt() ?? 0,
            runsConceded: (r['runs_conceded'] as num?)?.toInt() ?? 0,
            wickets: (r['wickets_taken'] as num?)?.toInt() ?? 0,
            catches: (r['catches'] as num?)?.toInt() ?? 0,
            stumpings: (r['stumpings'] as num?)?.toInt() ?? 0,
            runOuts: (r['run_outs'] as num?)?.toInt() ?? 0,
          );
          final stMult = RatingEngine.stageMultiplier(
            MatchStage.fromString((r['match_stage'] as String?) ?? 'match'),
          );
          if (didBat) agg.yearBatRating += split.battingPoints * stMult;
          if (ballsB > 0) agg.yearBowlRating += split.bowlingPoints * stMult;
        }

        boards.addAll([
          StatLeaderboard(
            id: 'year_mvp_rating',
            title: 'Year MVP Rating',
            category: 'Rankings',
            col1Label: 'MVP',
            col2Label: 'Mat',
            col3Label: 'Avg',
            cutoffNote:
                '${filter.year} ${ratingFmt.label} Overall Impact (Cricketer of the Year race)',
            entries: top100(
              players,
              (a, b) => b.totalPottRating.compareTo(a.totalPottRating),
              (p) => pEntry(
                p,
                p.totalPottRating.toStringAsFixed(0),
                '${p.matches}',
                p.avgMatchRating.toStringAsFixed(1),
              ),
            ),
          ),
          StatLeaderboard(
            id: 'year_bat_rating',
            title: 'Year Batting Rating',
            category: 'Rankings',
            col1Label: 'Rating',
            col2Label: 'Inn',
            col3Label: 'Runs',
            cutoffNote:
                '${filter.year} ${ratingFmt.label} Batting Impact (Batter of the Year race)',
            entries: top100(
              players.where((p) => p.batInnings > 0).toList(),
              (a, b) {
                final c = b.yearBatRating.compareTo(a.yearBatRating);
                return c != 0 ? c : b.runs.compareTo(a.runs);
              },
              (p) => pEntry(
                p,
                p.yearBatRating.toStringAsFixed(0),
                '${p.batInnings}',
                '${p.runs}',
              ),
            ),
          ),
          StatLeaderboard(
            id: 'year_bowl_rating',
            title: 'Year Bowling Rating',
            category: 'Rankings',
            col1Label: 'Rating',
            col2Label: 'Inn',
            col3Label: 'Wkts',
            cutoffNote:
                '${filter.year} ${ratingFmt.label} Bowling Impact (Bowler of the Year race)',
            entries: top100(
              players.where((p) => p.bowlInnings > 0).toList(),
              (a, b) {
                final c = b.yearBowlRating.compareTo(a.yearBowlRating);
                return c != 0 ? c : b.wickets.compareTo(a.wickets);
              },
              (p) => pEntry(
                p,
                p.yearBowlRating.toStringAsFixed(0),
                '${p.bowlInnings}',
                '${p.wickets}',
              ),
            ),
          ),
        ]);
      }
    } else if (filter.scope == StatsScope.tournament) {
      boards.add(
        StatLeaderboard(
          id: 'pott_ratings',
          title: 'POTT Ratings',
          category: 'Rankings',
          col1Label: 'POTT',
          col2Label: 'Mat',
          col3Label: 'Avg Rtg',
          entries: top100(
            players,
            (a, b) => b.totalPottRating.compareTo(a.totalPottRating),
            (p) => pEntry(
              p,
              p.totalPottRating.toStringAsFixed(0),
              '${p.matches}',
              p.avgMatchRating.toStringAsFixed(1),
            ),
          ),
        ),
      );
    } else if (filter.scope == StatsScope.team) {
      boards.add(
        StatLeaderboard(
          id: 'team_star_ratings',
          title: 'Team Star Ratings',
          category: 'Rankings',
          col1Label: 'Rating',
          col2Label: 'Mat',
          col3Label: 'Avg Rtg',
          entries: top100(
            players,
            (a, b) => b.teamStarScore.compareTo(a.teamStarScore),
            (p) => pEntry(
              p,
              p.teamStarScore.toStringAsFixed(0),
              '${p.matches}',
              p.avgMatchRating.toStringAsFixed(1),
            ),
          ),
        ),
      );
    }

    return boards;
  }

  static Future<List<StatLeaderboard>> _loadCouncilPlayerRankings({
    required int councilId,
    required CricketFormat format,
  }) async {
    final db = await DatabaseHelper.instance.database;

    Future<List<StatEntry>> fetchCategory(String category) async {
      final rows = await db.rawQuery(
        '''
        SELECT cr.entity_id, cr.rating, cr.peak_rating, cr.matches_counted,
               p.name, p.photo_path, p.jersey_number,
               (
                 SELECT t.short_name
                 FROM match_player_stats mps2
                 INNER JOIN teams t ON mps2.team_id = t.id
                 WHERE mps2.player_id = p.id
                 ORDER BY mps2.id DESC
                 LIMIT 1
               ) AS team_short
        FROM council_ratings cr
        INNER JOIN players p ON cr.entity_id = p.id
        WHERE cr.council_id = ?
          AND cr.format = ?
          AND cr.category = ?
        ORDER BY cr.rating DESC
        LIMIT ?
      ''',
        [councilId, format.name, category, maxLeaderboardSize],
      );

      return rows.map((r) {
        return StatEntry(
          entityId: (r['entity_id'] as num).toInt(),
          isTeam: false,
          name: (r['name'] as String?) ?? 'Player',
          subtitle: (r['team_short'] as String?) ?? format.label,
          imagePath: r['photo_path'] as String?,
          jerseyNumber: (r['jersey_number'] as num?)?.toInt() ?? 0,
          col1: ((r['rating'] as num?)?.toDouble() ?? 0.0).toStringAsFixed(0),
          col2: ((r['peak_rating'] as num?)?.toDouble() ?? 0.0).toStringAsFixed(
            0,
          ),
          col3: '${(r['matches_counted'] as num?)?.toInt() ?? 0}',
        );
      }).toList();
    }

    // All-Rounder shows Rating | Bat | Bowl
    final arRows = await db.rawQuery(
      '''
      SELECT cr.entity_id, cr.rating,
             COALESCE(bat.rating, 0) AS bat_rating,
             COALESCE(bowl.rating, 0) AS bowl_rating,
             p.name, p.photo_path, p.jersey_number,
             (
               SELECT t.short_name
               FROM match_player_stats mps2
               INNER JOIN teams t ON mps2.team_id = t.id
               WHERE mps2.player_id = p.id
               ORDER BY mps2.id DESC
               LIMIT 1
             ) AS team_short
      FROM council_ratings cr
      INNER JOIN players p ON cr.entity_id = p.id
      LEFT JOIN council_ratings bat
        ON bat.council_id = cr.council_id AND bat.format = cr.format
        AND bat.category = 'batting' AND bat.entity_id = cr.entity_id
      LEFT JOIN council_ratings bowl
        ON bowl.council_id = cr.council_id AND bowl.format = cr.format
        AND bowl.category = 'bowling' AND bowl.entity_id = cr.entity_id
      WHERE cr.council_id = ?
        AND cr.format = ?
        AND cr.category = 'all_rounder'
      ORDER BY cr.rating DESC
      LIMIT ?
    ''',
      [councilId, format.name, maxLeaderboardSize],
    );

    final arEntries = arRows.map((r) {
      return StatEntry(
        entityId: (r['entity_id'] as num).toInt(),
        isTeam: false,
        name: (r['name'] as String?) ?? 'Player',
        subtitle: (r['team_short'] as String?) ?? format.label,
        imagePath: r['photo_path'] as String?,
        jerseyNumber: (r['jersey_number'] as num?)?.toInt() ?? 0,
        col1: ((r['rating'] as num?)?.toDouble() ?? 0.0).toStringAsFixed(0),
        col2: ((r['bat_rating'] as num?)?.toDouble() ?? 0.0).toStringAsFixed(0),
        col3: ((r['bowl_rating'] as num?)?.toDouble() ?? 0.0).toStringAsFixed(
          0,
        ),
      );
    }).toList();

    return [
      StatLeaderboard(
        id: 'icc_batting_rankings',
        title: 'Batting Rankings',
        category: 'Rankings',
        col1Label: 'Rating',
        col2Label: 'Peak',
        col3Label: 'Mat',
        cutoffNote: 'ICC-Style ${format.label} Rankings (0–1000 scale)',
        entries: await fetchCategory('batting'),
      ),
      StatLeaderboard(
        id: 'icc_bowling_rankings',
        title: 'Bowling Rankings',
        category: 'Rankings',
        col1Label: 'Rating',
        col2Label: 'Peak',
        col3Label: 'Mat',
        cutoffNote: 'ICC-Style ${format.label} Rankings (0–1000 scale)',
        entries: await fetchCategory('bowling'),
      ),
      StatLeaderboard(
        id: 'icc_allrounder_rankings',
        title: 'All-Rounder Rankings',
        category: 'Rankings',
        col1Label: 'Rating',
        col2Label: 'Bat',
        col3Label: 'Bowl',
        cutoffNote: 'ICC Formula: (Batting × Bowling) ÷ 1000',
        entries: arEntries,
      ),
    ];
  }

  // ===========================================================================
  // TEAM LEADERBOARDS (ALL 22 TABS)
  // ===========================================================================
  static Future<List<StatLeaderboard>> loadTeamLeaderboards(
    StatsFilter filter,
  ) async {
    final db = await DatabaseHelper.instance.database;

    final whereParts = <String>["m.status IN ('completed', 'abandoned')"];
    final args = <Object?>[];

    if (filter.councilId != null) {
      whereParts.add('c.council_id = ?');
      args.add(filter.councilId);
    }
    if (filter.editionId != null) {
      whereParts.add('m.edition_id = ?');
      args.add(filter.editionId);
    }
    if (filter.format != null) {
      whereParts.add('m.format = ?');
      args.add(filter.format!.name);
    }
    if (filter.year != null) {
      whereParts.add('m.year = ?');
      args.add(filter.year);
    }

    final stageSql = _buildStageWhereClause(filter.stageFilter);

    final matchRows = await db.rawQuery('''
      SELECT m.id, m.edition_id, m.team_a_id, m.team_b_id, m.overs_limit,
             m.status, m.result_type, m.winner_team_id,
             ta.name AS team_a_name, ta.short_name AS team_a_short, ta.logo_path AS team_a_logo,
             tb.name AS team_b_name, tb.short_name AS team_b_short, tb.logo_path AS team_b_logo
      FROM matches m
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      INNER JOIN teams ta ON m.team_a_id = ta.id
      INNER JOIN teams tb ON m.team_b_id = tb.id
      WHERE ${whereParts.join(' AND ')}$stageSql
      ORDER BY COALESCE(m.completed_at, m.created_at) ASC, m.id ASC
    ''', args);

    final innRows = await db.rawQuery('''
      SELECT mi.match_id, mi.innings_number, mi.batting_team_id, mi.bowling_team_id,
             mi.runs, mi.wickets, mi.balls_bowled, mi.is_all_out
      FROM match_innings mi
      INNER JOIN matches m ON mi.match_id = m.id
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      WHERE ${whereParts.join(' AND ')}$stageSql
        AND mi.is_super_over = 0
      ORDER BY mi.match_id ASC, mi.innings_number ASC
    ''', args);

    final Map<int, DbRowList> inningsByMatch = {};
    for (final ir in innRows) {
      final mid = (ir['match_id'] as num).toInt();
      inningsByMatch.putIfAbsent(mid, () => <DbRow>[]).add(ir);
    }

    final boundaryRows = await db.rawQuery('''
      SELECT mps.team_id,
             COALESCE(SUM(mps.sixes), 0) AS total_sixes,
             COALESCE(SUM(mps.fours), 0) AS total_fours
      FROM match_player_stats mps
      INNER JOIN matches m ON mps.match_id = m.id
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      WHERE ${whereParts.join(' AND ')}$stageSql
      GROUP BY mps.team_id
    ''', args);

    final Map<int, _TeamAgg> byTeam = {};

    _TeamAgg getTeam(int id, String name, String short, String? logo) {
      return byTeam.putIfAbsent(
        id,
        () =>
            _TeamAgg(teamId: id, name: name, shortName: short, logoPath: logo),
      );
    }

    final bigTotalThreshold = switch (filter.format) {
      CricketFormat.odi => 300,
      CricketFormat.test => 400,
      _ => 200,
    };

    for (final m in matchRows) {
      final matchId = (m['id'] as num).toInt();
      final editionId = (m['edition_id'] as num).toInt();
      final teamAId = (m['team_a_id'] as num).toInt();
      final teamBId = (m['team_b_id'] as num).toInt();
      final oversLimit = (m['overs_limit'] as num?)?.toInt();
      final status = (m['status'] as String?) ?? '';
      final resultType = m['result_type'] as String?;
      final winnerId = (m['winner_team_id'] as num?)?.toInt();

      final a = getTeam(
        teamAId,
        (m['team_a_name'] as String?) ?? '',
        (m['team_a_short'] as String?) ?? '',
        m['team_a_logo'] as String?,
      );
      final b = getTeam(
        teamBId,
        (m['team_b_name'] as String?) ?? '',
        (m['team_b_short'] as String?) ?? '',
        m['team_b_logo'] as String?,
      );

      a.matches++;
      b.matches++;
      a.editionIds.add(editionId);
      b.editionIds.add(editionId);

      if (status == 'abandoned' || resultType == 'no_result') {
        a.noResult++;
        b.noResult++;
      } else if (winnerId == null || resultType == 'tie') {
        a.tied++;
        b.tied++;
        a.currentWinStreak = 0;
        b.currentWinStreak = 0;
      } else if (winnerId == teamAId) {
        a.won++;
        b.lost++;
        if (resultType == 'super_over') a.superOverWins++;
        a.currentWinStreak++;
        if (a.currentWinStreak > a.longestWinStreak) {
          a.longestWinStreak = a.currentWinStreak;
        }
        b.currentWinStreak = 0;
      } else if (winnerId == teamBId) {
        b.won++;
        a.lost++;
        if (resultType == 'super_over') b.superOverWins++;
        b.currentWinStreak++;
        if (b.currentWinStreak > b.longestWinStreak) {
          b.longestWinStreak = b.currentWinStreak;
        }
        a.currentWinStreak = 0;
      }

      final inns = inningsByMatch[matchId] ?? const [];
      for (int i = 0; i < inns.length; i++) {
        final inn = inns[i];
        final batId = (inn['batting_team_id'] as num).toInt();
        final bowlId = (inn['bowling_team_id'] as num).toInt();
        final runs = (inn['runs'] as num?)?.toInt() ?? 0;
        final wkts = (inn['wickets'] as num?)?.toInt() ?? 0;
        final balls = (inn['balls_bowled'] as num?)?.toInt() ?? 0;
        final isAllOut = ((inn['is_all_out'] as num?)?.toInt() ?? 0) == 1;

        final batTeam = batId == teamAId ? a : b;
        final bowlTeam = bowlId == teamAId ? a : b;

        batTeam.batInnings++;
        batTeam.runsFor += runs;
        batTeam.ballsFor += balls;

        bowlTeam.bowlInnings++;
        bowlTeam.runsAgainst += runs;
        bowlTeam.ballsAgainst += balls;
        bowlTeam.wicketsTaken += wkts;
        if (isAllOut) bowlTeam.allOutsCaused++;

        if (runs >= bigTotalThreshold) batTeam.bigTotalsCount++;

        if (runs > batTeam.highTotal) {
          batTeam.highTotal = runs;
          batTeam.highTotalWkts = wkts;
          batTeam.highTotalBalls = balls;
          batTeam.highTotalOpp = bowlTeam.shortName;
        }

        // Lowest total: completed match, exclude winning 2nd-innings chases
        final isWinningChase =
            i == 1 && status == 'completed' && winnerId == batId;
        if (status == 'completed' && !isWinningChase && balls > 0) {
          if (runs < batTeam.lowTotal) {
            batTeam.lowTotal = runs;
            batTeam.lowTotalWkts = wkts;
            batTeam.lowTotalBalls = balls;
            batTeam.lowTotalOpp = bowlTeam.shortName;
          }
        }

        // ICC NRR (excludes abandoned/no_result)
        if (status == 'completed' && resultType != 'no_result') {
          final effBalls = (isAllOut && oversLimit != null)
              ? oversLimit * 6
              : balls;
          batTeam.nrrRunsFor += runs;
          batTeam.nrrBallsFor += effBalls;
          bowlTeam.nrrRunsAgainst += runs;
          bowlTeam.nrrBallsAgainst += effBalls;
        }
      }

      // 2-innings normal win records (Highest Chase, Lowest Defended, Biggest Margins)
      if (status == 'completed' &&
          resultType == 'normal' &&
          inns.length >= 2 &&
          winnerId != null) {
        final inn1 = inns[0];
        final inn2 = inns[1];
        final bat1Id = (inn1['batting_team_id'] as num).toInt();
        final bat2Id = (inn2['batting_team_id'] as num).toInt();
        final r1 = (inn1['runs'] as num?)?.toInt() ?? 0;
        final w1 = (inn1['wickets'] as num?)?.toInt() ?? 0;
        final r2 = (inn2['runs'] as num?)?.toInt() ?? 0;
        final w2 = (inn2['wickets'] as num?)?.toInt() ?? 0;
        final b2 = (inn2['balls_bowled'] as num?)?.toInt() ?? 0;

        final t1 = bat1Id == teamAId ? a : b;
        final t2 = bat2Id == teamAId ? a : b;

        if (winnerId == bat1Id) {
          final margin = r1 - r2;
          if (r1 < t1.lowestDefendedScore) {
            t1.lowestDefendedScore = r1;
            t1.lowestDefendedWkts = w1;
            t1.lowestDefendedMargin = margin;
            t1.lowestDefendedOpp = t2.shortName;
          }
          if (margin > t1.biggestRunWinMargin) {
            t1.biggestRunWinMargin = margin;
            t1.biggestRunWinScore = '$r1/$w1';
            t1.biggestRunWinOpp = t2.shortName;
          }
        } else if (winnerId == bat2Id) {
          final target = r1 + 1;
          if (target > t2.highestChaseTarget) {
            t2.highestChaseTarget = target;
            t2.highestChaseScore = r2;
            t2.highestChaseWkts = w2;
            t2.highestChaseOpp = t1.shortName;
          }
          final wktMargin = (10 - w2).clamp(1, 10);
          final ballsLeft = oversLimit != null
              ? ((oversLimit * 6) - b2).clamp(0, 9999)
              : 0;
          if (wktMargin > t2.biggestWktWinMargin ||
              (wktMargin == t2.biggestWktWinMargin &&
                  ballsLeft > t2.biggestWktWinBallsLeft)) {
            t2.biggestWktWinMargin = wktMargin;
            t2.biggestWktWinBallsLeft = ballsLeft;
            t2.biggestWktWinOpp = t1.shortName;
          }
        }
      }
    }

    // Attach team sixes & fours
    for (final br in boundaryRows) {
      final tid = (br['team_id'] as num).toInt();
      final agg = byTeam[tid];
      if (agg != null) {
        agg.teamSixes = (br['total_sixes'] as num?)?.toInt() ?? 0;
        agg.teamFours = (br['total_fours'] as num?)?.toInt() ?? 0;
      }
    }

    // Attach tournament trophies won (completed tournament_editions)
    if (filter.councilId != null) {
      final titleWhere = <String>[
        'c.council_id = ?',
        "te.status = 'completed'",
        'te.winner_team_id IS NOT NULL',
      ];
      final titleArgs = <Object?>[filter.councilId];
      if (filter.year != null) {
        titleWhere.add('te.year = ?');
        titleArgs.add(filter.year);
      }
      final titleRows = await db.rawQuery('''
        SELECT te.winner_team_id, COUNT(*) AS cnt
        FROM tournament_editions te
        INNER JOIN competitions c ON te.competition_id = c.id
        WHERE ${titleWhere.join(' AND ')}
        GROUP BY te.winner_team_id
      ''', titleArgs);
      for (final tr in titleRows) {
        final tid = (tr['winner_team_id'] as num).toInt();
        final agg = byTeam[tid];
        if (agg != null) {
          agg.titles = (tr['cnt'] as num?)?.toInt() ?? 0;
        }
      }
    }

    final teams = byTeam.values.toList();
    final minMatches = filter.isAllTimeCouncil ? 5 : 2;

    StatEntry tEntry(_TeamAgg t, String c1, String c2, String c3) {
      return StatEntry(
        entityId: t.teamId,
        isTeam: true,
        name: t.name,
        subtitle: t.shortName,
        imagePath: t.logoPath,
        shortName: t.shortName,
        col1: c1,
        col2: c2,
        col3: c3,
      );
    }

    List<_TeamAgg> applyTeamCutoff(
      List<_TeamAgg> source,
      bool Function(_TeamAgg) strictTest,
      bool Function(_TeamAgg) relaxedTest,
      void Function(bool relaxed) onRelaxed,
    ) {
      final strict = source.where(strictTest).toList();
      if (strict.length >= 3) {
        onRelaxed(false);
        return strict;
      }
      final relaxed = source.where(relaxedTest).toList();
      onRelaxed(relaxed.length > strict.length);
      return relaxed;
    }

    List<StatEntry> top100(
      List<_TeamAgg> list,
      int Function(_TeamAgg a, _TeamAgg b) compare,
      StatEntry Function(_TeamAgg t) mapFn,
    ) {
      final copy = List<_TeamAgg>.from(list)..sort(compare);
      return copy.take(maxLeaderboardSize).map(mapFn).toList();
    }

    final boards = <StatLeaderboard>[];

    // --- RESULTS & DOMINANCE (7 Tabs) ---
    boards.add(
      StatLeaderboard(
        id: 'team_most_wins',
        title: 'Most Wins',
        category: 'Results',
        col1Label: 'Won',
        col2Label: 'Mat',
        col3Label: 'Win%',
        entries: top100(
          teams.where((t) => t.won > 0).toList(),
          (a, b) {
            final c = b.won.compareTo(a.won);
            return c != 0 ? c : b.winPct.compareTo(a.winPct);
          },
          (t) => tEntry(
            t,
            '${t.won}',
            '${t.matches}',
            '${t.winPct.toStringAsFixed(0)}%',
          ),
        ),
      ),
    );

    bool winPctRelaxed = false;
    final winPctPool = applyTeamCutoff(
      teams,
      (t) => t.decidedMatches >= minMatches,
      (t) => t.decidedMatches >= 1,
      (r) => winPctRelaxed = r,
    );
    boards.add(
      StatLeaderboard(
        id: 'team_win_pct',
        title: 'Best Win %',
        category: 'Results',
        col1Label: 'Win%',
        col2Label: 'Won',
        col3Label: 'Mat',
        cutoffNote: winPctRelaxed
            ? 'Early stats — min $minMatches matches cutoff relaxes until 3+ qualify'
            : 'Min $minMatches decided matches',
        entries: top100(
          winPctPool,
          (a, b) {
            final c = b.winPct.compareTo(a.winPct);
            return c != 0 ? c : b.won.compareTo(a.won);
          },
          (t) => tEntry(
            t,
            '${t.winPct.toStringAsFixed(1)}%',
            '${t.won}',
            '${t.matches}',
          ),
        ),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'team_most_matches',
        title: 'Most Matches',
        category: 'Results',
        col1Label: 'Mat',
        col2Label: 'Won',
        col3Label: 'Lost',
        entries: top100(teams, (a, b) {
          final c = b.matches.compareTo(a.matches);
          return c != 0 ? c : b.won.compareTo(a.won);
        }, (t) => tEntry(t, '${t.matches}', '${t.won}', '${t.lost}')),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'team_trophies',
        title: 'Most Trophies',
        category: 'Results',
        col1Label: 'Titles',
        col2Label: 'Tours',
        col3Label: 'Win%',
        entries: top100(
          teams.where((t) => t.titles > 0).toList(),
          (a, b) {
            final c = b.titles.compareTo(a.titles);
            return c != 0 ? c : b.winPct.compareTo(a.winPct);
          },
          (t) => tEntry(
            t,
            '${t.titles}',
            '${t.editionIds.length}',
            '${t.winPct.toStringAsFixed(0)}%',
          ),
        ),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'team_nrr',
        title: 'Best Net Run Rate',
        category: 'Results',
        col1Label: 'NRR',
        col2Label: 'Won',
        col3Label: 'Mat',
        entries: top100(
          teams.where((t) => t.nrrBallsFor > 0).toList(),
          (a, b) => b.nrr.compareTo(a.nrr),
          (t) => tEntry(
            t,
            t.nrr > 0
                ? '+${t.nrr.toStringAsFixed(2)}'
                : t.nrr.toStringAsFixed(2),
            '${t.won}',
            '${t.matches}',
          ),
        ),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'team_win_streak',
        title: 'Longest Win Streak',
        category: 'Results',
        col1Label: 'Best',
        col2Label: 'Curr',
        col3Label: 'Mat',
        entries: top100(
          teams.where((t) => t.longestWinStreak > 0).toList(),
          (a, b) {
            final c = b.longestWinStreak.compareTo(a.longestWinStreak);
            return c != 0
                ? c
                : b.currentWinStreak.compareTo(a.currentWinStreak);
          },
          (t) => tEntry(
            t,
            '${t.longestWinStreak}',
            '${t.currentWinStreak}',
            '${t.matches}',
          ),
        ),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'team_super_over_wins',
        title: 'Super Over Wins',
        category: 'Results',
        col1Label: 'SO W',
        col2Label: 'Ties',
        col3Label: 'Mat',
        entries: top100(
          teams.where((t) => t.superOverWins > 0 || t.tied > 0).toList(),
          (a, b) {
            final c = b.superOverWins.compareTo(a.superOverWins);
            return c != 0 ? c : b.tied.compareTo(a.tied);
          },
          (t) => tEntry(t, '${t.superOverWins}', '${t.tied}', '${t.matches}'),
        ),
      ),
    );

    // --- TEAM BATTING (8 Tabs) ---
    boards.add(
      StatLeaderboard(
        id: 'team_high_total',
        title: 'Highest Team Total',
        category: 'Team Batting',
        col1Label: 'Score',
        col2Label: 'Ov',
        col3Label: 'Opp',
        entries: top100(
          teams.where((t) => t.highTotal >= 0).toList(),
          (a, b) => b.highTotal.compareTo(a.highTotal),
          (t) => tEntry(
            t,
            '${t.highTotal}/${t.highTotalWkts}',
            _oversFmt(t.highTotalBalls),
            t.highTotalOpp,
          ),
        ),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'team_low_total',
        title: 'Lowest Team Total',
        category: 'Team Batting',
        col1Label: 'Score',
        col2Label: 'Ov',
        col3Label: 'Opp',
        entries: top100(
          teams.where((t) => t.lowTotal < 99999).toList(),
          (a, b) => a.lowTotal.compareTo(b.lowTotal),
          (t) => tEntry(
            t,
            '${t.lowTotal}/${t.lowTotalWkts}',
            _oversFmt(t.lowTotalBalls),
            t.lowTotalOpp,
          ),
        ),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'team_total_runs',
        title: 'Most Total Runs',
        category: 'Team Batting',
        col1Label: 'Runs',
        col2Label: 'Inn',
        col3Label: 'RPO',
        entries: top100(
          teams.where((t) => t.runsFor > 0).toList(),
          (a, b) => b.runsFor.compareTo(a.runsFor),
          (t) => tEntry(
            t,
            '${t.runsFor}',
            '${t.batInnings}',
            t.rpo.toStringAsFixed(2),
          ),
        ),
      ),
    );

    bool rpoRelaxed = false;
    final rpoPool = applyTeamCutoff(
      teams,
      (t) => t.batInnings >= minMatches,
      (t) => t.batInnings >= 1,
      (r) => rpoRelaxed = r,
    );
    boards.add(
      StatLeaderboard(
        id: 'team_rpo',
        title: 'Best Team Run Rate',
        category: 'Team Batting',
        col1Label: 'RPO',
        col2Label: 'Runs',
        col3Label: 'Ov',
        cutoffNote: rpoRelaxed
            ? 'Early stats — min $minMatches innings cutoff relaxes until 3+ qualify'
            : 'Min $minMatches innings',
        entries: top100(
          rpoPool,
          (a, b) => b.rpo.compareTo(a.rpo),
          (t) => tEntry(
            t,
            t.rpo.toStringAsFixed(2),
            '${t.runsFor}',
            _oversFmt(t.ballsFor),
          ),
        ),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'team_sixes',
        title: 'Most Team Sixes',
        category: 'Team Batting',
        col1Label: '6s',
        col2Label: 'Inn',
        col3Label: '6s/Inn',
        entries: top100(
          teams.where((t) => t.teamSixes > 0).toList(),
          (a, b) => b.teamSixes.compareTo(a.teamSixes),
          (t) => tEntry(
            t,
            '${t.teamSixes}',
            '${t.batInnings}',
            (t.batInnings > 0 ? t.teamSixes / t.batInnings : 0.0)
                .toStringAsFixed(1),
          ),
        ),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'team_fours',
        title: 'Most Team Fours',
        category: 'Team Batting',
        col1Label: '4s',
        col2Label: 'Inn',
        col3Label: '4s/Inn',
        entries: top100(
          teams.where((t) => t.teamFours > 0).toList(),
          (a, b) => b.teamFours.compareTo(a.teamFours),
          (t) => tEntry(
            t,
            '${t.teamFours}',
            '${t.batInnings}',
            (t.batInnings > 0 ? t.teamFours / t.batInnings : 0.0)
                .toStringAsFixed(1),
          ),
        ),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'team_big_totals',
        title: 'Most $bigTotalThreshold+ Totals',
        category: 'Team Batting',
        col1Label: '$bigTotalThreshold+',
        col2Label: 'Inn',
        col3Label: 'High',
        entries: top100(
          teams.where((t) => t.bigTotalsCount > 0).toList(),
          (a, b) {
            final c = b.bigTotalsCount.compareTo(a.bigTotalsCount);
            return c != 0 ? c : b.highTotal.compareTo(a.highTotal);
          },
          (t) => tEntry(
            t,
            '${t.bigTotalsCount}',
            '${t.batInnings}',
            '${t.highTotal}',
          ),
        ),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'team_highest_chase',
        title: 'Highest Chase Won',
        category: 'Team Batting',
        col1Label: 'Score',
        col2Label: 'Target',
        col3Label: 'Opp',
        entries: top100(
          teams.where((t) => t.highestChaseTarget > 0).toList(),
          (a, b) => b.highestChaseTarget.compareTo(a.highestChaseTarget),
          (t) => tEntry(
            t,
            '${t.highestChaseScore}/${t.highestChaseWkts}',
            '${t.highestChaseTarget}',
            t.highestChaseOpp,
          ),
        ),
      ),
    );

    // --- TEAM BOWLING & MARGINS (6 Tabs) ---
    boards.add(
      StatLeaderboard(
        id: 'team_most_wickets',
        title: 'Most Wickets Taken',
        category: 'Team Bowling',
        col1Label: 'Wkts',
        col2Label: 'Inn',
        col3Label: 'Avg',
        entries: top100(
          teams.where((t) => t.wicketsTaken > 0).toList(),
          (a, b) => b.wicketsTaken.compareTo(a.wicketsTaken),
          (t) => tEntry(
            t,
            '${t.wicketsTaken}',
            '${t.bowlInnings}',
            t.bowlAvg.toStringAsFixed(1),
          ),
        ),
      ),
    );

    bool teamEcoRelaxed = false;
    final teamEcoPool = applyTeamCutoff(
      teams,
      (t) => t.bowlInnings >= minMatches,
      (t) => t.bowlInnings >= 1,
      (r) => teamEcoRelaxed = r,
    );
    boards.add(
      StatLeaderboard(
        id: 'team_best_eco',
        title: 'Best Team Economy',
        category: 'Team Bowling',
        col1Label: 'Eco',
        col2Label: 'Ov',
        col3Label: 'Wkts',
        cutoffNote: teamEcoRelaxed
            ? 'Early stats — min $minMatches innings cutoff relaxes until 3+ qualify'
            : 'Min $minMatches innings',
        entries: top100(
          teamEcoPool,
          (a, b) => a.bowlEco.compareTo(b.bowlEco),
          (t) => tEntry(
            t,
            t.bowlEco.toStringAsFixed(2),
            _oversFmt(t.ballsAgainst),
            '${t.wicketsTaken}',
          ),
        ),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'team_all_outs',
        title: 'Most All-Outs',
        category: 'Team Bowling',
        col1Label: 'All-Out',
        col2Label: 'Inn',
        col3Label: 'Wkts',
        entries: top100(
          teams.where((t) => t.allOutsCaused > 0).toList(),
          (a, b) {
            final c = b.allOutsCaused.compareTo(a.allOutsCaused);
            return c != 0 ? c : b.wicketsTaken.compareTo(a.wicketsTaken);
          },
          (t) => tEntry(
            t,
            '${t.allOutsCaused}',
            '${t.bowlInnings}',
            '${t.wicketsTaken}',
          ),
        ),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'team_lowest_defended',
        title: 'Lowest Total Defended',
        category: 'Team Bowling',
        col1Label: 'Score',
        col2Label: 'Opp',
        col3Label: 'Margin',
        entries: top100(
          teams.where((t) => t.lowestDefendedScore < 99999).toList(),
          (a, b) => a.lowestDefendedScore.compareTo(b.lowestDefendedScore),
          (t) => tEntry(
            t,
            '${t.lowestDefendedScore}/${t.lowestDefendedWkts}',
            t.lowestDefendedOpp,
            '${t.lowestDefendedMargin}r',
          ),
        ),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'team_biggest_run_win',
        title: 'Biggest Win (Runs)',
        category: 'Team Bowling',
        col1Label: 'Margin',
        col2Label: 'Score',
        col3Label: 'Opp',
        entries: top100(
          teams.where((t) => t.biggestRunWinMargin > 0).toList(),
          (a, b) => b.biggestRunWinMargin.compareTo(a.biggestRunWinMargin),
          (t) => tEntry(
            t,
            '${t.biggestRunWinMargin}r',
            t.biggestRunWinScore,
            t.biggestRunWinOpp,
          ),
        ),
      ),
    );

    boards.add(
      StatLeaderboard(
        id: 'team_biggest_wkt_win',
        title: 'Biggest Win (Wkts)',
        category: 'Team Bowling',
        col1Label: 'Margin',
        col2Label: 'Balls',
        col3Label: 'Opp',
        entries: top100(
          teams.where((t) => t.biggestWktWinMargin > 0).toList(),
          (a, b) {
            final c = b.biggestWktWinMargin.compareTo(a.biggestWktWinMargin);
            return c != 0
                ? c
                : b.biggestWktWinBallsLeft.compareTo(a.biggestWktWinBallsLeft);
          },
          (t) => tEntry(
            t,
            '${t.biggestWktWinMargin}w',
            '${t.biggestWktWinBallsLeft}b',
            t.biggestWktWinOpp,
          ),
        ),
      ),
    );

    // --- TEAM RANKINGS (Pinned at the End) ---
    final ratingFmt = filter.format ?? CricketFormat.t20;
    if (filter.scope == StatsScope.council &&
        filter.councilId != null &&
        filter.year == null) {
      final ratingRows = await db.rawQuery(
        '''
      SELECT cr.entity_id, cr.rating, cr.peak_rating, cr.matches_counted,
             t.name, t.short_name, t.logo_path
      FROM council_ratings cr
      INNER JOIN teams t ON cr.entity_id = t.id
      WHERE cr.council_id = ?
        AND cr.format = ?
        AND cr.category = 'team'
      ORDER BY cr.rating DESC
      LIMIT ?
    ''',
        [filter.councilId, ratingFmt.name, maxLeaderboardSize],
      );

      final teamRankingEntries = ratingRows.map((r) {
        return StatEntry(
          entityId: (r['entity_id'] as num).toInt(),
          isTeam: true,
          name: (r['name'] as String?) ?? 'Team',
          subtitle: (r['short_name'] as String?) ?? '',
          imagePath: r['logo_path'] as String?,
          shortName: (r['short_name'] as String?) ?? '',
          col1: ((r['rating'] as num?)?.toDouble() ?? 0.0).toStringAsFixed(0),
          col2: ((r['peak_rating'] as num?)?.toDouble() ?? 0.0).toStringAsFixed(
            0,
          ),
          col3: '${(r['matches_counted'] as num?)?.toInt() ?? 0}',
        );
      }).toList();

      boards.add(
        StatLeaderboard(
          id: 'icc_team_rankings',
          title: 'Team Rankings',
          category: 'Rankings',
          col1Label: 'Rating',
          col2Label: 'Peak',
          col3Label: 'Mat',
          cutoffNote:
              'Official ICC-Style ${ratingFmt.label} Team Rankings (0–1000 • All Stages)',
          entries: teamRankingEntries,
        ),
      );
    } else {
      double teamPowerScore(_TeamAgg t) {
        final clampedNrr = t.nrr.clamp(-3.0, 3.0).toDouble();
        return (t.won * 20.0) +
            (t.tied * 8.0) +
            (t.titles * 35.0) +
            (t.winPct * 0.5) +
            (clampedNrr * 8.0);
      }

      final isYearMode =
          filter.scope == StatsScope.council && filter.year != null;
      boards.add(
        StatLeaderboard(
          id: isYearMode ? 'year_team_rating' : 'tournament_team_rating',
          title: isYearMode ? 'Year Team Rating' : 'Team Power Rating',
          category: 'Rankings',
          col1Label: 'Rating',
          col2Label: 'Won',
          col3Label: 'Win%',
          cutoffNote: isYearMode
              ? '${filter.year} ${ratingFmt.label} Team Performance (Team of the Year race)'
              : 'Tournament Team Performance Rating',
          entries: top100(
            teams,
            (a, b) => teamPowerScore(b).compareTo(teamPowerScore(a)),
            (t) => tEntry(
              t,
              teamPowerScore(t).toStringAsFixed(0),
              '${t.won}',
              '${t.winPct.toStringAsFixed(0)}%',
            ),
          ),
        ),
      );
    }

    return boards;
  }

  // ===========================================================================
  // TEAM DETAIL & MATCH COMPARISON QUERIES (P6-T2)
  // ===========================================================================

  /// Team-scoped M • R • W (all formats combined, finalized matches only).
  static Future<PlayerQuickStatsMap> loadTeamPlayerQuickStats(
    int teamId,
  ) async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.rawQuery(
      '''
    SELECT mps.player_id,
           COUNT(DISTINCT mps.match_id) AS matches,
           COALESCE(SUM(mps.runs_scored), 0) AS runs,
           COALESCE(SUM(mps.wickets_taken), 0) AS wickets
    FROM match_player_stats mps
    INNER JOIN matches m ON mps.match_id = m.id
    WHERE mps.team_id = ?
      AND m.status IN ('completed', 'abandoned')
    GROUP BY mps.player_id
  ''',
      [teamId],
    );

    final PlayerQuickStatsMap map = {};
    for (final r in rows) {
      final pid = (r['player_id'] as num).toInt();
      map[pid] = PlayerQuickStats(
        matches: (r['matches'] as num?)?.toInt() ?? 0,
        runs: (r['runs'] as num?)?.toInt() ?? 0,
        wickets: (r['wickets'] as num?)?.toInt() ?? 0,
      );
    }
    return map;
  }

  /// Win / Loss Ratio for Team Overview (`recentLimit = 20` or `null` for All Time).
  static Future<TeamWinLossSummary> loadTeamWinLoss(
    int teamId, {
    int? recentLimit,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final limitSql = recentLimit != null ? 'LIMIT $recentLimit' : '';

    final rows = await db.rawQuery(
      '''
    SELECT status, result_type, winner_team_id
    FROM matches
    WHERE (team_a_id = ? OR team_b_id = ?)
      AND status IN ('completed', 'abandoned')
    ORDER BY COALESCE(completed_at, created_at) DESC, id DESC
    $limitSql
  ''',
      [teamId, teamId],
    );

    int won = 0;
    int lost = 0;
    int tiedOrNr = 0;

    for (final r in rows) {
      final status = (r['status'] as String?) ?? '';
      final resultType = r['result_type'] as String?;
      final winnerId = (r['winner_team_id'] as num?)?.toInt();

      if (status == 'abandoned' ||
          resultType == 'no_result' ||
          resultType == 'tie' ||
          winnerId == null) {
        tiedOrNr++;
      } else if (winnerId == teamId) {
        won++;
      } else {
        lost++;
      }
    }

    return TeamWinLossSummary(
      matches: rows.length,
      won: won,
      lost: lost,
      tiedOrNr: tiedOrNr,
    );
  }

  /// Tier-3 Team Star Top Performers (`recentMatchesLimit = 5` or `null` for All Time).
  static Future<List<TeamTopPerformer>> loadTeamTopPerformers(
    int teamId, {
    int? recentMatchesLimit,
    int topN = 5,
  }) async {
    final db = await DatabaseHelper.instance.database;

    DbRowList rows;
    if (recentMatchesLimit != null) {
      final recentMatches = await db.rawQuery(
        '''
      SELECT id
      FROM matches
      WHERE (team_a_id = ? OR team_b_id = ?)
        AND status IN ('completed', 'abandoned')
      ORDER BY COALESCE(completed_at, created_at) DESC, id DESC
      LIMIT ?
    ''',
        [teamId, teamId, recentMatchesLimit],
      );
      if (recentMatches.isEmpty) return [];
      final ids = recentMatches.map((m) => (m['id'] as num).toInt()).toList();
      final placeholders = List.filled(ids.length, '?').join(',');
      rows = await db.rawQuery(
        '''
      SELECT mps.player_id,
             p.name,
             p.photo_path,
             p.jersey_number,
             COUNT(DISTINCT mps.match_id) AS matches,
             COALESCE(SUM(mps.runs_scored), 0) AS runs,
             COALESCE(SUM(mps.wickets_taken), 0) AS wickets,
             COALESCE(SUM(mps.match_rating), 0) AS total_rating
      FROM match_player_stats mps
      INNER JOIN players p ON mps.player_id = p.id
      WHERE mps.team_id = ?
        AND mps.match_id IN ($placeholders)
      GROUP BY mps.player_id
    ''',
        [teamId, ...ids],
      );
    } else {
      rows = await db.rawQuery(
        '''
      SELECT mps.player_id,
             p.name,
             p.photo_path,
             p.jersey_number,
             COUNT(DISTINCT mps.match_id) AS matches,
             COALESCE(SUM(mps.runs_scored), 0) AS runs,
             COALESCE(SUM(mps.wickets_taken), 0) AS wickets,
             COALESCE(SUM(mps.match_rating), 0) AS total_rating
      FROM match_player_stats mps
      INNER JOIN matches m ON mps.match_id = m.id
      INNER JOIN players p ON mps.player_id = p.id
      WHERE mps.team_id = ?
        AND m.status IN ('completed', 'abandoned')
      GROUP BY mps.player_id
    ''',
        [teamId],
      );
    }

    final list = rows.map((r) {
      final matches = (r['matches'] as num?)?.toInt() ?? 0;
      final totalRating = (r['total_rating'] as num?)?.toDouble() ?? 0.0;
      final starScore = RatingEngine.calculateTeamStarScore(
        totalMatchRating: totalRating,
        matchesPlayed: matches,
      );
      return TeamTopPerformer(
        playerId: (r['player_id'] as num).toInt(),
        name: (r['name'] as String?) ?? 'Player',
        photoPath: r['photo_path'] as String?,
        jerseyNumber: (r['jersey_number'] as num?)?.toInt() ?? 0,
        matches: matches,
        runs: (r['runs'] as num?)?.toInt() ?? 0,
        wickets: (r['wickets'] as num?)?.toInt() ?? 0,
        starScore: starScore,
        avgRating: matches > 0 ? totalRating / matches : 0.0,
      );
    }).toList();

    list.sort((a, b) => b.starScore.compareTo(a.starScore));
    return list.take(topN).toList();
  }

  /// Reverse-chronological paginated live & finalized match history for a Team (zero N+1 queries).
  static Future<List<TeamMatchHistoryItem>> loadTeamMatchHistory(
    int teamId, {
    int limit = 50,
    int offset = 0,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.rawQuery(
      '''
      SELECT m.id, m.edition_id, m.group_id, m.counts_for_points, m.match_stage,
             m.match_title, m.format, m.overs_limit, m.year,
             m.team_a_id, m.team_b_id, m.toss_winner_id, m.toss_decision,
             m.status, m.result_type, m.winner_team_id, m.result_summary,
             m.potm_player_id, m.created_at, m.completed_at,
             CASE WHEN m.status = 'ongoing' THEN m.live_state_json ELSE NULL END AS live_state_json,
             ta.name AS team_a_name, ta.short_name AS team_a_short, ta.logo_path AS team_a_logo,
             tb.name AS team_b_name, tb.short_name AS team_b_short, tb.logo_path AS team_b_logo,
             tw.name AS winner_team_name,
             te.competition_id AS ed_comp_id,
             te.year AS ed_year,
             te.season_number AS ed_season,
             te.image_path AS ed_image,
             te.status AS ed_status,
             te.winner_team_id AS ed_winner_id,
             te.created_at AS ed_created_at,
             comp.name AS comp_name,
             comp.council_id AS council_id,
             c.name AS council_name
      FROM matches m
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions comp ON te.competition_id = comp.id
      INNER JOIN councils c ON comp.council_id = c.id
      INNER JOIN teams ta ON m.team_a_id = ta.id
      INNER JOIN teams tb ON m.team_b_id = tb.id
      LEFT JOIN teams tw ON m.winner_team_id = tw.id
      WHERE (m.team_a_id = ? OR m.team_b_id = ?)
        AND m.status IN ('ongoing', 'completed', 'abandoned')
      ORDER BY
        CASE m.status WHEN 'ongoing' THEN 0 ELSE 1 END,
        COALESCE(m.completed_at, m.created_at) DESC,
        m.id DESC
      LIMIT ? OFFSET ?
    ''',
      [teamId, teamId, limit, offset],
    );

    if (rows.isEmpty) return [];

    // Fetch all innings for this page in ONE batched query
    final pageIds = rows.map((r) => (r['id'] as num).toInt()).toList();
    final placeholders = List.filled(pageIds.length, '?').join(',');
    final allInnings = await db.rawQuery('''
      SELECT match_id, batting_team_id, runs, wickets, balls_bowled
      FROM match_innings
      WHERE is_super_over = 0 AND match_id IN ($placeholders)
      ORDER BY match_id ASC, innings_number ASC
    ''', pageIds);

    final Map<int, DbRowList> inningsByMatch = {};
    for (final ir in allInnings) {
      final mid = (ir['match_id'] as num).toInt();
      inningsByMatch.putIfAbsent(mid, () => <DbRow>[]).add(ir);
    }

    final items = <TeamMatchHistoryItem>[];
    for (final row in rows) {
      final matchId = (row['id'] as num).toInt();
      final teamAId = (row['team_a_id'] as num).toInt();
      final teamBId = (row['team_b_id'] as num).toInt();

      String? scoreA;
      String? scoreB;
      final inningsRows = inningsByMatch[matchId] ?? const [];
      for (final inn in inningsRows) {
        final batId = (inn['batting_team_id'] as num).toInt();
        final runs = (inn['runs'] as num?)?.toInt() ?? 0;
        final wkts = (inn['wickets'] as num?)?.toInt() ?? 0;
        final balls = (inn['balls_bowled'] as num?)?.toInt() ?? 0;
        final formatted =
            '$runs-$wkts (${CricketMatch.formatBallsAsOvers(balls)})';
        if (batId == teamAId) {
          scoreA = scoreA == null ? formatted : '$scoreA & $formatted';
        } else if (batId == teamBId) {
          scoreB = scoreB == null ? formatted : '$scoreB & $formatted';
        }
      }

      if (scoreA == null &&
          scoreB == null &&
          row['status'] == 'ongoing' &&
          row['live_state_json'] != null) {
        try {
          final decoded = jsonDecode(row['live_state_json'] as String) as DbRow;
          for (final item in (decoded['innings'] as List<dynamic>? ?? [])) {
            final inn = item as DbRow;
            if (inn['isSuperOver'] as bool? ?? false) continue;
            final batId = (inn['battingTeamId'] as num).toInt();
            final runs = (inn['runs'] as num?)?.toInt() ?? 0;
            final wkts = (inn['wickets'] as num?)?.toInt() ?? 0;
            final balls = (inn['legalBalls'] as num?)?.toInt() ?? 0;
            final formatted =
                '$runs-$wkts (${CricketMatch.formatBallsAsOvers(balls)})';
            if (batId == teamAId) {
              scoreA = formatted;
            } else if (batId == teamBId) {
              scoreB = formatted;
            }
          }
        } catch (_) {}
      }

      final edition = TournamentEdition(
        id: (row['edition_id'] as num).toInt(),
        competitionId: (row['ed_comp_id'] as num).toInt(),
        councilId: (row['council_id'] as num).toInt(),
        name: (row['comp_name'] as String?) ?? '',
        year: (row['ed_year'] as num).toInt(),
        seasonNumber: (row['ed_season'] as num).toInt(),
        imagePath: row['ed_image'] as String?,
        status: TournamentStatus.fromString(
          (row['ed_status'] as String?) ?? 'ongoing',
        ),
        winnerTeamId: (row['ed_winner_id'] as num?)?.toInt(),
        createdAt: DateTime.parse(row['ed_created_at'] as String),
      );

      items.add(
        TeamMatchHistoryItem(
          match: CricketMatch.fromJoinedMap(
            row,
            teamAScore: scoreA,
            teamBScore: scoreB,
          ),
          edition: edition,
          councilName: (row['council_name'] as String?) ?? '',
        ),
      );
    }

    return items;
  }

  /// All tournament editions participated in by a Team with per-edition W/L record (single SQL query).
  static Future<List<TeamTournamentRecord>> loadTeamTournaments(
    int teamId,
  ) async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.rawQuery(
      '''
      SELECT te.*,
             comp.name AS competition_name,
             comp.council_id AS council_id,
             tw.name AS winner_team_name,
             c.name AS council_name,
             c.logo_path AS council_logo,
             c.founded_year AS council_founded_year,
             c.created_at AS council_created_at,
             COUNT(m.id) AS total_matches,
             COALESCE(SUM(CASE
               WHEN m.status = 'completed'
                    AND COALESCE(m.result_type, '') NOT IN ('no_result', 'tie')
                    AND m.winner_team_id = ?
               THEN 1 ELSE 0 END), 0) AS won_cnt,
             COALESCE(SUM(CASE
               WHEN m.status = 'completed'
                    AND COALESCE(m.result_type, '') NOT IN ('no_result', 'tie')
                    AND m.winner_team_id IS NOT NULL
                    AND m.winner_team_id != ?
               THEN 1 ELSE 0 END), 0) AS lost_cnt,
             COALESCE(SUM(CASE
               WHEN m.id IS NOT NULL AND (
                 m.status = 'abandoned'
                 OR COALESCE(m.result_type, '') IN ('no_result', 'tie')
                 OR m.winner_team_id IS NULL
               )
               THEN 1 ELSE 0 END), 0) AS nr_cnt
      FROM edition_teams et
      INNER JOIN tournament_editions te ON et.edition_id = te.id
      INNER JOIN competitions comp ON te.competition_id = comp.id
      INNER JOIN councils c ON comp.council_id = c.id
      LEFT JOIN teams tw ON te.winner_team_id = tw.id
      LEFT JOIN matches m
        ON m.edition_id = te.id
        AND (m.team_a_id = ? OR m.team_b_id = ?)
        AND m.status IN ('completed', 'abandoned')
      WHERE et.team_id = ?
      GROUP BY te.id
      ORDER BY te.year DESC, te.created_at DESC
    ''',
      [teamId, teamId, teamId, teamId, teamId],
    );

    return rows.map((r) {
      final edition = TournamentEdition.fromJoinedMap(r);
      final council = Council(
        id: (r['council_id'] as num).toInt(),
        name: (r['council_name'] as String?) ?? '',
        logoPath: r['council_logo'] as String?,
        foundedYear: (r['council_founded_year'] as num?)?.toInt() ?? 2025,
        createdAt: DateTime.parse(r['council_created_at'] as String),
      );
      return TeamTournamentRecord(
        edition: edition,
        council: council,
        matches: (r['total_matches'] as num?)?.toInt() ?? 0,
        won: (r['won_cnt'] as num?)?.toInt() ?? 0,
        lost: (r['lost_cnt'] as num?)?.toInt() ?? 0,
        noResult: (r['nr_cnt'] as num?)?.toInt() ?? 0,
        isChampion: edition.isCompleted && edition.winnerTeamId == teamId,
      );
    }).toList();
  }

  /// Distinct years in which a team has finalized matches (descending).
  static Future<List<int>> loadTeamAvailableYears(int teamId) async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.rawQuery(
      '''
    SELECT DISTINCT year
    FROM matches
    WHERE (team_a_id = ? OR team_b_id = ?)
      AND status IN ('completed', 'abandoned')
    ORDER BY year DESC
  ''',
      [teamId, teamId],
    );
    return rows.map((r) => (r['year'] as num).toInt()).toList();
  }

  /// Powers both Match Centre (`COMPARE` / `HEAD TO HEAD`) and `TeamDetailScreen -> Compare`.
  static Future<TeamComparisonData> loadTeamComparison({
    required int teamAId,
    required String teamAName,
    required String teamAShort,
    required int teamBId,
    required String teamBName,
    required String teamBShort,
    required bool headToHeadOnly,
    CricketFormat? format,
  }) async {
    final db = await DatabaseHelper.instance.database;

    Future<DbRow> computeSide(int teamId, int oppId) async {
      final whereParts = <String>["m.status IN ('completed', 'abandoned')"];
      final args = <Object?>[];

      if (headToHeadOnly) {
        whereParts.add(
          '((m.team_a_id = ? AND m.team_b_id = ?) OR (m.team_a_id = ? AND m.team_b_id = ?))',
        );
        args.addAll([teamId, oppId, oppId, teamId]);
      } else {
        whereParts.add('(m.team_a_id = ? OR m.team_b_id = ?)');
        args.addAll([teamId, teamId]);
      }

      if (format != null) {
        whereParts.add('m.format = ?');
        args.add(format.name);
      }

      final whereSql = whereParts.join(' AND ');

      final matchAggRows = await db.rawQuery(
        '''
        SELECT COUNT(*) AS total_matches,
               COALESCE(SUM(CASE
                 WHEN m.status = 'completed'
                      AND COALESCE(m.result_type, '') NOT IN ('no_result', 'tie')
                      AND m.winner_team_id = ?
                 THEN 1 ELSE 0 END), 0) AS won_cnt,
               COALESCE(SUM(CASE
                 WHEN m.status = 'completed'
                      AND COALESCE(m.result_type, '') NOT IN ('no_result', 'tie')
                      AND m.winner_team_id IS NOT NULL
                      AND m.winner_team_id != ?
                 THEN 1 ELSE 0 END), 0) AS lost_cnt,
               COALESCE(SUM(CASE
                 WHEN m.status = 'completed'
                      AND COALESCE(m.result_type, '') != 'no_result'
                 THEN 1 ELSE 0 END), 0) AS decided_cnt
        FROM matches m
        WHERE $whereSql
      ''',
        [teamId, teamId, ...args],
      );

      final ma = matchAggRows.first;
      final matches = (ma['total_matches'] as num?)?.toInt() ?? 0;
      final won = (ma['won_cnt'] as num?)?.toInt() ?? 0;
      final lost = (ma['lost_cnt'] as num?)?.toInt() ?? 0;
      final decided = (ma['decided_cnt'] as num?)?.toInt() ?? 0;
      final winPct = decided > 0 ? (won / decided) * 100.0 : 0.0;

      final scoreAggRows = await db.rawQuery(
        '''
        SELECT COALESCE(MAX(mi.runs), 0) AS high_score,
               MIN(CASE
                 WHEN m.status = 'completed' AND mi.balls_bowled > 0
                      AND NOT (mi.innings_number = 2 AND m.winner_team_id = ?)
                 THEN mi.runs ELSE NULL END) AS low_strict,
               MIN(CASE WHEN mi.balls_bowled > 0 THEN mi.runs ELSE NULL END) AS low_fallback
        FROM match_innings mi
        INNER JOIN matches m ON mi.match_id = m.id
        WHERE $whereSql
          AND mi.batting_team_id = ?
          AND mi.is_super_over = 0
      ''',
        [teamId, ...args, teamId],
      );

      final sa = scoreAggRows.first;
      final highScore = (sa['high_score'] as num?)?.toInt() ?? 0;
      final lowScore =
          (sa['low_strict'] as num?)?.toInt() ??
          (sa['low_fallback'] as num?)?.toInt() ??
          0;

      final pWhere = <String>[
        "m.status IN ('completed', 'abandoned')",
        'mps.team_id = ?',
      ];
      final pArgs = <Object?>[teamId];
      if (headToHeadOnly) {
        pWhere.add('mps.opponent_team_id = ?');
        pArgs.add(oppId);
      }
      if (format != null) {
        pWhere.add('m.format = ?');
        pArgs.add(format.name);
      }

      final topRunsRows = await db.rawQuery('''
        SELECT p.name, SUM(mps.runs_scored) AS total_runs
        FROM match_player_stats mps
        INNER JOIN matches m ON mps.match_id = m.id
        INNER JOIN players p ON mps.player_id = p.id
        WHERE ${pWhere.join(' AND ')}
        GROUP BY mps.player_id
        HAVING SUM(mps.runs_scored) > 0
        ORDER BY SUM(mps.runs_scored) DESC, SUM(mps.balls_faced) ASC
        LIMIT 1
      ''', pArgs);

      final topWktsRows = await db.rawQuery('''
        SELECT p.name, SUM(mps.wickets_taken) AS total_wickets
        FROM match_player_stats mps
        INNER JOIN matches m ON mps.match_id = m.id
        INNER JOIN players p ON mps.player_id = p.id
        WHERE ${pWhere.join(' AND ')}
        GROUP BY mps.player_id
        HAVING SUM(mps.wickets_taken) > 0
        ORDER BY SUM(mps.wickets_taken) DESC, SUM(mps.runs_conceded) ASC
        LIMIT 1
      ''', pArgs);

      return <String, dynamic>{
        'matches': matches,
        'won': won,
        'lost': lost,
        'winPct': winPct,
        'highScore': highScore,
        'lowScore': lowScore,
        'mostRunsPlayer': topRunsRows.isNotEmpty
            ? (topRunsRows.first['name'] as String?) ?? '-'
            : '-',
        'mostRuns': topRunsRows.isNotEmpty
            ? (topRunsRows.first['total_runs'] as num?)?.toInt() ?? 0
            : 0,
        'mostWktsPlayer': topWktsRows.isNotEmpty
            ? (topWktsRows.first['name'] as String?) ?? '-'
            : '-',
        'mostWkts': topWktsRows.isNotEmpty
            ? (topWktsRows.first['total_wickets'] as num?)?.toInt() ?? 0
            : 0,
      };
    }

    final a = await computeSide(teamAId, teamBId);
    final b = await computeSide(teamBId, teamAId);

    return TeamComparisonData(
      teamAName: teamAName,
      teamAShort: teamAShort,
      teamBName: teamBName,
      teamBShort: teamBShort,
      matchesA: a['matches'] as int,
      matchesB: b['matches'] as int,
      wonA: a['won'] as int,
      wonB: b['won'] as int,
      lostA: a['lost'] as int,
      lostB: b['lost'] as int,
      winPctA: a['winPct'] as double,
      winPctB: b['winPct'] as double,
      highScoreA: a['highScore'] as int,
      highScoreB: b['highScore'] as int,
      lowScoreA: a['lowScore'] as int,
      lowScoreB: b['lowScore'] as int,
      mostRunsPlayerA: a['mostRunsPlayer'] as String,
      mostRunsA: a['mostRuns'] as int,
      mostRunsPlayerB: b['mostRunsPlayer'] as String,
      mostRunsB: b['mostRuns'] as int,
      mostWktsPlayerA: a['mostWktsPlayer'] as String,
      mostWktsA: a['mostWkts'] as int,
      mostWktsPlayerB: b['mostWktsPlayer'] as String,
      mostWktsB: b['mostWkts'] as int,
    );
  }

  // ===========================================================================
  // GLOBAL PLAYER CAREER PROFILE, INSIGHTS & COMPARE QUERIES (P6-T4)
  // ===========================================================================

  static Future<PlayerProfileFilterOptions> loadPlayerFilterOptions(
    int playerId,
  ) async {
    final db = await DatabaseHelper.instance.database;

    final scopes = <PlayerScopeOption>[
      const PlayerScopeOption(
        type: PlayerProfileScopeType.global,
        id: null,
        label: 'Global Career',
      ),
    ];

    final IntSet councilIds = {};
    final Set<String> teamNames = {};

    // Current squad teams + historical teams played for
    final teamRows = await db.rawQuery(
      '''
    SELECT DISTINCT t.id, t.name, t.short_name, t.council_id, c.name AS council_name
    FROM teams t
    INNER JOIN councils c ON t.council_id = c.id
    WHERE t.id IN (
      SELECT team_id FROM team_players WHERE player_id = ?
      UNION
      SELECT mps.team_id
      FROM match_player_stats mps
      INNER JOIN matches m ON mps.match_id = m.id
      WHERE mps.player_id = ? AND m.status IN ('completed', 'abandoned')
    )
    ORDER BY c.name ASC, t.name ASC
  ''',
      [playerId, playerId],
    );

    final Map<int, String> councilMap = {};
    final Map<int, String> teamMap = {};
    for (final r in teamRows) {
      final cid = (r['council_id'] as num).toInt();
      final cname = (r['council_name'] as String?) ?? '';
      final tid = (r['id'] as num).toInt();
      final tname = (r['name'] as String?) ?? '';
      final tshort = (r['short_name'] as String?) ?? '';
      councilIds.add(cid);
      councilMap[cid] = cname;
      teamMap[tid] = tname;
      teamNames.add(tshort.isNotEmpty ? '$tname ($tshort)' : tname);
    }

    for (final e in councilMap.entries) {
      scopes.add(
        PlayerScopeOption(
          type: PlayerProfileScopeType.council,
          id: e.key,
          label: 'Council: ${e.value}',
        ),
      );
    }
    for (final e in teamMap.entries) {
      scopes.add(
        PlayerScopeOption(
          type: PlayerProfileScopeType.team,
          id: e.key,
          label: 'Team: ${e.value}',
        ),
      );
    }

    // Competitions played in
    final compRows = await db.rawQuery(
      '''
    SELECT DISTINCT comp.id, comp.name
    FROM match_player_stats mps
    INNER JOIN matches m ON mps.match_id = m.id
    INNER JOIN tournament_editions te ON m.edition_id = te.id
    INNER JOIN competitions comp ON te.competition_id = comp.id
    WHERE mps.player_id = ?
      AND m.status IN ('completed', 'abandoned')
    ORDER BY comp.name ASC
  ''',
      [playerId],
    );
    for (final r in compRows) {
      scopes.add(
        PlayerScopeOption(
          type: PlayerProfileScopeType.competition,
          id: (r['id'] as num).toInt(),
          label: 'Comp: ${(r['name'] as String?) ?? ''}',
        ),
      );
    }

    // Distinct years played
    final yearRows = await db.rawQuery(
      '''
    SELECT DISTINCT m.year
    FROM match_player_stats mps
    INNER JOIN matches m ON mps.match_id = m.id
    WHERE mps.player_id = ?
      AND m.status IN ('completed', 'abandoned')
    ORDER BY m.year DESC
  ''',
      [playerId],
    );
    final years = yearRows.map((r) => (r['year'] as num).toInt()).toList();

    return PlayerProfileFilterOptions(
      scopes: scopes,
      years: years,
      teamsRepresented: teamNames.toList(),
      councilIds: councilIds,
    );
  }

  static Future<List<PlayerRatingSnapshot>> loadPlayerRatingSnapshots(
    int playerId,
  ) async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.rawQuery(
      '''
    SELECT cr.council_id, c.name AS council_name, cr.format, cr.category,
           cr.rating, cr.peak_rating
    FROM council_ratings cr
    INNER JOIN councils c ON cr.council_id = c.id
    WHERE cr.entity_id = ?
      AND cr.category IN ('batting', 'bowling', 'all_rounder')
    ORDER BY c.name ASC, cr.format ASC
  ''',
      [playerId],
    );

    final Map<String, DbRow> grouped = {};
    for (final r in rows) {
      final cid = (r['council_id'] as num).toInt();
      final fmtStr = (r['format'] as String?) ?? 't20';
      final key = '${cid}_$fmtStr';
      final g = grouped.putIfAbsent(
        key,
        () => <String, dynamic>{
          'councilId': cid,
          'councilName': (r['council_name'] as String?) ?? '',
          'format': CricketFormat.fromString(fmtStr),
          'bat': 0.0,
          'batPeak': 0.0,
          'bowl': 0.0,
          'bowlPeak': 0.0,
          'ar': 0.0,
          'arPeak': 0.0,
        },
      );

      final cat = (r['category'] as String?) ?? '';
      final rating = (r['rating'] as num?)?.toDouble() ?? 0.0;
      final peak = (r['peak_rating'] as num?)?.toDouble() ?? 0.0;
      if (cat == 'batting') {
        g['bat'] = rating;
        g['batPeak'] = peak;
      } else if (cat == 'bowling') {
        g['bowl'] = rating;
        g['bowlPeak'] = peak;
      } else if (cat == 'all_rounder') {
        g['ar'] = rating;
        g['arPeak'] = peak;
      }
    }

    return grouped.values.map((g) {
      return PlayerRatingSnapshot(
        councilId: g['councilId'] as int,
        councilName: g['councilName'] as String,
        format: g['format'] as CricketFormat,
        batRating: g['bat'] as double,
        batPeak: g['batPeak'] as double,
        bowlRating: g['bowl'] as double,
        bowlPeak: g['bowlPeak'] as double,
        arRating: g['ar'] as double,
        arPeak: g['arPeak'] as double,
      );
    }).toList();
  }

  static Future<PlayerCareerSummary> loadPlayerCareer({
    required int playerId,
    required PlayerScopeOption scope,
    CricketFormat? format,
    int? year,
    StatsStageFilter stageFilter = StatsStageFilter.all,
  }) async {
    final db = await DatabaseHelper.instance.database;

    final whereParts = <String>[
      'mps.player_id = ?',
      "m.status IN ('completed', 'abandoned')",
    ];
    final args = <Object?>[playerId];

    switch (scope.type) {
      case PlayerProfileScopeType.council:
        if (scope.id != null) {
          whereParts.add('comp.council_id = ?');
          args.add(scope.id);
        }
        break;
      case PlayerProfileScopeType.team:
        if (scope.id != null) {
          whereParts.add('mps.team_id = ?');
          args.add(scope.id);
        }
        break;
      case PlayerProfileScopeType.competition:
        if (scope.id != null) {
          whereParts.add('te.competition_id = ?');
          args.add(scope.id);
        }
        break;
      case PlayerProfileScopeType.global:
        break;
    }

    if (format != null) {
      whereParts.add('m.format = ?');
      args.add(format.name);
    }
    if (year != null) {
      whereParts.add('m.year = ?');
      args.add(year);
    }

    final stageSql = _buildStageWhereClause(stageFilter);

    final rows = await db.rawQuery('''
    SELECT mps.*,
           m.format AS match_format,
           m.match_stage,
           m.status AS match_status,
           m.winner_team_id,
           m.potm_player_id,
           m.edition_id,
           ot.name AS opp_name,
           ot.short_name AS opp_short,
           te.competition_id AS ed_comp_id,
           te.year AS ed_year,
           te.season_number AS ed_season,
           te.image_path AS ed_image,
           te.status AS ed_status,
           te.winner_team_id AS ed_winner_id,
           te.created_at AS ed_created_at,
           comp.name AS comp_name,
           comp.council_id AS council_id,
           c.name AS council_name
    FROM match_player_stats mps
    INNER JOIN matches m ON mps.match_id = m.id
    INNER JOIN tournament_editions te ON m.edition_id = te.id
    INNER JOIN competitions comp ON te.competition_id = comp.id
    INNER JOIN councils c ON comp.council_id = c.id
    INNER JOIN teams ot ON mps.opponent_team_id = ot.id
    WHERE ${whereParts.join(' AND ')}$stageSql
    ORDER BY COALESCE(m.completed_at, m.created_at) DESC, m.id DESC
  ''', args);

    if (rows.isEmpty) return const PlayerCareerSummary();

    final IntSet matchIds = {};
    final IntSet wonEditionIds = {};

    int batInnings = 0;
    int notOuts = 0;
    int runs = 0;
    int ballsFaced = 0;
    int highScore = -1;
    bool highScoreNotOut = false;
    int highScoreBalls = 0;
    String highScoreOpp = '';
    int thirties = 0;
    int fifties = 0;
    int hundreds = 0;
    int fours = 0;
    int sixes = 0;
    int dotsFaced = 0;
    int ducks = 0;

    int bowlInnings = 0;
    int ballsBowled = 0;
    int maidens = 0;
    int runsConceded = 0;
    int wickets = 0;
    int bestBowlWkts = -1;
    int bestBowlRuns = 9999;
    String bestBowlOpp = '';
    int threeW = 0;
    int fourW = 0;
    int fiveW = 0;
    int dotsBowled = 0;
    int wides = 0;
    int noBalls = 0;

    int catches = 0;
    int stumpings = 0;
    int runOuts = 0;
    int bestFieldMatch = 0;

    int potmCount = 0;
    double totalRating = 0.0;
    double bestMatchRating = -999.0;

    final groupSplit = _SplitAcc('Group / League');
    final knockoutSplit = _SplitAcc('Knockouts / Finals');
    final winsSplit = _SplitAcc('In Wins');
    final lossesSplit = _SplitAcc('In Losses');

    final Map<int, _OppAcc> byOpponent = {};
    final Map<String, int> dismissalCounts = {};
    final List<PlayerFormMatch> recentForm = [];

    for (final r in rows) {
      final matchId = (r['match_id'] as num).toInt();
      final teamId = (r['team_id'] as num).toInt();
      final oppId = (r['opponent_team_id'] as num).toInt();
      final oppName = (r['opp_name'] as String?) ?? '';
      final oppShort = (r['opp_short'] as String?) ?? '';
      final matchStatus = (r['match_status'] as String?) ?? '';
      final winnerId = (r['winner_team_id'] as num?)?.toInt();
      final potmId = (r['potm_player_id'] as num?)?.toInt();
      final stage = MatchStage.fromString(
        (r['match_stage'] as String?) ?? 'match',
      );
      final fmt = CricketFormat.fromString(
        (r['match_format'] as String?) ?? 't20',
      );

      final isNewMatch = matchIds.add(matchId);

      // Tournament titles won
      final edStatus = (r['ed_status'] as String?) ?? '';
      final edWinnerId = (r['ed_winner_id'] as num?)?.toInt();
      if (edStatus == 'completed' &&
          edWinnerId != null &&
          edWinnerId == teamId) {
        wonEditionIds.add((r['edition_id'] as num).toInt());
      }

      final didBat = ((r['did_bat'] as num?)?.toInt() ?? 0) == 1;
      final rRuns = (r['runs_scored'] as num?)?.toInt() ?? 0;
      final rBallsF = (r['balls_faced'] as num?)?.toInt() ?? 0;
      final rFours = (r['fours'] as num?)?.toInt() ?? 0;
      final rSixes = (r['sixes'] as num?)?.toInt() ?? 0;
      final isNotOut = ((r['is_not_out'] as num?)?.toInt() ?? 0) == 1;
      final disType = r['dismissal_type'] as String?;
      final rDotsF = (r['dot_balls_faced'] as num?)?.toInt() ?? 0;

      final rBallsB = (r['balls_bowled'] as num?)?.toInt() ?? 0;
      final rMdns = (r['maidens'] as num?)?.toInt() ?? 0;
      final rRunsC = (r['runs_conceded'] as num?)?.toInt() ?? 0;
      final rWkts = (r['wickets_taken'] as num?)?.toInt() ?? 0;
      final rDotsB = (r['dot_balls_bowled'] as num?)?.toInt() ?? 0;
      final rWides = (r['wides'] as num?)?.toInt() ?? 0;
      final rNoBalls = (r['no_balls'] as num?)?.toInt() ?? 0;

      final rCt = (r['catches'] as num?)?.toInt() ?? 0;
      final rSt = (r['stumpings'] as num?)?.toInt() ?? 0;
      final rRo = (r['run_outs'] as num?)?.toInt() ?? 0;
      final mRating = (r['match_rating'] as num?)?.toDouble() ?? 0.0;

      if (didBat) {
        batInnings++;
        if (isNotOut) {
          notOuts++;
        } else {
          final key = (disType == null || disType.isEmpty) ? 'out' : disType;
          dismissalCounts[key] = (dismissalCounts[key] ?? 0) + 1;
        }
        runs += rRuns;
        ballsFaced += rBallsF;
        fours += rFours;
        sixes += rSixes;
        dotsFaced += rDotsF;

        if (rRuns >= 30) thirties++;
        if (rRuns >= 50 && rRuns < 100) fifties++;
        if (rRuns >= 100) hundreds++;
        if (rRuns == 0 && !isNotOut) ducks++;

        final betterHs =
            rRuns > highScore ||
            (rRuns == highScore && isNotOut && !highScoreNotOut) ||
            (rRuns == highScore &&
                isNotOut == highScoreNotOut &&
                rBallsF < highScoreBalls);
        if (betterHs) {
          highScore = rRuns;
          highScoreNotOut = isNotOut;
          highScoreBalls = rBallsF;
          highScoreOpp = oppShort;
        }
      }

      if (rBallsB > 0) {
        bowlInnings++;
        ballsBowled += rBallsB;
        maidens += rMdns;
        runsConceded += rRunsC;
        wickets += rWkts;
        dotsBowled += rDotsB;
        wides += rWides;
        noBalls += rNoBalls;

        if (rWkts >= 3) threeW++;
        if (rWkts >= 4) fourW++;
        if (rWkts >= 5) fiveW++;

        if (rWkts > bestBowlWkts ||
            (rWkts == bestBowlWkts && rRunsC < bestBowlRuns)) {
          bestBowlWkts = rWkts;
          bestBowlRuns = rRunsC;
          bestBowlOpp = oppShort;
        }
      }

      catches += rCt;
      stumpings += rSt;
      runOuts += rRo;
      final fieldDis = rCt + rSt + rRo;
      if (fieldDis > bestFieldMatch) bestFieldMatch = fieldDis;

      final isPotm = isNewMatch && potmId != null && potmId == playerId;
      if (isPotm) potmCount++;
      if (isNewMatch) {
        totalRating += mRating;
        if (mRating > bestMatchRating) bestMatchRating = mRating;
      }

      // Accumulate Splits (Group vs Knockouts, Wins vs Losses)
      void addToSplit(_SplitAcc acc) {
        final added = acc.matchIds.add(matchId);
        if (added) acc.totalRating += mRating;
        if (didBat) {
          acc.batInnings++;
          acc.runs += rRuns;
          acc.ballsFaced += rBallsF;
          if (!isNotOut) acc.dismissals++;
        }
        if (rBallsB > 0) {
          acc.wickets += rWkts;
          acc.runsConceded += rRunsC;
          acc.ballsBowled += rBallsB;
        }
      }

      if (stage.isKnockout) {
        addToSplit(knockoutSplit);
      } else {
        addToSplit(groupSplit);
      }

      final teamWon = matchStatus == 'completed' && winnerId == teamId;
      final teamLost =
          matchStatus == 'completed' && winnerId != null && winnerId != teamId;
      if (teamWon) addToSplit(winsSplit);
      if (teamLost) addToSplit(lossesSplit);

      // Accumulate Opponent Breakdown
      final oppAcc = byOpponent.putIfAbsent(
        oppId,
        () => _OppAcc(teamId: oppId, teamName: oppName, teamShort: oppShort),
      );
      oppAcc.matchIds.add(matchId);
      if (didBat) {
        oppAcc.batInnings++;
        oppAcc.runs += rRuns;
        oppAcc.ballsFaced += rBallsF;
        if (!isNotOut) oppAcc.dismissals++;
      }
      if (rBallsB > 0) {
        oppAcc.wickets += rWkts;
        oppAcc.runsConceded += rRunsC;
        oppAcc.ballsBowled += rBallsB;
      }

      // Capture Last 5 Matches Form Strip (query is already newest-first)
      if (isNewMatch && recentForm.length < 5) {
        final edition = TournamentEdition(
          id: (r['edition_id'] as num).toInt(),
          competitionId: (r['ed_comp_id'] as num).toInt(),
          councilId: (r['council_id'] as num).toInt(),
          name: (r['comp_name'] as String?) ?? '',
          year: (r['ed_year'] as num).toInt(),
          seasonNumber: (r['ed_season'] as num).toInt(),
          imagePath: r['ed_image'] as String?,
          status: TournamentStatus.fromString(edStatus),
          winnerTeamId: edWinnerId,
          createdAt: DateTime.parse(r['ed_created_at'] as String),
        );

        recentForm.add(
          PlayerFormMatch(
            matchId: matchId,
            oppShort: oppShort,
            formatLabel: fmt.label,
            batSummary: didBat ? '$rRuns${isNotOut ? '*' : ''}($rBallsF)' : '-',
            bowlSummary: rBallsB > 0 ? '$rWkts/$rRunsC' : '-',
            matchRating: mRating,
            isPotm: isPotm,
            teamWon: teamWon,
            edition: edition,
            councilName: (r['council_name'] as String?) ?? '',
          ),
        );
      }
    }

    final totalMatches = matchIds.length;
    final avgRating = totalMatches > 0 ? totalRating / totalMatches : 0.0;
    final gSplit = groupSplit.build();
    final koSplit = knockoutSplit.build();
    final wSplit = winsSplit.build();
    final lSplit = lossesSplit.build();

    // Build Opponent Insights
    final oppStats = byOpponent.values.map((o) => o.build()).toList()
      ..sort((a, b) => b.matches.compareTo(a.matches));

    final batOpps = oppStats.where((o) => o.batInnings > 0).toList();
    PlayerOpponentStat? bestBatOpp;
    PlayerOpponentStat? toughestBatOpp;
    if (batOpps.isNotEmpty) {
      final sortedBest = List<PlayerOpponentStat>.from(batOpps)
        ..sort((a, b) {
          final c = b.runs.compareTo(a.runs);
          return c != 0 ? c : b.batAvg.compareTo(a.batAvg);
        });
      bestBatOpp = sortedBest.first;

      if (batOpps.length >= 2) {
        final sortedTough = List<PlayerOpponentStat>.from(batOpps)
          ..sort((a, b) {
            final c = a.batAvg.compareTo(b.batAvg);
            return c != 0 ? c : a.batSr.compareTo(b.batSr);
          });
        if (sortedTough.first.teamId != bestBatOpp.teamId) {
          toughestBatOpp = sortedTough.first;
        }
      }
    }

    final bowlOpps = oppStats.where((o) => o.wickets > 0).toList();
    PlayerOpponentStat? favBowlOpp;
    if (bowlOpps.isNotEmpty) {
      bowlOpps.sort((a, b) {
        final c = b.wickets.compareTo(a.wickets);
        return c != 0 ? c : a.bowlEco.compareTo(b.bowlEco);
      });
      favBowlOpp = bowlOpps.first;
    }

    // Build Dismissal Breakdown
    final totalOuts = dismissalCounts.values.fold<int>(0, (s, v) => s + v);
    String disLabel(String raw) => switch (raw) {
      'bowled' => 'Bowled',
      'caught' => 'Caught',
      'lbw' => 'LBW',
      'stumped' => 'Stumped',
      'run_out' => 'Run Out',
      _ => 'Other',
    };
    final dismissalsList = dismissalCounts.entries.map((e) {
      return PlayerDismissalCount(
        type: e.key,
        label: disLabel(e.key),
        count: e.value,
        pct: totalOuts > 0 ? (e.value / totalOuts) * 100.0 : 0.0,
      );
    }).toList()..sort((a, b) => b.count.compareTo(a.count));

    // Auto-generated realistic Trait Tags
    final traits = <String>[];
    final batDismissals = batInnings - notOuts;
    final batAvg = batDismissals > 0
        ? runs / batDismissals
        : (runs > 0 ? runs.toDouble() : 0.0);
    final batSr = ballsFaced > 0 ? (runs / ballsFaced) * 100.0 : 0.0;
    final bowlEco = ballsBowled > 0 ? (runsConceded * 6.0) / ballsBowled : 0.0;
    final bowlSr = wickets > 0 ? ballsBowled / wickets : 999.0;

    if (koSplit.matches >= 1 &&
        koSplit.avgRating > gSplit.avgRating + 5.0 &&
        koSplit.avgRating >= 25.0) {
      traits.add('Big-Match Performer');
    }
    if (wSplit.matches >= 2 && wSplit.avgRating >= 35.0) {
      traits.add('Match Winner');
    }
    if (ballsFaced >= 20 && batSr >= 145.0) {
      traits.add('Explosive Striker');
    }
    if (batInnings >= 2 && batAvg >= 38.0) {
      traits.add('Run Machine');
    }
    if (batInnings >= 3 && (notOuts / batInnings) >= 0.4 && runs >= 30) {
      traits.add('Clutch Finisher');
    }
    if (ballsBowled >= 24 && bowlEco <= 6.8) {
      traits.add('Economy Anchor');
    }
    if (wickets >= 3 && bowlSr <= 16.0) {
      traits.add('Strike Bowler');
    }
    if (catches + stumpings + runOuts >= 3 &&
        totalMatches > 0 &&
        ((catches + stumpings + runOuts) / totalMatches) >= 0.6) {
      traits.add('Safe Hands');
    }
    if (potmCount >= 2) {
      traits.add('POTM Magnet');
    }

    final bdryRuns = (fours * 4) + (sixes * 6);
    final bdryPct = runs > 0 ? (bdryRuns / runs) * 100.0 : 0.0;
    final runPct = runs > 0 ? ((runs - bdryRuns) / runs) * 100.0 : 0.0;

    return PlayerCareerSummary(
      matches: totalMatches,
      batInnings: batInnings,
      notOuts: notOuts,
      runs: runs,
      ballsFaced: ballsFaced,
      highScore: highScore,
      highScoreNotOut: highScoreNotOut,
      highScoreOpp: highScoreOpp,
      thirties: thirties,
      fifties: fifties,
      hundreds: hundreds,
      fours: fours,
      sixes: sixes,
      dotsFaced: dotsFaced,
      ducks: ducks,
      bowlInnings: bowlInnings,
      ballsBowled: ballsBowled,
      maidens: maidens,
      runsConceded: runsConceded,
      wickets: wickets,
      bestBowlWkts: bestBowlWkts,
      bestBowlRuns: bestBowlWkts < 0 ? 0 : bestBowlRuns,
      bestBowlOpp: bestBowlOpp,
      threeW: threeW,
      fourW: fourW,
      fiveW: fiveW,
      dotsBowled: dotsBowled,
      wides: wides,
      noBalls: noBalls,
      catches: catches,
      stumpings: stumpings,
      runOuts: runOuts,
      bestFieldMatch: bestFieldMatch,
      potmCount: potmCount,
      titlesWon: wonEditionIds.length,
      avgMatchRating: avgRating,
      bestMatchRating: bestMatchRating > -900 ? bestMatchRating : 0.0,
      recentForm: recentForm,
      insights: PlayerInsightsData(
        traitTags: traits,
        groupStageSplit: gSplit,
        knockoutSplit: koSplit,
        winsSplit: wSplit,
        lossesSplit: lSplit,
        bestBatOpponent: bestBatOpp,
        toughestBatOpponent: toughestBatOpp,
        bestBowlOpponent: favBowlOpp,
        allOpponents: oppStats,
        dismissals: dismissalsList,
        boundaryRunPct: bdryPct,
        runningRunPct: runPct,
      ),
    );
  }

  /// Loads all global players for the searchable Player-vs-Player Compare picker.
  static Future<List<PlayerPickerItem>> loadAllPlayersForCompare({
    required int excludePlayerId,
  }) async {
    final db = await DatabaseHelper.instance.database;

    final playerRows = await db.query(
      'players',
      where: 'id != ?',
      whereArgs: [excludePlayerId],
      orderBy: 'name ASC',
    );
    if (playerRows.isEmpty) return [];

    final membershipRows = await db.rawQuery('''
    SELECT tp.player_id, t.short_name, t.council_id
    FROM team_players tp
    INNER JOIN teams t ON tp.team_id = t.id
    UNION
    SELECT mps.player_id, t.short_name, t.council_id
    FROM match_player_stats mps
    INNER JOIN teams t ON mps.team_id = t.id
  ''');

    final Map<int, List<String>> shortsByPlayer = {};
    final Map<int, IntSet> councilsByPlayer = {};
    for (final r in membershipRows) {
      final pid = (r['player_id'] as num).toInt();
      final short = (r['short_name'] as String?) ?? '';
      final cid = (r['council_id'] as num).toInt();
      councilsByPlayer.putIfAbsent(pid, () => <int>{}).add(cid);
      if (short.isNotEmpty) {
        final list = shortsByPlayer.putIfAbsent(pid, () => <String>[]);
        if (!list.contains(short)) list.add(short);
      }
    }

    return playerRows.map((row) {
      final p = Player.fromMap(row);
      final pid = p.id!;
      final shorts = shortsByPlayer[pid] ?? const [];
      return PlayerPickerItem(
        playerId: pid,
        name: p.name,
        role: p.role,
        battingStyle: p.battingStyle,
        jerseyNumber: p.jerseyNumber,
        photoPath: p.photoPath,
        teamSummary: shorts.isEmpty ? 'Free Agent' : shorts.join(', '),
        councilIds: councilsByPlayer[pid] ?? const {},
      );
    }).toList();
  }
}
