import 'dart:math' as math;

import '../models/match.dart';

typedef DbRowList = List<DbRow>;

class PlayerMatchRatingBreakdown {
  final double battingPoints;
  final double bowlingPoints;
  final double fieldingPoints;
  final double winBonus;

  const PlayerMatchRatingBreakdown({
    this.battingPoints = 0.0,
    this.bowlingPoints = 0.0,
    this.fieldingPoints = 0.0,
    this.winBonus = 0.0,
  });

  double get totalPoints =>
      battingPoints + bowlingPoints + fieldingPoints + winBonus;
}

class MatchSuperStar {
  final int playerId;
  final String playerName;
  final int teamId;
  final String teamShort;
  final String? battingSummary;
  final String? bowlingSummary;
  final String? fieldingSummary;
  final PlayerMatchRatingBreakdown breakdown;
  final bool isPotm;

  const MatchSuperStar({
    required this.playerId,
    required this.playerName,
    required this.teamId,
    required this.teamShort,
    this.battingSummary,
    this.bowlingSummary,
    this.fieldingSummary,
    required this.breakdown,
    this.isPotm = false,
  });

  double get totalPoints => breakdown.totalPoints;

  MatchSuperStar copyWith({bool? isPotm}) {
    return MatchSuperStar(
      playerId: playerId,
      playerName: playerName,
      teamId: teamId,
      teamShort: teamShort,
      battingSummary: battingSummary,
      bowlingSummary: bowlingSummary,
      fieldingSummary: fieldingSummary,
      breakdown: breakdown,
      isPotm: isPotm ?? this.isPotm,
    );
  }
}

class CouncilRatingRecord {
  final int councilId;
  final CricketFormat format;
  final String category; // 'team', 'batting', 'bowling', 'all_rounder'
  final int entityId;
  final double rating;
  final double rawEma;
  final double peakRating;
  final int matchesCounted;

  const CouncilRatingRecord({
    required this.councilId,
    required this.format,
    required this.category,
    required this.entityId,
    required this.rating,
    required this.rawEma,
    required this.peakRating,
    required this.matchesCounted,
  });

  String get lookupKey => '${category}_$entityId';

  DbRow toDbRow(String updatedAt) => <String, dynamic>{
    'council_id': councilId,
    'format': format.name,
    'category': category,
    'entity_id': entityId,
    'rating': rating,
    'raw_ema': rawEma,
    'peak_rating': peakRating,
    'matches_counted': matchesCounted,
    'updated_at': updatedAt,
  };

  factory CouncilRatingRecord.fromDbRow(DbRow map) {
    final rating = (map['rating'] as num?)?.toDouble() ?? 0.0;
    return CouncilRatingRecord(
      councilId: (map['council_id'] as num).toInt(),
      format: CricketFormat.fromString((map['format'] as String?) ?? 't20'),
      category: (map['category'] as String?) ?? 'team',
      entityId: (map['entity_id'] as num).toInt(),
      rating: rating,
      rawEma: (map['raw_ema'] as num?)?.toDouble() ?? rating,
      peakRating: (map['peak_rating'] as num?)?.toDouble() ?? rating,
      matchesCounted: (map['matches_counted'] as num?)?.toInt() ?? 0,
    );
  }
}

class _MutableRatingAcc {
  double rating;
  double peakRating;
  int matchesCounted;

  _MutableRatingAcc({
    this.rating = 0.0,
    this.peakRating = 0.0,
    this.matchesCounted = 0,
  });

  void recordPeak(double val) {
    if (val > peakRating) peakRating = val;
  }
}

class RatingEngine {
  /// Stage multiplier used across POTT and ICC Council ratings.
  static double stageMultiplier(MatchStage stage) {
    if (stage == MatchStage.finalMatch) return 1.25;
    if (stage.isKnockout) return 1.15;
    return 1.0;
  }

  static double _displayedFromRaw(double rawEma, int matchesCounted) {
    if (matchesCounted <= 0) return 0.0;
    final ramp = math.min(1.0, (matchesCounted + 2.0) / 10.0);
    return (rawEma * ramp).clamp(0.0, 1000.0);
  }

  /// Tier 1: Realistic single-match impact rating for Match Super Stars & POTM.
  static PlayerMatchRatingBreakdown calculateMatchRating({
    required CricketFormat format,
    required bool didBat,
    required int runs,
    required int ballsFaced,
    required int fours,
    required int sixes,
    required bool isOut,
    required int ballsBowled,
    required int maidens,
    required int runsConceded,
    required int wickets,
    required int catches,
    required int stumpings,
    required int runOuts,
    bool isWinnerTeam = false,
  }) {
    double batPts = 0.0;
    double bowlPts = 0.0;
    double fieldPts = 0.0;

    // 1. Batting Impact
    if (didBat) {
      batPts += runs * 1.0;
      batPts += fours * 1.0;
      batPts += sixes * 2.0;

      if (runs >= 100) {
        batPts += 30.0;
      } else if (runs >= 50) {
        batPts += 16.0;
      } else if (runs >= 30) {
        batPts += 8.0;
      }

      if (isOut && runs == 0 && ballsFaced > 0) {
        batPts -= 4.0;
      }

      if (ballsFaced >= 10) {
        final sr = (runs / ballsFaced) * 100.0;
        if (format == CricketFormat.t20) {
          if (sr >= 170) {
            batPts += 12.0;
          } else if (sr >= 150) {
            batPts += 8.0;
          } else if (sr >= 130) {
            batPts += 4.0;
          } else if (sr < 80) {
            batPts -= 10.0;
          } else if (sr < 100) {
            batPts -= 6.0;
          }
        } else if (format == CricketFormat.odi) {
          if (sr >= 120) {
            batPts += 10.0;
          } else if (sr >= 100) {
            batPts += 6.0;
          } else if (sr < 65) {
            batPts -= 6.0;
          }
        }
      }
    }

    // 2. Bowling Impact
    if (ballsBowled > 0) {
      bowlPts += wickets * 24.0;
      bowlPts += maidens * 12.0;

      if (wickets >= 5) {
        bowlPts += 25.0;
      } else if (wickets == 4) {
        bowlPts += 16.0;
      } else if (wickets == 3) {
        bowlPts += 8.0;
      }

      if (ballsBowled >= 12) {
        final eco = (runsConceded * 6.0) / ballsBowled;
        if (format == CricketFormat.t20) {
          if (eco <= 5.0) {
            bowlPts += 14.0;
          } else if (eco <= 6.5) {
            bowlPts += 9.0;
          } else if (eco <= 7.5) {
            bowlPts += 4.0;
          } else if (eco >= 12.0) {
            bowlPts -= 10.0;
          } else if (eco >= 10.0) {
            bowlPts -= 6.0;
          }
        } else if (format == CricketFormat.odi) {
          if (eco <= 3.5) {
            bowlPts += 12.0;
          } else if (eco <= 4.5) {
            bowlPts += 8.0;
          } else if (eco <= 5.5) {
            bowlPts += 4.0;
          } else if (eco >= 7.5) {
            bowlPts -= 6.0;
          }
        } else {
          if (eco <= 2.5) {
            bowlPts += 8.0;
          } else if (eco <= 3.2) {
            bowlPts += 4.0;
          }
        }
      }
    }

    // 3. Fielding Impact
    fieldPts += catches * 8.0;
    fieldPts += stumpings * 12.0;
    fieldPts += runOuts * 10.0;

    final hasContribution =
        didBat ||
        ballsBowled > 0 ||
        catches > 0 ||
        stumpings > 0 ||
        runOuts > 0;
    final winBonus = (isWinnerTeam && hasContribution) ? 3.0 : 0.0;

    return PlayerMatchRatingBreakdown(
      battingPoints: batPts,
      bowlingPoints: bowlPts,
      fieldingPoints: fieldPts,
      winBonus: winBonus,
    );
  }

  /// Tier 2: Weighted Tournament POTT contribution for a single match.
  static double calculatePottMatchContribution({
    required double matchRating,
    required MatchStage stage,
    required bool isPotm,
  }) {
    final weighted = matchRating * stageMultiplier(stage);
    final consistencyBonus = matchRating >= 35.0 ? 2.5 : 0.0;
    final potmBonus = isPotm ? 10.0 : 0.0;
    return weighted + consistencyBonus + potmBonus;
  }

  /// Tier 3: Team Star Score (combines total impact + per-match consistency).
  static double calculateTeamStarScore({
    required double totalMatchRating,
    required int matchesPlayed,
  }) {
    if (matchesPlayed <= 0) return 0.0;
    final avg = totalMatchRating / matchesPlayed;
    return totalMatchRating + (avg * 1.25);
  }

  /// Tier 4 (Incremental O(1) Update): Updates ONLY the 2 teams, match participants,
  /// and inactive players of those 2 teams — mathematically identical to full replay
  /// while staying instant at 20,000+ matches.
  static List<CouncilRatingRecord> applyIncrementalMatchUpdate({
    required int councilId,
    required CricketFormat format,
    required DbRow matchRow,
    required DbRowList matchPlayerRows,
    required DbRowList matchInningsRows,
    required Map<String, CouncilRatingRecord> existingRatings,
    required Set<int> inactivePlayerIds,
  }) {
    final teamAId = (matchRow['team_a_id'] as num).toInt();
    final teamBId = (matchRow['team_b_id'] as num).toInt();
    final status = (matchRow['status'] as String?) ?? '';
    final resultType = matchRow['result_type'] as String?;
    final winnerId = (matchRow['winner_team_id'] as num?)?.toInt();
    final stage = MatchStage.fromString(
      (matchRow['match_stage'] as String?) ?? 'match',
    );
    final stageMult = stageMultiplier(stage);

    final Map<String, CouncilRatingRecord> updated = {};

    CouncilRatingRecord? latestOf(String cat, int entityId) {
      final k = '${cat}_$entityId';
      return updated[k] ?? existingRatings[k];
    }

    final existingTeamA = existingRatings['team_$teamAId'];
    final existingTeamB = existingRatings['team_$teamBId'];
    final preRatingA = existingTeamA?.rating ?? 500.0;
    final preRatingB = existingTeamB?.rating ?? 500.0;

    // 1. Update Team Elo Rating (Completed matches only)
    if (status == 'completed' && resultType != 'no_result') {
      final expectedA =
          1.0 / (1.0 + math.pow(10.0, (preRatingB - preRatingA) / 250.0));
      final expectedB = 1.0 - expectedA;

      double actualA = 0.5;
      double actualB = 0.5;
      if (resultType == 'super_over' && winnerId != null) {
        actualA = winnerId == teamAId ? 0.85 : 0.15;
        actualB = 1.0 - actualA;
      } else if (winnerId == teamAId) {
        actualA = 1.0;
        actualB = 0.0;
      } else if (winnerId == teamBId) {
        actualA = 0.0;
        actualB = 1.0;
      }

      double marginMult = 1.0;
      if (matchInningsRows.length >= 2 && resultType == 'normal') {
        final r1 = (matchInningsRows[0]['runs'] as num?)?.toInt() ?? 0;
        final r2 = (matchInningsRows[1]['runs'] as num?)?.toInt() ?? 0;
        final runDiff = (r1 - r2).abs();
        marginMult = 1.0 + math.min(0.25, runDiff / 200.0);
      }

      final k = 38.0 * stageMult * marginMult;
      final newRatingA = (preRatingA + k * (actualA - expectedA)).clamp(
        50.0,
        1000.0,
      );
      final newRatingB = (preRatingB + k * (actualB - expectedB)).clamp(
        50.0,
        1000.0,
      );

      final recA = CouncilRatingRecord(
        councilId: councilId,
        format: format,
        category: 'team',
        entityId: teamAId,
        rating: newRatingA,
        rawEma: newRatingA,
        peakRating: math.max(existingTeamA?.peakRating ?? 500.0, newRatingA),
        matchesCounted: (existingTeamA?.matchesCounted ?? 0) + 1,
      );
      final recB = CouncilRatingRecord(
        councilId: councilId,
        format: format,
        category: 'team',
        entityId: teamBId,
        rating: newRatingB,
        rawEma: newRatingB,
        peakRating: math.max(existingTeamB?.peakRating ?? 500.0, newRatingB),
        matchesCounted: (existingTeamB?.matchesCounted ?? 0) + 1,
      );
      updated[recA.lookupKey] = recA;
      updated[recB.lookupKey] = recB;
    }

    final Set<int> touchedPlayerIds = {};
    final Set<int> playedPlayerIds = {};

    // 2. Update Batter & Bowler Ratings for Match Participants
    for (final row in matchPlayerRows) {
      final pid = (row['player_id'] as num).toInt();
      final tid = (row['team_id'] as num).toInt();
      final oppId = (row['opponent_team_id'] as num).toInt();
      playedPlayerIds.add(pid);

      final oppPreRating = oppId == teamAId ? preRatingA : preRatingB;
      final oppMult = (0.85 + (oppPreRating / 500.0) * 0.25).clamp(0.85, 1.25);

      final didBat = ((row['did_bat'] as num?)?.toInt() ?? 0) == 1;
      final runs = (row['runs_scored'] as num?)?.toInt() ?? 0;
      final ballsFaced = (row['balls_faced'] as num?)?.toInt() ?? 0;
      final fours = (row['fours'] as num?)?.toInt() ?? 0;
      final sixes = (row['sixes'] as num?)?.toInt() ?? 0;
      final isNotOut = ((row['is_not_out'] as num?)?.toInt() ?? 0) == 1;
      final ballsBowled = (row['balls_bowled'] as num?)?.toInt() ?? 0;
      final maidens = (row['maidens'] as num?)?.toInt() ?? 0;
      final runsConceded = (row['runs_conceded'] as num?)?.toInt() ?? 0;
      final wickets = (row['wickets_taken'] as num?)?.toInt() ?? 0;
      final catches = (row['catches'] as num?)?.toInt() ?? 0;
      final stumpings = (row['stumpings'] as num?)?.toInt() ?? 0;
      final runOuts = (row['run_outs'] as num?)?.toInt() ?? 0;

      final breakdown = calculateMatchRating(
        format: format,
        didBat: didBat,
        runs: runs,
        ballsFaced: ballsFaced,
        fours: fours,
        sixes: sixes,
        isOut: didBat && !isNotOut,
        ballsBowled: ballsBowled,
        maidens: maidens,
        runsConceded: runsConceded,
        wickets: wickets,
        catches: catches,
        stumpings: stumpings,
        runOuts: runOuts,
        isWinnerTeam: status == 'completed' && winnerId == tid,
      );

      if (didBat) {
        final perf =
            (math.max(0.0, breakdown.battingPoints) *
                    11.5 *
                    oppMult *
                    stageMult)
                .clamp(0.0, 1000.0);
        final prev = latestOf('batting', pid);
        final prevCnt = prev?.matchesCounted ?? 0;
        final newRaw = prevCnt == 0
            ? perf
            : ((prev?.rawEma ?? 0.0) * 0.80) + (perf * 0.20);
        final newCnt = prevCnt + 1;
        final disp = _displayedFromRaw(newRaw, newCnt);
        final rec = CouncilRatingRecord(
          councilId: councilId,
          format: format,
          category: 'batting',
          entityId: pid,
          rating: disp,
          rawEma: newRaw,
          peakRating: math.max(prev?.peakRating ?? 0.0, disp),
          matchesCounted: newCnt,
        );
        updated[rec.lookupKey] = rec;
        touchedPlayerIds.add(pid);
      }

      if (ballsBowled > 0) {
        final perf =
            (math.max(0.0, breakdown.bowlingPoints) *
                    11.5 *
                    oppMult *
                    stageMult)
                .clamp(0.0, 1000.0);
        final prev = latestOf('bowling', pid);
        final prevCnt = prev?.matchesCounted ?? 0;
        final newRaw = prevCnt == 0
            ? perf
            : ((prev?.rawEma ?? 0.0) * 0.80) + (perf * 0.20);
        final newCnt = prevCnt + 1;
        final disp = _displayedFromRaw(newRaw, newCnt);
        final rec = CouncilRatingRecord(
          councilId: councilId,
          format: format,
          category: 'bowling',
          entityId: pid,
          rating: disp,
          rawEma: newRaw,
          peakRating: math.max(prev?.peakRating ?? 0.0, disp),
          matchesCounted: newCnt,
        );
        updated[rec.lookupKey] = rec;
        touchedPlayerIds.add(pid);
      }
    }

    // 3. Apply 1.5% missed-match decay to inactive players of Team A & Team B
    for (final pid in inactivePlayerIds) {
      if (playedPlayerIds.contains(pid)) continue;

      final prevBat = existingRatings['batting_$pid'];
      if (prevBat != null && prevBat.matchesCounted > 0) {
        final newRaw = prevBat.rawEma * 0.985;
        final disp = _displayedFromRaw(newRaw, prevBat.matchesCounted);
        updated['batting_$pid'] = CouncilRatingRecord(
          councilId: councilId,
          format: format,
          category: 'batting',
          entityId: pid,
          rating: disp,
          rawEma: newRaw,
          peakRating: prevBat.peakRating,
          matchesCounted: prevBat.matchesCounted,
        );
        touchedPlayerIds.add(pid);
      }

      final prevBowl = existingRatings['bowling_$pid'];
      if (prevBowl != null && prevBowl.matchesCounted > 0) {
        final newRaw = prevBowl.rawEma * 0.985;
        final disp = _displayedFromRaw(newRaw, prevBowl.matchesCounted);
        updated['bowling_$pid'] = CouncilRatingRecord(
          councilId: councilId,
          format: format,
          category: 'bowling',
          entityId: pid,
          rating: disp,
          rawEma: newRaw,
          peakRating: prevBowl.peakRating,
          matchesCounted: prevBowl.matchesCounted,
        );
        touchedPlayerIds.add(pid);
      }
    }

    // 4. Recompute All-Rounder Ratings (official ICC formula: Bat * Bowl / 1000)
    for (final pid in touchedPlayerIds) {
      final batRec = latestOf('batting', pid);
      final bowlRec = latestOf('bowling', pid);
      if (batRec == null ||
          bowlRec == null ||
          batRec.matchesCounted <= 0 ||
          bowlRec.matchesCounted <= 0) {
        continue;
      }
      final ar = (batRec.rating * bowlRec.rating) / 1000.0;
      final prevAr = existingRatings['all_rounder_$pid'];
      updated['all_rounder_$pid'] = CouncilRatingRecord(
        councilId: councilId,
        format: format,
        category: 'all_rounder',
        entityId: pid,
        rating: ar,
        rawEma: ar,
        peakRating: math.max(prevAr?.peakRating ?? 0.0, ar),
        matchesCounted: math.max(batRec.matchesCounted, bowlRec.matchesCounted),
      );
    }

    return updated.values.toList();
  }

  /// Tier 4 (Full Replay Fallback — used only when deleting a finalized match).
  static List<CouncilRatingRecord> computeCouncilRatings({
    required int councilId,
    required CricketFormat format,
    required DbRowList chronologicalMatches,
    required Map<int, DbRowList> statsByMatchId,
    required Map<int, DbRowList> inningsByMatchId,
  }) {
    final Map<int, _MutableRatingAcc> teamRatings = {};
    final Map<int, _MutableRatingAcc> batEma = {};
    final Map<int, _MutableRatingAcc> bowlEma = {};
    final Map<int, double> batDisplayedPeak = {};
    final Map<int, double> bowlDisplayedPeak = {};
    final Map<int, double> arDisplayedPeak = {};
    final Map<int, Set<int>> knownPlayersByTeam = {};

    _MutableRatingAcc getTeam(int teamId) => teamRatings.putIfAbsent(
      teamId,
      () => _MutableRatingAcc(rating: 500.0, peakRating: 500.0),
    );

    for (final m in chronologicalMatches) {
      final matchId = (m['id'] as num).toInt();
      final teamAId = (m['team_a_id'] as num).toInt();
      final teamBId = (m['team_b_id'] as num).toInt();
      final status = (m['status'] as String?) ?? '';
      final resultType = m['result_type'] as String?;
      final winnerId = (m['winner_team_id'] as num?)?.toInt();
      final stage = MatchStage.fromString(
        (m['match_stage'] as String?) ?? 'match',
      );
      final stageMult = stageMultiplier(stage);

      final teamA = getTeam(teamAId);
      final teamB = getTeam(teamBId);

      final preRatingA = teamA.rating;
      final preRatingB = teamB.rating;

      if (status == 'completed' && resultType != 'no_result') {
        teamA.matchesCounted++;
        teamB.matchesCounted++;

        final expectedA =
            1.0 / (1.0 + math.pow(10.0, (preRatingB - preRatingA) / 250.0));
        final expectedB = 1.0 - expectedA;

        double actualA = 0.5;
        double actualB = 0.5;
        if (resultType == 'super_over' && winnerId != null) {
          actualA = winnerId == teamAId ? 0.85 : 0.15;
          actualB = 1.0 - actualA;
        } else if (winnerId == teamAId) {
          actualA = 1.0;
          actualB = 0.0;
        } else if (winnerId == teamBId) {
          actualA = 0.0;
          actualB = 1.0;
        }

        double marginMult = 1.0;
        final innRows = inningsByMatchId[matchId] ?? const [];
        if (innRows.length >= 2 && resultType == 'normal') {
          final r1 = (innRows[0]['runs'] as num?)?.toInt() ?? 0;
          final r2 = (innRows[1]['runs'] as num?)?.toInt() ?? 0;
          final runDiff = (r1 - r2).abs();
          marginMult = 1.0 + math.min(0.25, runDiff / 200.0);
        }

        final k = 38.0 * stageMult * marginMult;
        teamA.rating = (teamA.rating + k * (actualA - expectedA)).clamp(
          50.0,
          1000.0,
        );
        teamB.rating = (teamB.rating + k * (actualB - expectedB)).clamp(
          50.0,
          1000.0,
        );
        teamA.recordPeak(teamA.rating);
        teamB.recordPeak(teamB.rating);
      }

      final playerRows = statsByMatchId[matchId] ?? const [];
      final Set<int> playedTeamA = {};
      final Set<int> playedTeamB = {};

      for (final row in playerRows) {
        final pid = (row['player_id'] as num).toInt();
        final tid = (row['team_id'] as num).toInt();
        final oppId = (row['opponent_team_id'] as num).toInt();

        if (tid == teamAId) playedTeamA.add(pid);
        if (tid == teamBId) playedTeamB.add(pid);
        knownPlayersByTeam.putIfAbsent(tid, () => <int>{}).add(pid);

        final oppPreRating = oppId == teamAId ? preRatingA : preRatingB;
        final oppMult = (0.85 + (oppPreRating / 500.0) * 0.25).clamp(
          0.85,
          1.25,
        );

        final didBat = ((row['did_bat'] as num?)?.toInt() ?? 0) == 1;
        final runs = (row['runs_scored'] as num?)?.toInt() ?? 0;
        final ballsFaced = (row['balls_faced'] as num?)?.toInt() ?? 0;
        final fours = (row['fours'] as num?)?.toInt() ?? 0;
        final sixes = (row['sixes'] as num?)?.toInt() ?? 0;
        final isNotOut = ((row['is_not_out'] as num?)?.toInt() ?? 0) == 1;
        final ballsBowled = (row['balls_bowled'] as num?)?.toInt() ?? 0;
        final maidens = (row['maidens'] as num?)?.toInt() ?? 0;
        final runsConceded = (row['runs_conceded'] as num?)?.toInt() ?? 0;
        final wickets = (row['wickets_taken'] as num?)?.toInt() ?? 0;
        final catches = (row['catches'] as num?)?.toInt() ?? 0;
        final stumpings = (row['stumpings'] as num?)?.toInt() ?? 0;
        final runOuts = (row['run_outs'] as num?)?.toInt() ?? 0;

        final breakdown = calculateMatchRating(
          format: format,
          didBat: didBat,
          runs: runs,
          ballsFaced: ballsFaced,
          fours: fours,
          sixes: sixes,
          isOut: didBat && !isNotOut,
          ballsBowled: ballsBowled,
          maidens: maidens,
          runsConceded: runsConceded,
          wickets: wickets,
          catches: catches,
          stumpings: stumpings,
          runOuts: runOuts,
          isWinnerTeam: status == 'completed' && winnerId == tid,
        );

        if (didBat) {
          final perf =
              (math.max(0.0, breakdown.battingPoints) *
                      11.5 *
                      oppMult *
                      stageMult)
                  .clamp(0.0, 1000.0);
          final acc = batEma.putIfAbsent(pid, () => _MutableRatingAcc());
          acc.rating = acc.matchesCounted == 0
              ? perf
              : (acc.rating * 0.80) + (perf * 0.20);
          acc.matchesCounted++;
          final disp = _displayedFromRaw(acc.rating, acc.matchesCounted);
          if (disp > (batDisplayedPeak[pid] ?? 0.0)) {
            batDisplayedPeak[pid] = disp;
          }
        }

        if (ballsBowled > 0) {
          final perf =
              (math.max(0.0, breakdown.bowlingPoints) *
                      11.5 *
                      oppMult *
                      stageMult)
                  .clamp(0.0, 1000.0);
          final acc = bowlEma.putIfAbsent(pid, () => _MutableRatingAcc());
          acc.rating = acc.matchesCounted == 0
              ? perf
              : (acc.rating * 0.80) + (perf * 0.20);
          acc.matchesCounted++;
          final disp = _displayedFromRaw(acc.rating, acc.matchesCounted);
          if (disp > (bowlDisplayedPeak[pid] ?? 0.0)) {
            bowlDisplayedPeak[pid] = disp;
          }
        }

        final bAcc = batEma[pid];
        final bwAcc = bowlEma[pid];
        if (bAcc != null &&
            bwAcc != null &&
            bAcc.matchesCounted > 0 &&
            bwAcc.matchesCounted > 0) {
          final ar =
              (_displayedFromRaw(bAcc.rating, bAcc.matchesCounted) *
                  _displayedFromRaw(bwAcc.rating, bwAcc.matchesCounted)) /
              1000.0;
          if (ar > (arDisplayedPeak[pid] ?? 0.0)) {
            arDisplayedPeak[pid] = ar;
          }
        }
      }

      void applyDecay(int teamId, Set<int> playedIds) {
        final known = knownPlayersByTeam[teamId];
        if (known == null) return;
        for (final pid in known) {
          if (playedIds.contains(pid)) continue;
          final b = batEma[pid];
          if (b != null) b.rating *= 0.985;
          final bw = bowlEma[pid];
          if (bw != null) bw.rating *= 0.985;
        }
      }

      applyDecay(teamAId, playedTeamA);
      applyDecay(teamBId, playedTeamB);
    }

    final records = <CouncilRatingRecord>[];

    for (final entry in teamRatings.entries) {
      if (entry.value.matchesCounted <= 0) continue;
      records.add(
        CouncilRatingRecord(
          councilId: councilId,
          format: format,
          category: 'team',
          entityId: entry.key,
          rating: entry.value.rating,
          rawEma: entry.value.rating,
          peakRating: entry.value.peakRating,
          matchesCounted: entry.value.matchesCounted,
        ),
      );
    }

    for (final entry in batEma.entries) {
      if (entry.value.matchesCounted <= 0) continue;
      final disp = _displayedFromRaw(
        entry.value.rating,
        entry.value.matchesCounted,
      );
      records.add(
        CouncilRatingRecord(
          councilId: councilId,
          format: format,
          category: 'batting',
          entityId: entry.key,
          rating: disp,
          rawEma: entry.value.rating,
          peakRating: math.max(disp, batDisplayedPeak[entry.key] ?? disp),
          matchesCounted: entry.value.matchesCounted,
        ),
      );
    }

    for (final entry in bowlEma.entries) {
      if (entry.value.matchesCounted <= 0) continue;
      final disp = _displayedFromRaw(
        entry.value.rating,
        entry.value.matchesCounted,
      );
      records.add(
        CouncilRatingRecord(
          councilId: councilId,
          format: format,
          category: 'bowling',
          entityId: entry.key,
          rating: disp,
          rawEma: entry.value.rating,
          peakRating: math.max(disp, bowlDisplayedPeak[entry.key] ?? disp),
          matchesCounted: entry.value.matchesCounted,
        ),
      );
    }

    for (final pid in batEma.keys) {
      final bAcc = batEma[pid];
      final bwAcc = bowlEma[pid];
      if (bAcc == null ||
          bwAcc == null ||
          bAcc.matchesCounted <= 0 ||
          bwAcc.matchesCounted <= 0) {
        continue;
      }
      final ar =
          (_displayedFromRaw(bAcc.rating, bAcc.matchesCounted) *
              _displayedFromRaw(bwAcc.rating, bwAcc.matchesCounted)) /
          1000.0;
      records.add(
        CouncilRatingRecord(
          councilId: councilId,
          format: format,
          category: 'all_rounder',
          entityId: pid,
          rating: ar,
          rawEma: ar,
          peakRating: math.max(ar, arDisplayedPeak[pid] ?? ar),
          matchesCounted: math.max(bAcc.matchesCounted, bwAcc.matchesCounted),
        ),
      );
    }

    return records;
  }
}
