import '../models/match.dart';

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

class RatingEngine {
  /// Realistic single-match impact rating for Match Super Stars & POTM.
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

      // Milestone bonus (highest tier only)
      if (runs >= 100) {
        batPts += 30.0;
      } else if (runs >= 50) {
        batPts += 16.0;
      } else if (runs >= 30) {
        batPts += 8.0;
      }

      // Duck penalty
      if (isOut && runs == 0 && ballsFaced > 0) {
        batPts -= 4.0;
      }

      // Strike Rate impact (minimum 10 balls faced)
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

      // Wicket haul bonus
      if (wickets >= 5) {
        bowlPts += 25.0;
      } else if (wickets == 4) {
        bowlPts += 16.0;
      } else if (wickets == 3) {
        bowlPts += 8.0;
      }

      // Economy impact (minimum 2 overs = 12 legal balls)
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

    // Subtle winning-side edge on completed matches if player contributed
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
}
