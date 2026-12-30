import 'dart:convert';

import '../models/match.dart';
import '../models/player.dart';
import '../wheel/wheel_models.dart';
import '../wheel/wheel_selector.dart';
import 'rating_engine.dart';

T? _firstOrNull<T>(Iterable<T> items) => items.isEmpty ? null : items.first;

enum LiveMatchPhase {
  playing,
  inningsBreak,
  tieDecision,
  completed,
  abandoned;

  static LiveMatchPhase fromString(String value) {
    return LiveMatchPhase.values.firstWhere(
      (e) => e.name == value,
      orElse: () => LiveMatchPhase.playing,
    );
  }
}

class BatterLine {
  final int playerId;
  final String name;
  final BatterRole battingStyle;
  final bool isCaptain;
  final bool isWk;

  bool didBat;
  bool isOut;
  int runs;
  int balls;
  int fours;
  int sixes;
  int dotBalls;
  int battingOrder;
  String? dismissalType;
  String? dismissalText;
  int? bowlerId;
  int? fielderId;

  BatterLine({
    required this.playerId,
    required this.name,
    required this.battingStyle,
    this.isCaptain = false,
    this.isWk = false,
    this.didBat = false,
    this.isOut = false,
    this.runs = 0,
    this.balls = 0,
    this.fours = 0,
    this.sixes = 0,
    this.dotBalls = 0,
    this.battingOrder = 99,
    this.dismissalType,
    this.dismissalText,
    this.bowlerId,
    this.fielderId,
  });

  double get strikeRate => balls == 0 ? 0.0 : (runs / balls) * 100.0;

  String get displayNameWithTags {
    final tags = <String>[];
    if (isCaptain) tags.add('C');
    if (isWk) tags.add('WK');
    return tags.isEmpty ? name : '$name (${tags.join('/')})';
  }

  DbRow toJson() => {
    'playerId': playerId,
    'name': name,
    'battingStyle': battingStyle.name,
    'isCaptain': isCaptain,
    'isWk': isWk,
    'didBat': didBat,
    'isOut': isOut,
    'runs': runs,
    'balls': balls,
    'fours': fours,
    'sixes': sixes,
    'dotBalls': dotBalls,
    'battingOrder': battingOrder,
    'dismissalType': dismissalType,
    'dismissalText': dismissalText,
    'bowlerId': bowlerId,
    'fielderId': fielderId,
  };

  factory BatterLine.fromJson(DbRow m) => BatterLine(
    playerId: m['playerId'] as int,
    name: m['name'] as String,
    battingStyle: BatterRole.values.firstWhere(
      (e) => e.name == (m['battingStyle'] as String? ?? 'balanced'),
      orElse: () => BatterRole.balanced,
    ),
    isCaptain: m['isCaptain'] as bool? ?? false,
    isWk: m['isWk'] as bool? ?? false,
    didBat: m['didBat'] as bool? ?? false,
    isOut: m['isOut'] as bool? ?? false,
    runs: m['runs'] as int? ?? 0,
    balls: m['balls'] as int? ?? 0,
    fours: m['fours'] as int? ?? 0,
    sixes: m['sixes'] as int? ?? 0,
    dotBalls: m['dotBalls'] as int? ?? 0,
    battingOrder: m['battingOrder'] as int? ?? 99,
    dismissalType: m['dismissalType'] as String?,
    dismissalText: m['dismissalText'] as String?,
    bowlerId: m['bowlerId'] as int?,
    fielderId: m['fielderId'] as int?,
  );
}

class BowlerLine {
  final int playerId;
  final String name;
  final bool isCaptain;
  final bool isWk;
  PlayerRole role;

  int balls;
  int maidens;
  int runsConceded;
  int wickets;
  int wides;
  int noBalls;
  int dotBalls;
  int currentOverRuns;
  int currentOverLegalBalls;

  BowlerLine({
    required this.playerId,
    required this.name,
    this.isCaptain = false,
    this.isWk = false,
    this.role = PlayerRole.bowler,
    this.balls = 0,
    this.maidens = 0,
    this.runsConceded = 0,
    this.wickets = 0,
    this.wides = 0,
    this.noBalls = 0,
    this.dotBalls = 0,
    this.currentOverRuns = 0,
    this.currentOverLegalBalls = 0,
  });

  String get oversText => '${balls ~/ 6}.${balls % 6}';
  double get economy => balls == 0 ? 0.0 : (runsConceded * 6.0) / balls;

  DbRow toJson() => {
    'playerId': playerId,
    'name': name,
    'isCaptain': isCaptain,
    'isWk': isWk,
    'role': role.name,
    'balls': balls,
    'maidens': maidens,
    'runsConceded': runsConceded,
    'wickets': wickets,
    'wides': wides,
    'noBalls': noBalls,
    'dotBalls': dotBalls,
    'currentOverRuns': currentOverRuns,
    'currentOverLegalBalls': currentOverLegalBalls,
  };

  factory BowlerLine.fromJson(DbRow m) => BowlerLine(
    playerId: m['playerId'] as int,
    name: m['name'] as String,
    isCaptain: m['isCaptain'] as bool? ?? false,
    isWk: m['isWk'] as bool? ?? false,
    role: PlayerRole.fromString(m['role' as String?] ?? 'bowler'),
    balls: m['balls'] as int? ?? 0,
    maidens: m['maidens'] as int? ?? 0,
    runsConceded: m['runsConceded'] as int? ?? 0,
    wickets: m['wickets'] as int? ?? 0,
    wides: m['wides'] as int? ?? 0,
    noBalls: m['noBalls'] as int? ?? 0,
    dotBalls: m['dotBalls'] as int? ?? 0,
    currentOverRuns: m['currentOverRuns'] as int? ?? 0,
    currentOverLegalBalls: m['currentOverLegalBalls'] as int? ?? 0,
  );
}

class FielderLine {
  final int playerId;
  int catches;
  int stumpings;
  int runOuts;

  FielderLine({
    required this.playerId,
    this.catches = 0,
    this.stumpings = 0,
    this.runOuts = 0,
  });

  DbRow toJson() => {
    'playerId': playerId,
    'catches': catches,
    'stumpings': stumpings,
    'runOuts': runOuts,
  };

  factory FielderLine.fromJson(DbRow m) => FielderLine(
    playerId: m['playerId'] as int,
    catches: m['catches'] as int? ?? 0,
    stumpings: m['stumpings'] as int? ?? 0,
    runOuts: m['runOuts'] as int? ?? 0,
  );
}

class PartnershipEntry {
  final int wicketNumber;
  final String batter1Name;
  int batter1Runs;
  int batter1Balls;
  final String batter2Name;
  int batter2Runs;
  int batter2Balls;
  int totalRuns;
  int totalBalls;
  final int batter1Id;
  final int batter2Id;

  PartnershipEntry({
    required this.wicketNumber,
    required this.batter1Id,
    required this.batter1Name,
    this.batter1Runs = 0,
    this.batter1Balls = 0,
    required this.batter2Id,
    required this.batter2Name,
    this.batter2Runs = 0,
    this.batter2Balls = 0,
    this.totalRuns = 0,
    this.totalBalls = 0,
  });

  DbRow toJson() => {
    'wicketNumber': wicketNumber,
    'batter1Id': batter1Id,
    'batter1Name': batter1Name,
    'batter1Runs': batter1Runs,
    'batter1Balls': batter1Balls,
    'batter2Id': batter2Id,
    'batter2Name': batter2Name,
    'batter2Runs': batter2Runs,
    'batter2Balls': batter2Balls,
    'totalRuns': totalRuns,
    'totalBalls': totalBalls,
  };

  factory PartnershipEntry.fromJson(DbRow m) => PartnershipEntry(
    wicketNumber: m['wicketNumber'] as int? ?? 1,
    batter1Id: m['batter1Id'] as int,
    batter1Name: m['batter1Name'] as String,
    batter1Runs: m['batter1Runs'] as int? ?? 0,
    batter1Balls: m['batter1Balls'] as int? ?? 0,
    batter2Id: m['batter2Id'] as int,
    batter2Name: m['batter2Name'] as String,
    batter2Runs: m['batter2Runs'] as int? ?? 0,
    batter2Balls: m['batter2Balls'] as int? ?? 0,
    totalRuns: m['totalRuns'] as int? ?? 0,
    totalBalls: m['totalBalls'] as int? ?? 0,
  );
}

/// Compact ball-by-ball record (ID-referenced, zero commentary text bloat).
class BallEvent {
  final int overNumber;
  final int ballInOver;
  final String label;
  final int runsAdded;
  final bool isLegal;
  final bool isWicket;
  final int bowlerId;
  final int batterId;
  final int scoreAfter;
  final int wicketsAfter;

  const BallEvent({
    required this.overNumber,
    required this.ballInOver,
    required this.label,
    required this.runsAdded,
    required this.isLegal,
    required this.isWicket,
    required this.bowlerId,
    required this.batterId,
    required this.scoreAfter,
    required this.wicketsAfter,
  });

  String get ballNotation => '${overNumber - 1}.$ballInOver';

  DbRow toJson() => {
    'o': overNumber,
    'b': ballInOver,
    'l': label,
    'r': runsAdded,
    if (!isLegal) 'lg': 0,
    if (isWicket) 'w': 1,
    'bw': bowlerId,
    'bt': batterId,
    's': scoreAfter,
    'wk': wicketsAfter,
  };

  factory BallEvent.fromJson(DbRow m) => BallEvent(
    overNumber: (m['o'] as num).toInt(),
    ballInOver: (m['b'] as num).toInt(),
    label: m['l'] as String,
    runsAdded: (m['r'] as num?)?.toInt() ?? 0,
    isLegal: (m['lg'] as num?)?.toInt() != 0,
    isWicket: (m['w'] as num?)?.toInt() == 1,
    bowlerId: (m['bw'] as num).toInt(),
    batterId: (m['bt'] as num).toInt(),
    scoreAfter: (m['s'] as num?)?.toInt() ?? 0,
    wicketsAfter: (m['wk'] as num?)?.toInt() ?? 0,
  );
}

class FallOfWicketEntry {
  final int wicketNumber;
  final int score;
  final int batterId;
  final String batterName;
  final String overNotation;

  const FallOfWicketEntry({
    required this.wicketNumber,
    required this.score,
    required this.batterId,
    required this.batterName,
    required this.overNotation,
  });
}

class OverBatterSnapshot {
  final String name;
  final int runs;
  final int balls;

  const OverBatterSnapshot({
    required this.name,
    required this.runs,
    required this.balls,
  });

  String get formatted => '$runs($balls)';
}

class OverSummarySnapshot {
  final int overNumber;
  final List<BallEvent> balls;
  final int overRuns;
  final int scoreAfter;
  final int wicketsAfter;
  final String bowlerName;
  final String bowlerFigures; // e.g. 2.0-0-15-1
  final List<OverBatterSnapshot> battersAtCrease;

  const OverSummarySnapshot({
    required this.overNumber,
    required this.balls,
    required this.overRuns,
    required this.scoreAfter,
    required this.wicketsAfter,
    required this.bowlerName,
    required this.bowlerFigures,
    required this.battersAtCrease,
  });
}

class InningsState {
  final int inningsNumber;
  final bool isSuperOver;
  final int superOverNumber;
  final int battingTeamId;
  final String battingTeamName;
  final String battingTeamShort;
  final int bowlingTeamId;
  final String bowlingTeamName;
  final String bowlingTeamShort;
  final int? oversLimit;
  final int maxWickets;
  final int? target;

  int runs;
  int wickets;
  int legalBalls;
  int wides;
  int noBalls;
  bool isCompleted;
  bool isAllOut;

  int? strikerId;
  int? nonStrikerId;
  int? currentBowlerId;
  int? lastOverBowlerId;
  int nextBattingOrder;

  final List<BatterLine> batters;
  final List<BowlerLine> bowlers;
  final List<FielderLine> fielders;
  final List<PartnershipEntry> partnerships;
  final List<BallEvent> ballsLog;
  final List<int> overRuns;

  InningsState({
    required this.inningsNumber,
    this.isSuperOver = false,
    this.superOverNumber = 0,
    required this.battingTeamId,
    required this.battingTeamName,
    required this.battingTeamShort,
    required this.bowlingTeamId,
    required this.bowlingTeamName,
    required this.bowlingTeamShort,
    required this.oversLimit,
    this.maxWickets = 10,
    this.target,
    this.runs = 0,
    this.wickets = 0,
    this.legalBalls = 0,
    this.wides = 0,
    this.noBalls = 0,
    this.isCompleted = false,
    this.isAllOut = false,
    this.strikerId,
    this.nonStrikerId,
    this.currentBowlerId,
    this.lastOverBowlerId,
    this.nextBattingOrder = 1,
    required this.batters,
    required this.bowlers,
    required this.fielders,
    List<PartnershipEntry>? partnerships,
    List<BallEvent>? ballsLog,
    List<int>? overRuns,
  }) : partnerships = partnerships ?? [],
       ballsLog = ballsLog ?? [],
       overRuns = overRuns ?? [];

  int get extras => wides + noBalls;
  String get oversText => '${legalBalls ~/ 6}.${legalBalls % 6}';
  double get crr => legalBalls == 0 ? 0.0 : (runs * 6.0) / legalBalls;

  int? get maxOversPerBowler {
    if (isSuperOver) return 1;
    if (oversLimit == null) return null;
    final quota = (oversLimit! / 5).ceil();
    return quota < 1 ? 1 : quota;
  }

  String get titleLabel {
    if (isSuperOver) {
      final isFirstSO = inningsNumber.isOdd;
      return 'Super Over ${superOverNumber > 1 ? '#$superOverNumber ' : ''}(${isFirstSO ? '1st' : '2nd'})';
    }
    return inningsNumber == 1 ? '1st Innings' : '2nd Innings';
  }

  BatterLine? get striker => strikerId == null
      ? null
      : _firstOrNull(batters.where((b) => b.playerId == strikerId));

  BatterLine? get nonStriker => nonStrikerId == null
      ? null
      : _firstOrNull(batters.where((b) => b.playerId == nonStrikerId));

  BowlerLine? get currentBowler => currentBowlerId == null
      ? null
      : _firstOrNull(bowlers.where((b) => b.playerId == currentBowlerId));

  String batterNameById(int playerId) =>
      _firstOrNull(batters.where((b) => b.playerId == playerId))?.name ??
      'Batter';

  String bowlerNameById(int playerId) =>
      _firstOrNull(bowlers.where((b) => b.playerId == playerId))?.name ??
      'Bowler';

  /// Top batters for post-match summary & PDF (sorted by runs, not-out, strike rate).
  List<BatterLine> topBatters({int limit = 3}) {
    final list = batters.where((b) => b.didBat).toList()
      ..sort((a, b) {
        final rCmp = b.runs.compareTo(a.runs);
        if (rCmp != 0) return rCmp;
        if (a.isOut != b.isOut) return a.isOut ? 1 : -1;
        return a.balls.compareTo(b.balls);
      });
    return list.take(limit).toList();
  }

  /// Top bowlers for post-match summary & PDF (sorted by wickets, runs conceded, balls).
  List<BowlerLine> topBowlers({int limit = 3}) {
    final list = bowlers.where((b) => b.balls > 0).toList()
      ..sort((a, b) {
        final wCmp = b.wickets.compareTo(a.wickets);
        if (wCmp != 0) return wCmp;
        final rCmp = a.runsConceded.compareTo(b.runsConceded);
        if (rCmp != 0) return rCmp;
        return a.balls.compareTo(b.balls);
      });
    return list.take(limit).toList();
  }

  /// Reconstructs exact Fall of Wickets from compacted `ballsLog`.
  List<FallOfWicketEntry> buildFallOfWickets() {
    final list = <FallOfWicketEntry>[];
    for (final b in ballsLog) {
      if (!b.isWicket) continue;
      list.add(
        FallOfWicketEntry(
          wicketNumber: b.wicketsAfter,
          score: b.scoreAfter,
          batterId: b.batterId,
          batterName: batterNameById(b.batterId),
          overNotation: b.ballNotation,
        ),
      );
    }
    return list;
  }

  /// Builds running over-by-over snapshots (excluding run-outs from bowler wickets).
  List<OverSummarySnapshot> buildOverSummaries() {
    if (ballsLog.isEmpty) return const [];

    final Map<int, List<BallEvent>> byOver = {};
    for (final b in ballsLog) {
      byOver.putIfAbsent(b.overNumber, () => []).add(b);
    }
    final overNums = byOver.keys.toList()..sort();

    final Map<int, BatterLine> batterById = {
      for (final b in batters) b.playerId: b,
    };

    final Map<int, int> batRuns = {};
    final Map<int, int> batBalls = {};
    final Map<int, int> bowlLegal = {};
    final Map<int, int> bowlRuns = {};
    final Map<int, int> bowlWkts = {};
    final Map<int, int> bowlMdns = {};

    final summaries = <OverSummarySnapshot>[];

    for (final ov in overNums) {
      final balls = byOver[ov]!;
      int ovRuns = 0;
      final Map<int, int> ovBowlerLegal = {};
      final Map<int, int> ovBowlerRuns = {};

      for (final b in balls) {
        ovRuns += b.runsAdded;
        bowlRuns[b.bowlerId] = (bowlRuns[b.bowlerId] ?? 0) + b.runsAdded;
        ovBowlerRuns[b.bowlerId] =
            (ovBowlerRuns[b.bowlerId] ?? 0) + b.runsAdded;

        if (b.isLegal) {
          batBalls[b.batterId] = (batBalls[b.batterId] ?? 0) + 1;
          batRuns[b.batterId] = (batRuns[b.batterId] ?? 0) + b.runsAdded;
          bowlLegal[b.bowlerId] = (bowlLegal[b.bowlerId] ?? 0) + 1;
          ovBowlerLegal[b.bowlerId] = (ovBowlerLegal[b.bowlerId] ?? 0) + 1;

          if (b.isWicket) {
            final dismissed = batterById[b.batterId];
            if (dismissed?.dismissalType != 'run_out') {
              bowlWkts[b.bowlerId] = (bowlWkts[b.bowlerId] ?? 0) + 1;
            }
          }
        }
      }

      // Credit maiden over only if a bowler bowled all 6 legal balls for 0 runs
      for (final entry in ovBowlerLegal.entries) {
        if (entry.value == 6 && (ovBowlerRuns[entry.key] ?? 0) == 0) {
          bowlMdns[entry.key] = (bowlMdns[entry.key] ?? 0) + 1;
        }
      }

      final lastBall = balls.last;
      final bwId = lastBall.bowlerId;
      final bwLegal = bowlLegal[bwId] ?? 0;
      final bwM = bowlMdns[bwId] ?? 0;
      final bwR = bowlRuns[bwId] ?? 0;
      final bwW = bowlWkts[bwId] ?? 0;
      final figures = '${bwLegal ~/ 6}.${bwLegal % 6}-$bwM-$bwR-$bwW';

      // Resolve the 2 batters at the crease at the end of this over
      final targetWktNum = lastBall.wicketsAfter + 1;
      final part =
          _firstOrNull(
            partnerships.where((p) => p.wicketNumber == targetWktNum),
          ) ??
          _firstOrNull(
            partnerships.where((p) => p.wicketNumber == lastBall.wicketsAfter),
          );

      final creaseBatters = <OverBatterSnapshot>[];
      if (part != null) {
        creaseBatters.add(
          OverBatterSnapshot(
            name: part.batter1Name,
            runs: batRuns[part.batter1Id] ?? 0,
            balls: batBalls[part.batter1Id] ?? 0,
          ),
        );
        creaseBatters.add(
          OverBatterSnapshot(
            name: part.batter2Name,
            runs: batRuns[part.batter2Id] ?? 0,
            balls: batBalls[part.batter2Id] ?? 0,
          ),
        );
      } else {
        creaseBatters.add(
          OverBatterSnapshot(
            name: batterNameById(lastBall.batterId),
            runs: batRuns[lastBall.batterId] ?? 0,
            balls: batBalls[lastBall.batterId] ?? 0,
          ),
        );
      }

      summaries.add(
        OverSummarySnapshot(
          overNumber: ov,
          balls: balls,
          overRuns: ovRuns,
          scoreAfter: lastBall.scoreAfter,
          wicketsAfter: lastBall.wicketsAfter,
          bowlerName: bowlerNameById(bwId),
          bowlerFigures: figures,
          battersAtCrease: creaseBatters,
        ),
      );
    }

    return summaries;
  }

  PartnershipEntry? get activePartnership =>
      partnerships.isEmpty ? null : partnerships.last;

  List<BallEvent> get currentOverBalls {
    final activeOver = (legalBalls ~/ 6) + 1;
    final overToShow =
        (legalBalls > 0 && legalBalls % 6 == 0 && currentBowlerId == null)
        ? (legalBalls ~/ 6)
        : activeOver;
    return ballsLog.where((b) => b.overNumber == overToShow).toList();
  }

  DbRow toJson() => {
    'inningsNumber': inningsNumber,
    'isSuperOver': isSuperOver,
    'superOverNumber': superOverNumber,
    'battingTeamId': battingTeamId,
    'battingTeamName': battingTeamName,
    'battingTeamShort': battingTeamShort,
    'bowlingTeamId': bowlingTeamId,
    'bowlingTeamName': bowlingTeamName,
    'bowlingTeamShort': bowlingTeamShort,
    'oversLimit': oversLimit,
    'maxWickets': maxWickets,
    'target': target,
    'runs': runs,
    'wickets': wickets,
    'legalBalls': legalBalls,
    'wides': wides,
    'noBalls': noBalls,
    'isCompleted': isCompleted,
    'isAllOut': isAllOut,
    'strikerId': strikerId,
    'nonStrikerId': nonStrikerId,
    'currentBowlerId': currentBowlerId,
    'lastOverBowlerId': lastOverBowlerId,
    'nextBattingOrder': nextBattingOrder,
    'batters': batters.map((b) => b.toJson()).toList(),
    'bowlers': bowlers.map((b) => b.toJson()).toList(),
    'fielders': fielders.map((f) => f.toJson()).toList(),
    'partnerships': partnerships.map((p) => p.toJson()).toList(),
    'ballsLog': ballsLog.map((b) => b.toJson()).toList(),
    'overRuns': overRuns,
  };

  factory InningsState.fromJson(DbRow m) => InningsState(
    inningsNumber: m['inningsNumber'] as int,
    isSuperOver: m['isSuperOver'] as bool? ?? false,
    superOverNumber: m['superOverNumber'] as int? ?? 0,
    battingTeamId: m['battingTeamId'] as int,
    battingTeamName: m['battingTeamName'] as String,
    battingTeamShort: m['battingTeamShort'] as String,
    bowlingTeamId: m['bowlingTeamId'] as int,
    bowlingTeamName: m['bowlingTeamName'] as String,
    bowlingTeamShort: m['bowlingTeamShort'] as String,
    oversLimit: m['oversLimit'] as int?,
    maxWickets: m['maxWickets'] as int? ?? 10,
    target: m['target'] as int?,
    runs: m['runs'] as int? ?? 0,
    wickets: m['wickets'] as int? ?? 0,
    legalBalls: m['legalBalls'] as int? ?? 0,
    wides: m['wides'] as int? ?? 0,
    noBalls: m['noBalls'] as int? ?? 0,
    isCompleted: m['isCompleted'] as bool? ?? false,
    isAllOut: m['isAllOut'] as bool? ?? false,
    strikerId: m['strikerId'] as int?,
    nonStrikerId: m['nonStrikerId'] as int?,
    currentBowlerId: m['currentBowlerId'] as int?,
    lastOverBowlerId: m['lastOverBowlerId'] as int?,
    nextBattingOrder: m['nextBattingOrder'] as int? ?? 1,
    batters: (m['batters'] as List<dynamic>)
        .map((e) => BatterLine.fromJson(e as DbRow))
        .toList(),
    bowlers: (m['bowlers'] as List<dynamic>)
        .map((e) => BowlerLine.fromJson(e as DbRow))
        .toList(),
    fielders: (m['fielders'] as List<dynamic>)
        .map((e) => FielderLine.fromJson(e as DbRow))
        .toList(),
    partnerships: (m['partnerships'] as List<dynamic>? ?? [])
        .map((e) => PartnershipEntry.fromJson(e as DbRow))
        .toList(),
    ballsLog: (m['ballsLog'] as List<dynamic>? ?? [])
        .map((e) => BallEvent.fromJson(e as DbRow))
        .toList(),
    overRuns: (m['overRuns'] as List<dynamic>? ?? [])
        .map((e) => e as int)
        .toList(),
  );
}

class LiveMatchController {
  final WheelSelector _selector = WheelSelector();
  final List<String> _undoStack = [];
  static const int _maxUndoDepth = 50;

  int matchId;
  CricketFormat format;
  int? oversLimit;

  int teamAId;
  String teamAName;
  String teamAShort;
  int teamBId;
  String teamBName;
  String teamBShort;

  List<InningsState> innings;
  int activeInningsIndex;

  WheelPhase wheelPhase;
  bool isFreeHit;
  WheelOutcome? pendingDismissalType;
  String lastSpinSummary;

  LiveMatchPhase phase;
  String? resultType;
  int? winnerTeamId;
  String? resultSummary;

  List<int> superOverDismissedBatterIds;
  List<int> superOverUsedBowlerIds;

  LiveMatchController({
    required this.matchId,
    required this.format,
    required this.oversLimit,
    required this.teamAId,
    required this.teamAName,
    required this.teamAShort,
    required this.teamBId,
    required this.teamBName,
    required this.teamBShort,
    required this.innings,
    this.activeInningsIndex = 0,
    this.wheelPhase = WheelPhase.delivery,
    this.isFreeHit = false,
    this.pendingDismissalType,
    this.lastSpinSummary = 'Select openers and opening bowler to begin.',
    this.phase = LiveMatchPhase.playing,
    this.resultType,
    this.winnerTeamId,
    this.resultSummary,
    List<int>? superOverDismissedBatterIds,
    List<int>? superOverUsedBowlerIds,
  }) : superOverDismissedBatterIds = superOverDismissedBatterIds ?? [],
       superOverUsedBowlerIds = superOverUsedBowlerIds ?? [];

  InningsState get currentInnings => innings[activeInningsIndex];
  bool get canUndo =>
      _undoStack.isNotEmpty &&
      phase != LiveMatchPhase.completed &&
      phase != LiveMatchPhase.abandoned;

  bool get needsStriker =>
      phase == LiveMatchPhase.playing && currentInnings.strikerId == null;
  bool get needsNonStriker =>
      phase == LiveMatchPhase.playing && currentInnings.nonStrikerId == null;
  bool get needsBowler =>
      phase == LiveMatchPhase.playing && currentInnings.currentBowlerId == null;

  bool get isReadyToSpin {
    if (phase != LiveMatchPhase.playing) return false;
    if (wheelPhase != WheelPhase.delivery) return true;
    return !needsStriker && !needsNonStriker && !needsBowler;
  }

  factory LiveMatchController.startNew({
    required CricketMatch match,
    required List<TeamPlayer> teamAXI,
    required List<TeamPlayer> teamBXI,
  }) {
    final tossWinner = match.tossWinnerId ?? match.teamAId;
    final electedBat =
        (match.tossDecision ?? TossDecision.bat) == TossDecision.bat;

    final teamABatsFirst =
        (tossWinner == match.teamAId && electedBat) ||
        (tossWinner == match.teamBId && !electedBat);

    final firstBatId = teamABatsFirst ? match.teamAId : match.teamBId;
    final firstBatName = teamABatsFirst ? match.teamAName : match.teamBName;
    final firstBatShort = teamABatsFirst
        ? match.teamAShortName
        : match.teamBShortName;
    final firstBatXI = teamABatsFirst ? teamAXI : teamBXI;

    final firstBowlId = teamABatsFirst ? match.teamBId : match.teamAId;
    final firstBowlName = teamABatsFirst ? match.teamBName : match.teamAName;
    final firstBowlShort = teamABatsFirst
        ? match.teamBShortName
        : match.teamAShortName;
    final firstBowlXI = teamABatsFirst ? teamBXI : teamAXI;

    final inn1 = _buildFreshInnings(
      inningsNumber: 1,
      isSuperOver: false,
      superOverNumber: 0,
      battingTeamId: firstBatId,
      battingTeamName: firstBatName,
      battingTeamShort: firstBatShort,
      bowlingTeamId: firstBowlId,
      bowlingTeamName: firstBowlName,
      bowlingTeamShort: firstBowlShort,
      oversLimit: match.oversLimit,
      maxWickets: 10,
      target: null,
      battingXI: firstBatXI,
      bowlingXI: firstBowlXI,
    );

    return LiveMatchController(
      matchId: match.id!,
      format: match.format,
      oversLimit: match.oversLimit,
      teamAId: match.teamAId,
      teamAName: match.teamAName,
      teamAShort: match.teamAShortName,
      teamBId: match.teamBId,
      teamBName: match.teamBName,
      teamBShort: match.teamBShortName,
      innings: [inn1],
    );
  }

  static InningsState _buildFreshInnings({
    required int inningsNumber,
    required bool isSuperOver,
    required int superOverNumber,
    required int battingTeamId,
    required String battingTeamName,
    required String battingTeamShort,
    required int bowlingTeamId,
    required String bowlingTeamName,
    required String bowlingTeamShort,
    required int? oversLimit,
    required int maxWickets,
    required int? target,
    required List<TeamPlayer> battingXI,
    required List<TeamPlayer> bowlingXI,
  }) {
    return InningsState(
      inningsNumber: inningsNumber,
      isSuperOver: isSuperOver,
      superOverNumber: superOverNumber,
      battingTeamId: battingTeamId,
      battingTeamName: battingTeamName,
      battingTeamShort: battingTeamShort,
      bowlingTeamId: bowlingTeamId,
      bowlingTeamName: bowlingTeamName,
      bowlingTeamShort: bowlingTeamShort,
      oversLimit: oversLimit,
      maxWickets: maxWickets,
      target: target,
      batters: battingXI
          .where((tp) => tp.player.id != null)
          .map(
            (tp) => BatterLine(
              playerId: tp.player.id!,
              name: tp.player.name,
              battingStyle: tp.player.battingStyle,
              isCaptain: tp.isCaptain,
              isWk: tp.isWicketKeeper,
            ),
          )
          .toList(),
      bowlers: bowlingXI
          .where((tp) => tp.player.id != null)
          .map(
            (tp) => BowlerLine(
              playerId: tp.player.id!,
              name: tp.player.name,
              isCaptain: tp.isCaptain,
              isWk: tp.isWicketKeeper,
              role: tp.player.role,
            ),
          )
          .toList(),
      fielders: bowlingXI
          .where((tp) => tp.player.id != null)
          .map((tp) => FielderLine(playerId: tp.player.id!))
          .toList(),
    );
  }

  // ===========================================================================
  // WHEEL RESOLUTION
  // ===========================================================================
  MatchFormat _toWheelFormat(CricketFormat f) => switch (f) {
    CricketFormat.t20 => MatchFormat.t20,
    CricketFormat.odi => MatchFormat.odi,
    CricketFormat.test => MatchFormat.test,
  };

  WheelContext get currentWheelContext {
    final inn = currentInnings;
    final striker = inn.striker;
    final currentOver1Indexed = (inn.legalBalls ~/ 6) + 1;
    return WheelContext(
      format: _toWheelFormat(format),
      currentOver: currentOver1Indexed,
      strikerRole: striker?.battingStyle ?? BatterRole.balanced,
      strikerRuns: striker?.runs ?? 0,
      isFreeHit: isFreeHit,
      isSuperOver: inn.isSuperOver,
      phase: wheelPhase,
    );
  }

  WheelSelection get activeWheelSelection =>
      _selector.resolveWheel(currentWheelContext);

  // ===========================================================================
  // UNDO SNAPSHOT MANAGEMENT
  // ===========================================================================
  void _pushUndoSnapshot() {
    _undoStack.add(toJsonString());
    if (_undoStack.length > _maxUndoDepth) {
      _undoStack.removeAt(0);
    }
  }

  bool undo() {
    if (!canUndo) return false;
    final prevJson = _undoStack.removeLast();
    _restoreFromJsonMap(jsonDecode(prevJson) as DbRow);
    return true;
  }

  // ===========================================================================
  // PLAYER SELECTION & MATCH CONTROLS
  // ===========================================================================
  List<BatterLine> get availableBatters {
    final inn = currentInnings;
    final activeIds = {inn.strikerId, inn.nonStrikerId};
    final list = inn.batters.where((b) {
      if (b.isOut || activeIds.contains(b.playerId)) return false;
      if (inn.isSuperOver && superOverDismissedBatterIds.contains(b.playerId)) {
        return false;
      }
      return true;
    }).toList();

    if (list.isEmpty && inn.isSuperOver) {
      return inn.batters
          .where((b) => !b.isOut && !activeIds.contains(b.playerId))
          .toList();
    }
    return list;
  }

  List<BowlerLine> get availableBowlers {
    final inn = currentInnings;
    final maxOvers = inn.maxOversPerBowler;
    final eligible = inn.bowlers.where((b) {
      if (b.playerId == inn.lastOverBowlerId) return false;
      if (maxOvers != null && (b.balls ~/ 6) >= maxOvers) return false;
      if (inn.isSuperOver && superOverUsedBowlerIds.contains(b.playerId)) {
        return false;
      }
      return true;
    }).toList();

    // Hide specialist batsmen & WK-batsmen; only fall back if bowler/all-rounder pool is empty
    final bowlersOnly = eligible
        .where(
          (b) => b.role == PlayerRole.bowler || b.role == PlayerRole.allRounder,
        )
        .toList();

    if (bowlersOnly.isNotEmpty) return bowlersOnly;
    if (eligible.isNotEmpty) return eligible;

    return inn.bowlers
        .where((b) => b.playerId != inn.lastOverBowlerId)
        .toList();
  }

  /// Syncs playing roles onto resumed pre-v1.0.1 live matches.
  void syncBowlerRoles({
    required List<TeamPlayer> teamAXI,
    required List<TeamPlayer> teamBXI,
  }) {
    final roleById = <int, PlayerRole>{};
    for (final tp in [...teamAXI, ...teamBXI]) {
      final pid = tp.player.id;
      if (pid != null) roleById[pid] = tp.player.role;
    }
    for (final inn in innings) {
      for (final bw in inn.bowlers) {
        final r = roleById[bw.playerId];
        if (r != null) bw.role = r;
      }
    }
  }

  void selectOpeners(int strikerId, int nonStrikerId) {
    _pushUndoSnapshot();
    final inn = currentInnings;
    final s = inn.batters.firstWhere((b) => b.playerId == strikerId);
    final ns = inn.batters.firstWhere((b) => b.playerId == nonStrikerId);

    s.didBat = true;
    s.battingOrder = inn.nextBattingOrder++;
    ns.didBat = true;
    ns.battingOrder = inn.nextBattingOrder++;

    inn.strikerId = strikerId;
    inn.nonStrikerId = nonStrikerId;

    inn.partnerships.add(
      PartnershipEntry(
        wicketNumber: inn.wickets + 1,
        batter1Id: s.playerId,
        batter1Name: s.name,
        batter2Id: ns.playerId,
        batter2Name: ns.name,
      ),
    );
    lastSpinSummary = '${s.name} & ${ns.name} are at the crease.';
  }

  void selectNewBatter(int batterId) {
    _pushUndoSnapshot();
    final inn = currentInnings;
    final nb = inn.batters.firstWhere((b) => b.playerId == batterId);
    nb.didBat = true;
    if (nb.battingOrder == 99) {
      nb.battingOrder = inn.nextBattingOrder++;
    }

    if (inn.strikerId == null) {
      inn.strikerId = batterId;
    } else {
      inn.nonStrikerId ??= batterId;
    }

    final s = inn.striker;
    final ns = inn.nonStriker;
    if (s != null && ns != null) {
      inn.partnerships.add(
        PartnershipEntry(
          wicketNumber: inn.wickets + 1,
          batter1Id: s.playerId,
          batter1Name: s.name,
          batter2Id: ns.playerId,
          batter2Name: ns.name,
        ),
      );
    }
    lastSpinSummary = '${nb.name} walks in to bat.';
  }

  void selectBowler(int bowlerId) {
    if (wheelPhase != WheelPhase.delivery) return;
    _pushUndoSnapshot();
    final inn = currentInnings;
    final bowler = inn.bowlers.firstWhere((b) => b.playerId == bowlerId);
    inn.currentBowlerId = bowlerId;
    bowler.currentOverRuns = 0;
    bowler.currentOverLegalBalls = 0;
    lastSpinSummary = '${bowler.name} into the attack.';
  }

  void swapStrike() {
    if (phase != LiveMatchPhase.playing || wheelPhase != WheelPhase.delivery) {
      return;
    }
    final inn = currentInnings;
    if (inn.strikerId == null || inn.nonStrikerId == null) return;
    _pushUndoSnapshot();
    final tmp = inn.strikerId;
    inn.strikerId = inn.nonStrikerId;
    inn.nonStrikerId = tmp;
    lastSpinSummary = 'Strike swapped to ${inn.striker?.name ?? ''}.';
  }

  void declareInnings() {
    if (phase != LiveMatchPhase.playing || wheelPhase != WheelPhase.delivery) {
      return;
    }
    _pushUndoSnapshot();
    final inn = currentInnings;
    inn.isCompleted = true;
    inn.isAllOut = false;
    _handleInningsFinished();
  }

  // ===========================================================================
  // CORE SPIN APPLICATION (Delivery -> Out -> PCO)
  // ===========================================================================
  void applySpinResult(WheelSegment landedSegment) {
    if (!isReadyToSpin) return;
    _pushUndoSnapshot();

    final ctx = currentWheelContext;
    final transition = _selector.processSpinOutcome(ctx, landedSegment);

    if (ctx.phase == WheelPhase.delivery) {
      if (transition.nextPhase == WheelPhase.outType) {
        wheelPhase = WheelPhase.outType;
        isFreeHit = false;
        lastSpinSummary = transition.summary;
        return;
      }

      isFreeHit = transition.nextIsFreeHit;
      lastSpinSummary = transition.summary;

      switch (transition.effectiveOutcome) {
        case WheelOutcome.dot:
          _recordLegalScoringDelivery(0);
          break;
        case WheelOutcome.one:
          _recordLegalScoringDelivery(1);
          break;
        case WheelOutcome.two:
          _recordLegalScoringDelivery(2);
          break;
        case WheelOutcome.three:
          _recordLegalScoringDelivery(3);
          break;
        case WheelOutcome.four:
          _recordLegalScoringDelivery(4);
          break;
        case WheelOutcome.six:
          _recordLegalScoringDelivery(6);
          break;
        case WheelOutcome.wide:
          _recordExtraDelivery(isWide: true);
          break;
        case WheelOutcome.noBall:
          _recordExtraDelivery(isWide: false);
          break;
        default:
          break;
      }
      return;
    }

    if (ctx.phase == WheelPhase.outType) {
      if (transition.nextPhase == WheelPhase.pcoFielder) {
        pendingDismissalType = transition.effectiveOutcome;
        wheelPhase = WheelPhase.pcoFielder;
        lastSpinSummary = transition.summary;
        return;
      }

      wheelPhase = WheelPhase.delivery;
      pendingDismissalType = null;
      _recordWicketDelivery(
        dismissalOutcome: transition.effectiveOutcome,
        fielderIndex: null,
      );
      return;
    }

    if (ctx.phase == WheelPhase.pcoFielder) {
      final fielderIdx = _fielderIndexFromOutcome(transition.effectiveOutcome);
      final dismissal = pendingDismissalType ?? WheelOutcome.catchOut;
      wheelPhase = WheelPhase.delivery;
      pendingDismissalType = null;
      _recordWicketDelivery(
        dismissalOutcome: dismissal,
        fielderIndex: fielderIdx,
      );
    }
  }

  int _fielderIndexFromOutcome(WheelOutcome outcome) => switch (outcome) {
    WheelOutcome.fielder1 => 0,
    WheelOutcome.fielder2 => 1,
    WheelOutcome.fielder3 => 2,
    WheelOutcome.fielder4 => 3,
    WheelOutcome.fielder5 => 4,
    WheelOutcome.fielder6 => 5,
    WheelOutcome.fielder7 => 6,
    WheelOutcome.fielder8 => 7,
    WheelOutcome.fielder9 => 8,
    WheelOutcome.fielder10 => 9,
    WheelOutcome.fielder11 => 10,
    _ => 0,
  };

  void _ensureOverRunsIndex(InningsState inn, int overIdx0) {
    while (inn.overRuns.length <= overIdx0) {
      inn.overRuns.add(0);
    }
  }

  void _recordLegalScoringDelivery(int runs) {
    final inn = currentInnings;
    final striker = inn.striker!;
    final bowler = inn.currentBowler!;
    final overNumber = (inn.legalBalls ~/ 6) + 1;

    inn.legalBalls++;
    inn.runs += runs;

    striker.balls++;
    striker.runs += runs;
    if (runs == 4) striker.fours++;
    if (runs == 6) striker.sixes++;
    if (runs == 0) {
      striker.dotBalls++;
      bowler.dotBalls++;
    }

    bowler.balls++;
    bowler.runsConceded += runs;
    bowler.currentOverRuns += runs;
    bowler.currentOverLegalBalls++;

    _ensureOverRunsIndex(inn, overNumber - 1);
    inn.overRuns[overNumber - 1] += runs;

    final p = inn.activePartnership;
    if (p != null) {
      p.totalRuns += runs;
      p.totalBalls++;
      if (p.batter1Id == striker.playerId) {
        p.batter1Runs += runs;
        p.batter1Balls++;
      } else if (p.batter2Id == striker.playerId) {
        p.batter2Runs += runs;
        p.batter2Balls++;
      }
    }

    inn.ballsLog.add(
      BallEvent(
        overNumber: overNumber,
        ballInOver: ((inn.legalBalls - 1) % 6) + 1,
        label: '$runs',
        runsAdded: runs,
        isLegal: true,
        isWicket: false,
        bowlerId: bowler.playerId,
        batterId: striker.playerId,
        scoreAfter: inn.runs,
        wicketsAfter: inn.wickets,
      ),
    );

    if (runs.isOdd) {
      final tmp = inn.strikerId;
      inn.strikerId = inn.nonStrikerId;
      inn.nonStrikerId = tmp;
    }

    _checkEndOfOverAndInnings(bowler);
  }

  void _recordExtraDelivery({required bool isWide}) {
    final inn = currentInnings;
    final striker = inn.striker!;
    final bowler = inn.currentBowler!;
    final overNumber = (inn.legalBalls ~/ 6) + 1;
    final ballDisplay = (inn.legalBalls % 6) + 1;

    inn.runs += 1;
    if (isWide) {
      inn.wides += 1;
      bowler.wides += 1;
    } else {
      inn.noBalls += 1;
      bowler.noBalls += 1;
    }

    bowler.runsConceded += 1;
    bowler.currentOverRuns += 1;

    _ensureOverRunsIndex(inn, overNumber - 1);
    inn.overRuns[overNumber - 1] += 1;

    final p = inn.activePartnership;
    if (p != null) {
      p.totalRuns += 1;
    }

    inn.ballsLog.add(
      BallEvent(
        overNumber: overNumber,
        ballInOver: ballDisplay > 6 ? 6 : ballDisplay,
        label: isWide ? 'WD' : 'NB',
        runsAdded: 1,
        isLegal: false,
        isWicket: false,
        bowlerId: bowler.playerId,
        batterId: striker.playerId,
        scoreAfter: inn.runs,
        wicketsAfter: inn.wickets,
      ),
    );

    if (inn.target != null && inn.runs >= inn.target!) {
      inn.isCompleted = true;
      _handleInningsFinished();
    }
  }

  void _recordWicketDelivery({
    required WheelOutcome dismissalOutcome,
    required int? fielderIndex,
  }) {
    final inn = currentInnings;
    final striker = inn.striker!;
    final bowler = inn.currentBowler!;
    final overNumber = (inn.legalBalls ~/ 6) + 1;

    inn.legalBalls++;
    inn.wickets++;
    striker.balls++;
    striker.isOut = true;

    bowler.balls++;
    bowler.currentOverLegalBalls++;
    striker.dotBalls++;
    bowler.dotBalls++;

    _ensureOverRunsIndex(inn, overNumber - 1);

    final p = inn.activePartnership;
    if (p != null) {
      p.totalBalls++;
      if (p.batter1Id == striker.playerId) {
        p.batter1Balls++;
      } else if (p.batter2Id == striker.playerId) {
        p.batter2Balls++;
      }
    }

    int? creditedFielderId;
    String dismissalText;

    switch (dismissalOutcome) {
      case WheelOutcome.bowled:
        bowler.wickets++;
        striker.bowlerId = bowler.playerId;
        striker.dismissalType = 'bowled';
        dismissalText = 'b ${bowler.name}';
        break;

      case WheelOutcome.lbw:
        bowler.wickets++;
        striker.bowlerId = bowler.playerId;
        striker.dismissalType = 'lbw';
        dismissalText = 'lbw b ${bowler.name}';
        break;

      case WheelOutcome.stumped:
        bowler.wickets++;
        striker.bowlerId = bowler.playerId;
        striker.dismissalType = 'stumped';
        final wk = _firstOrNull(inn.bowlers.where((b) => b.isWk));
        if (wk != null) {
          creditedFielderId = wk.playerId;
          _incrementFielding(inn, wk.playerId, stumping: true);
          dismissalText = 'st ${wk.name} b ${bowler.name}';
        } else {
          dismissalText = 'st WK b ${bowler.name}';
        }
        break;

      case WheelOutcome.catchOut:
        bowler.wickets++;
        striker.bowlerId = bowler.playerId;
        striker.dismissalType = 'caught';
        final idx = (fielderIndex ?? 0).clamp(0, inn.bowlers.length - 1);
        final fielder = inn.bowlers[idx];
        creditedFielderId = fielder.playerId;
        _incrementFielding(inn, fielder.playerId, catchTaken: true);
        if (fielder.playerId == bowler.playerId) {
          dismissalText = 'c & b ${bowler.name}';
        } else {
          dismissalText = 'c ${fielder.name} b ${bowler.name}';
        }
        break;

      case WheelOutcome.runOut:
        striker.dismissalType = 'run_out';
        final idx = (fielderIndex ?? 0).clamp(0, inn.bowlers.length - 1);
        final fielder = inn.bowlers[idx];
        creditedFielderId = fielder.playerId;
        _incrementFielding(inn, fielder.playerId, runOut: true);
        dismissalText = 'run out (${fielder.name})';
        break;

      default:
        bowler.wickets++;
        striker.bowlerId = bowler.playerId;
        striker.dismissalType = 'bowled';
        dismissalText = 'b ${bowler.name}';
        break;
    }

    striker.fielderId = creditedFielderId;
    striker.dismissalText = dismissalText;
    lastSpinSummary = '${striker.name} — $dismissalText';

    inn.ballsLog.add(
      BallEvent(
        overNumber: overNumber,
        ballInOver: ((inn.legalBalls - 1) % 6) + 1,
        label: 'W',
        runsAdded: 0,
        isLegal: true,
        isWicket: true,
        bowlerId: bowler.playerId,
        batterId: striker.playerId,
        scoreAfter: inn.runs,
        wicketsAfter: inn.wickets,
      ),
    );

    inn.strikerId = null;
    _checkEndOfOverAndInnings(bowler);
  }

  void _incrementFielding(
    InningsState inn,
    int playerId, {
    bool catchTaken = false,
    bool stumping = false,
    bool runOut = false,
  }) {
    final existing = _firstOrNull(
      inn.fielders.where((f) => f.playerId == playerId),
    );
    if (existing != null) {
      if (catchTaken) existing.catches++;
      if (stumping) existing.stumpings++;
      if (runOut) existing.runOuts++;
    } else {
      inn.fielders.add(
        FielderLine(
          playerId: playerId,
          catches: catchTaken ? 1 : 0,
          stumpings: stumping ? 1 : 0,
          runOuts: runOut ? 1 : 0,
        ),
      );
    }
  }

  void _checkEndOfOverAndInnings(BowlerLine bowler) {
    final inn = currentInnings;

    if (inn.target != null && inn.runs >= inn.target!) {
      inn.isCompleted = true;
      _handleInningsFinished();
      return;
    }

    if (inn.wickets >= inn.maxWickets) {
      inn.isCompleted = true;
      inn.isAllOut = true;
      _handleInningsFinished();
      return;
    }

    if (inn.legalBalls > 0 && inn.legalBalls % 6 == 0) {
      if (bowler.currentOverLegalBalls == 6 && bowler.currentOverRuns == 0) {
        bowler.maidens++;
      }
      bowler.currentOverLegalBalls = 0;
      bowler.currentOverRuns = 0;

      if (inn.oversLimit != null && inn.legalBalls >= inn.oversLimit! * 6) {
        inn.isCompleted = true;
        _handleInningsFinished();
        return;
      }

      final tmp = inn.strikerId;
      inn.strikerId = inn.nonStrikerId;
      inn.nonStrikerId = tmp;

      inn.lastOverBowlerId = inn.currentBowlerId;
      inn.currentBowlerId = null;
    }
  }

  void _handleInningsFinished() {
    final inn = currentInnings;
    isFreeHit = false;
    wheelPhase = WheelPhase.delivery;
    pendingDismissalType = null;

    if (inn.isSuperOver) {
      for (final b in inn.batters) {
        if (b.isOut && !superOverDismissedBatterIds.contains(b.playerId)) {
          superOverDismissedBatterIds.add(b.playerId);
        }
      }
      for (final bw in inn.bowlers) {
        if (bw.balls > 0 && !superOverUsedBowlerIds.contains(bw.playerId)) {
          superOverUsedBowlerIds.add(bw.playerId);
        }
      }
    }

    if (inn.inningsNumber.isOdd) {
      phase = LiveMatchPhase.inningsBreak;
      lastSpinSummary =
          '${inn.battingTeamShort} posted ${inn.runs}-${inn.wickets} (${inn.oversText}). Target: ${inn.runs + 1}';
      return;
    }

    final target = inn.target ?? 1;
    final firstScore = target - 1;

    if (inn.runs > firstScore) {
      phase = LiveMatchPhase.completed;
      winnerTeamId = inn.battingTeamId;
      if (inn.isSuperOver) {
        resultType = 'super_over';
        resultSummary = '${inn.battingTeamName} won via Super Over';
      } else {
        resultType = 'normal';
        final wktsLeft = inn.maxWickets - inn.wickets;
        resultSummary =
            '${inn.battingTeamName} won by $wktsLeft wicket${wktsLeft == 1 ? '' : 's'}';
      }
      lastSpinSummary = resultSummary!;
    } else if (inn.runs < firstScore) {
      phase = LiveMatchPhase.completed;
      winnerTeamId = inn.bowlingTeamId;
      if (inn.isSuperOver) {
        resultType = 'super_over';
        resultSummary = '${inn.bowlingTeamName} won via Super Over';
      } else {
        resultType = 'normal';
        final margin = firstScore - inn.runs;
        resultSummary =
            '${inn.bowlingTeamName} won by $margin run${margin == 1 ? '' : 's'}';
      }
      lastSpinSummary = resultSummary!;
    } else {
      phase = LiveMatchPhase.tieDecision;
      lastSpinSummary = inn.isSuperOver
          ? 'Super Over Tied! Play another Super Over or keep as Tie.'
          : 'Match Tied! Choose Keep as Tie or play a Super Over.';
    }
  }

  void startNextInnings({
    required List<TeamPlayer> teamAXI,
    required List<TeamPlayer> teamBXI,
  }) {
    if (phase != LiveMatchPhase.inningsBreak) return;
    _pushUndoSnapshot();

    final prev = currentInnings;
    final nextBatId = prev.bowlingTeamId;
    final nextBatName = prev.bowlingTeamName;
    final nextBatShort = prev.bowlingTeamShort;
    final nextBatXI = nextBatId == teamAId ? teamAXI : teamBXI;

    final nextBowlId = prev.battingTeamId;
    final nextBowlName = prev.battingTeamName;
    final nextBowlShort = prev.battingTeamShort;
    final nextBowlXI = nextBowlId == teamAId ? teamAXI : teamBXI;

    final nextInn = _buildFreshInnings(
      inningsNumber: prev.inningsNumber + 1,
      isSuperOver: prev.isSuperOver,
      superOverNumber: prev.superOverNumber,
      battingTeamId: nextBatId,
      battingTeamName: nextBatName,
      battingTeamShort: nextBatShort,
      bowlingTeamId: nextBowlId,
      bowlingTeamName: nextBowlName,
      bowlingTeamShort: nextBowlShort,
      oversLimit: prev.oversLimit,
      maxWickets: prev.maxWickets,
      target: prev.runs + 1,
      battingXI: nextBatXI,
      bowlingXI: nextBowlXI,
    );

    innings.add(nextInn);
    activeInningsIndex = innings.length - 1;
    phase = LiveMatchPhase.playing;
    isFreeHit = false;
    wheelPhase = WheelPhase.delivery;
    lastSpinSummary =
        '${nextInn.battingTeamShort} need ${nextInn.target} runs to win.';
  }

  void startSuperOver({
    required List<TeamPlayer> teamAXI,
    required List<TeamPlayer> teamBXI,
  }) {
    if (phase != LiveMatchPhase.tieDecision) return;
    _pushUndoSnapshot();

    final prev = currentInnings;
    final nextSuperOverNum = prev.isSuperOver ? prev.superOverNumber + 1 : 1;

    final batId = prev.battingTeamId;
    final batName = prev.battingTeamName;
    final batShort = prev.battingTeamShort;
    final batXI = batId == teamAId ? teamAXI : teamBXI;

    final bowlId = prev.bowlingTeamId;
    final bowlName = prev.bowlingTeamName;
    final bowlShort = prev.bowlingTeamShort;
    final bowlXI = bowlId == teamAId ? teamAXI : teamBXI;

    final superInn = _buildFreshInnings(
      inningsNumber: prev.inningsNumber + 1,
      isSuperOver: true,
      superOverNumber: nextSuperOverNum,
      battingTeamId: batId,
      battingTeamName: batName,
      battingTeamShort: batShort,
      bowlingTeamId: bowlId,
      bowlingTeamName: bowlName,
      bowlingTeamShort: bowlShort,
      oversLimit: 1,
      maxWickets: 2,
      target: null,
      battingXI: batXI,
      bowlingXI: bowlXI,
    );

    innings.add(superInn);
    activeInningsIndex = innings.length - 1;
    phase = LiveMatchPhase.playing;
    isFreeHit = false;
    wheelPhase = WheelPhase.delivery;
    lastSpinSummary =
        'Super Over${nextSuperOverNum > 1 ? ' #$nextSuperOverNum' : ''}! $batShort to bat first (1 over, 2 wickets max).';
  }

  void finalizeAsTie() {
    phase = LiveMatchPhase.completed;
    resultType = 'tie';
    winnerTeamId = null;
    resultSummary = 'Match Tied';
    lastSpinSummary = 'Match Tied';
  }

  void markAbandoned() {
    phase = LiveMatchPhase.abandoned;
    resultType = 'no_result';
    winnerTeamId = null;
    resultSummary = 'Match Abandoned (No Result)';
    lastSpinSummary = 'Match Abandoned (No Result)';
  }

  // ===========================================================================
  // SQLITE FINALIZATION PAYLOADS (Excludes Super Over from Official Stats)
  // ===========================================================================
  List<DbRow> buildDbInningsRows() {
    return innings.map((inn) {
      return <String, dynamic>{
        'match_id': matchId,
        'innings_number': inn.inningsNumber,
        'batting_team_id': inn.battingTeamId,
        'bowling_team_id': inn.bowlingTeamId,
        'runs': inn.runs,
        'wickets': inn.wickets,
        'balls_bowled': inn.legalBalls,
        'is_all_out': inn.isAllOut ? 1 : 0,
        'is_super_over': inn.isSuperOver ? 1 : 0,
      };
    }).toList();
  }

  /// Computes ranked Super Stars across both teams (main-match innings).
  List<MatchSuperStar> buildSuperStars() {
    final mainInnings = innings.where((i) => !i.isSuperOver).toList();
    if (mainInnings.isEmpty) return [];

    final Map<String, DbRow> agg = {};

    DbRow getOrCreate(int playerId, String name, int teamId, String teamShort) {
      final key = '${teamId}_$playerId';
      return agg.putIfAbsent(key, () {
        return <String, dynamic>{
          'playerId': playerId,
          'name': name,
          'teamId': teamId,
          'teamShort': teamShort,
          'didBat': false,
          'runs': 0,
          'ballsFaced': 0,
          'fours': 0,
          'sixes': 0,
          'isOut': false,
          'ballsBowled': 0,
          'maidens': 0,
          'runsConceded': 0,
          'wickets': 0,
          'catches': 0,
          'stumpings': 0,
          'runOuts': 0,
        };
      });
    }

    for (final inn in mainInnings) {
      for (final b in inn.batters) {
        final r = getOrCreate(
          b.playerId,
          b.name,
          inn.battingTeamId,
          inn.battingTeamShort,
        );
        if (b.didBat) {
          r['didBat'] = true;
          r['runs'] = (r['runs'] as int) + b.runs;
          r['ballsFaced'] = (r['ballsFaced'] as int) + b.balls;
          r['fours'] = (r['fours'] as int) + b.fours;
          r['sixes'] = (r['sixes'] as int) + b.sixes;
          r['isOut'] = b.isOut;
        }
      }

      for (final bw in inn.bowlers) {
        final r = getOrCreate(
          bw.playerId,
          bw.name,
          inn.bowlingTeamId,
          inn.bowlingTeamShort,
        );
        r['ballsBowled'] = (r['ballsBowled'] as int) + bw.balls;
        r['maidens'] = (r['maidens'] as int) + bw.maidens;
        r['runsConceded'] = (r['runsConceded'] as int) + bw.runsConceded;
        r['wickets'] = (r['wickets'] as int) + bw.wickets;
      }

      for (final f in inn.fielders) {
        final bwMatch = _firstOrNull(
          inn.bowlers.where((b) => b.playerId == f.playerId),
        );
        if (bwMatch == null) continue;
        final r = getOrCreate(
          f.playerId,
          bwMatch.name,
          inn.bowlingTeamId,
          inn.bowlingTeamShort,
        );
        r['catches'] = (r['catches'] as int) + f.catches;
        r['stumpings'] = (r['stumpings'] as int) + f.stumpings;
        r['runOuts'] = (r['runOuts'] as int) + f.runOuts;
      }
    }

    final stars = <MatchSuperStar>[];
    for (final r in agg.values) {
      final didBat = r['didBat'] as bool;
      final runs = r['runs'] as int;
      final ballsFaced = r['ballsFaced'] as int;
      final fours = r['fours'] as int;
      final sixes = r['sixes'] as int;
      final isOut = r['isOut'] as bool;
      final ballsBowled = r['ballsBowled'] as int;
      final maidens = r['maidens'] as int;
      final runsConceded = r['runsConceded'] as int;
      final wickets = r['wickets'] as int;
      final catches = r['catches'] as int;
      final stumpings = r['stumpings'] as int;
      final runOuts = r['runOuts'] as int;
      final teamId = r['teamId'] as int;

      final participated =
          didBat ||
          ballsBowled > 0 ||
          catches > 0 ||
          stumpings > 0 ||
          runOuts > 0;
      if (!participated) continue;

      final breakdown = RatingEngine.calculateMatchRating(
        format: format,
        didBat: didBat,
        runs: runs,
        ballsFaced: ballsFaced,
        fours: fours,
        sixes: sixes,
        isOut: isOut,
        ballsBowled: ballsBowled,
        maidens: maidens,
        runsConceded: runsConceded,
        wickets: wickets,
        catches: catches,
        stumpings: stumpings,
        runOuts: runOuts,
        isWinnerTeam:
            phase == LiveMatchPhase.completed && winnerTeamId == teamId,
      );

      final batSum = didBat ? '$runs${isOut ? '' : '*'}($ballsFaced)' : null;
      final bowlSum = ballsBowled > 0 ? '$wickets/$runsConceded' : null;

      final fieldParts = <String>[];
      if (catches > 0) fieldParts.add('${catches}c');
      if (stumpings > 0) fieldParts.add('${stumpings}st');
      if (runOuts > 0) fieldParts.add('${runOuts}ro');
      final fieldSum = fieldParts.isEmpty ? null : fieldParts.join(' ');

      stars.add(
        MatchSuperStar(
          playerId: r['playerId'] as int,
          playerName: r['name'] as String,
          teamId: teamId,
          teamShort: r['teamShort'] as String,
          battingSummary: batSum,
          bowlingSummary: bowlSum,
          fieldingSummary: fieldSum,
          breakdown: breakdown,
        ),
      );
    }

    stars.sort((a, b) => b.totalPoints.compareTo(a.totalPoints));

    if (stars.isNotEmpty && phase == LiveMatchPhase.completed) {
      stars[0] = stars[0].copyWith(isPotm: true);
    }
    return stars;
  }

  int? computePotmPlayerId() {
    if (phase != LiveMatchPhase.completed) return null;
    final stars = buildSuperStars();
    return stars.isEmpty ? null : stars.first.playerId;
  }

  List<DbRow> buildDbPlayerStatRows() {
    final rows = <DbRow>[];
    final mainInnings = innings.where((i) => !i.isSuperOver).toList();
    if (mainInnings.isEmpty) return rows;

    final Map<String, DbRow> combined = {};

    DbRow getOrCreate(int playerId, int teamId, int oppId) {
      final key = '${teamId}_$playerId';
      return combined.putIfAbsent(key, () {
        return <String, dynamic>{
          'match_id': matchId,
          'innings_number': 1,
          'player_id': playerId,
          'team_id': teamId,
          'opponent_team_id': oppId,
          'did_bat': 0,
          'runs_scored': 0,
          'balls_faced': 0,
          'fours': 0,
          'sixes': 0,
          'is_not_out': 0,
          'dismissal_type': null,
          'bowler_id': null,
          'fielder_id': null,
          'balls_bowled': 0,
          'maidens': 0,
          'runs_conceded': 0,
          'wickets_taken': 0,
          'wides': 0,
          'no_balls': 0,
          'dot_balls_faced': 0,
          'dot_balls_bowled': 0,
          'catches': 0,
          'stumpings': 0,
          'run_outs': 0,
          'match_rating': 0.0,
        };
      });
    }

    for (final inn in mainInnings) {
      for (final b in inn.batters) {
        final r = getOrCreate(b.playerId, inn.battingTeamId, inn.bowlingTeamId);
        if (b.didBat) {
          r['did_bat'] = 1;
          r['runs_scored'] = (r['runs_scored'] as int) + b.runs;
          r['balls_faced'] = (r['balls_faced'] as int) + b.balls;
          r['fours'] = (r['fours'] as int) + b.fours;
          r['sixes'] = (r['sixes'] as int) + b.sixes;
          r['is_not_out'] = b.isOut ? 0 : 1;
          r['dismissal_type'] = b.dismissalType;
          r['bowler_id'] = b.bowlerId;
          r['fielder_id'] = b.fielderId;
          r['dot_balls_faced'] = (r['dot_balls_faced'] as int) + b.dotBalls;
        }
      }

      for (final bw in inn.bowlers) {
        final r = getOrCreate(
          bw.playerId,
          inn.bowlingTeamId,
          inn.battingTeamId,
        );
        r['balls_bowled'] = (r['balls_bowled'] as int) + bw.balls;
        r['maidens'] = (r['maidens'] as int) + bw.maidens;
        r['runs_conceded'] = (r['runs_conceded'] as int) + bw.runsConceded;
        r['wickets_taken'] = (r['wickets_taken'] as int) + bw.wickets;
        r['wides'] = (r['wides'] as int) + bw.wides;
        r['no_balls'] = (r['no_balls'] as int) + bw.noBalls;
        r['dot_balls_bowled'] = (r['dot_balls_bowled'] as int) + bw.dotBalls;
      }

      for (final f in inn.fielders) {
        final r = getOrCreate(f.playerId, inn.bowlingTeamId, inn.battingTeamId);
        r['catches'] = (r['catches'] as int) + f.catches;
        r['stumpings'] = (r['stumpings'] as int) + f.stumpings;
        r['run_outs'] = (r['run_outs'] as int) + f.runOuts;
      }
    }

    for (final r in combined.values) {
      final didBat = (r['did_bat'] as int) == 1;
      final isNotOut = (r['is_not_out'] as int) == 1;
      final teamId = r['team_id'] as int;
      final breakdown = RatingEngine.calculateMatchRating(
        format: format,
        didBat: didBat,
        runs: r['runs_scored'] as int,
        ballsFaced: r['balls_faced'] as int,
        fours: r['fours'] as int,
        sixes: r['sixes'] as int,
        isOut: didBat && !isNotOut,
        ballsBowled: r['balls_bowled'] as int,
        maidens: r['maidens'] as int,
        runsConceded: r['runs_conceded'] as int,
        wickets: r['wickets_taken'] as int,
        catches: r['catches'] as int,
        stumpings: r['stumpings'] as int,
        runOuts: r['run_outs'] as int,
        isWinnerTeam:
            phase == LiveMatchPhase.completed && winnerTeamId == teamId,
      );
      r['match_rating'] = breakdown.totalPoints;
    }

    rows.addAll(combined.values);
    return rows;
  }

  // ===========================================================================
  // JSON SERIALIZATION (Mid-Match Resume & Undo)
  // ===========================================================================
  String toJsonString() => jsonEncode({
    'matchId': matchId,
    'format': format.name,
    'oversLimit': oversLimit,
    'teamAId': teamAId,
    'teamAName': teamAName,
    'teamAShort': teamAShort,
    'teamBId': teamBId,
    'teamBName': teamBName,
    'teamBShort': teamBShort,
    'innings': innings.map((i) => i.toJson()).toList(),
    'activeInningsIndex': activeInningsIndex,
    'wheelPhase': wheelPhase.name,
    'isFreeHit': isFreeHit,
    'pendingDismissalType': pendingDismissalType?.name,
    'lastSpinSummary': lastSpinSummary,
    'phase': phase.name,
    'resultType': resultType,
    'winnerTeamId': winnerTeamId,
    'resultSummary': resultSummary,
    'superOverDismissedBatterIds': superOverDismissedBatterIds,
    'superOverUsedBowlerIds': superOverUsedBowlerIds,
  });

  factory LiveMatchController.fromJsonString(String raw) {
    final m = jsonDecode(raw) as DbRow;
    final c = LiveMatchController(
      matchId: m['matchId'] as int,
      format: CricketFormat.fromString(m['format'] as String? ?? 't20'),
      oversLimit: m['oversLimit'] as int?,
      teamAId: m['teamAId'] as int,
      teamAName: m['teamAName'] as String,
      teamAShort: m['teamAShort'] as String,
      teamBId: m['teamBId'] as int,
      teamBName: m['teamBName'] as String,
      teamBShort: m['teamBShort'] as String,
      innings: [],
    );
    c._restoreFromJsonMap(m);
    return c;
  }

  void _restoreFromJsonMap(DbRow m) {
    innings = (m['innings'] as List<dynamic>)
        .map((e) => InningsState.fromJson(e as DbRow))
        .toList();
    activeInningsIndex = m['activeInningsIndex'] as int? ?? 0;
    wheelPhase = WheelPhase.values.firstWhere(
      (e) => e.name == (m['wheelPhase'] as String? ?? 'delivery'),
      orElse: () => WheelPhase.delivery,
    );
    isFreeHit = m['isFreeHit'] as bool? ?? false;
    final pendingStr = m['pendingDismissalType'] as String?;
    pendingDismissalType = pendingStr == null
        ? null
        : _firstOrNull(WheelOutcome.values.where((e) => e.name == pendingStr));
    lastSpinSummary = m['lastSpinSummary'] as String? ?? '';
    phase = LiveMatchPhase.fromString(m['phase'] as String? ?? 'playing');
    resultType = m['resultType'] as String?;
    winnerTeamId = m['winnerTeamId'] as int?;
    resultSummary = m['resultSummary'] as String?;
    superOverDismissedBatterIds =
        (m['superOverDismissedBatterIds'] as List<dynamic>? ?? [])
            .map((e) => e as int)
            .toList();
    superOverUsedBowlerIds =
        (m['superOverUsedBowlerIds'] as List<dynamic>? ?? [])
            .map((e) => e as int)
            .toList();
  }
}
