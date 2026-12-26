import 'package:sqflite/sqflite.dart';

import '../models/award.dart';
import '../models/match.dart';
import 'rating_engine.dart';

class _AwardPlayerAcc {
  final int playerId;
  String name;
  String? photoPath;
  int jerseyNumber;
  String teamShort;
  final Set<int> matchIds = {};

  int batInn = 0;
  int notOuts = 0;
  int runs = 0;
  int ballsFaced = 0;
  int fours = 0;
  int sixes = 0;
  int fifties = 0;
  int hundreds = 0;

  int highScore = -1;
  bool highScoreNotOut = false;
  int highScoreBalls = 0;
  String highScoreOpp = '';

  int bowlInn = 0;
  int ballsBowled = 0;
  int maidens = 0;
  int runsConceded = 0;
  int wickets = 0;
  int threeW = 0;

  int bestBowlWkts = -1;
  int bestBowlRuns = 9999;
  int bestBowlBalls = 0;
  String bestBowlOpp = '';

  int catches = 0;
  int stumpings = 0;
  int runOuts = 0;

  int potmCount = 0;
  double totalMatchRating = 0.0;
  double weightedMvpRating = 0.0;
  double weightedBatRating = 0.0;
  double weightedBowlRating = 0.0;

  _AwardPlayerAcc({
    required this.playerId,
    required this.name,
    this.photoPath,
    this.jerseyNumber = 0,
    this.teamShort = '',
  });

  int get matches => matchIds.length;
  int get dismissals => batInn - notOuts;
  double get batAvg =>
      dismissals > 0 ? runs / dismissals : (runs > 0 ? runs.toDouble() : 0.0);
  double get batSr => ballsFaced > 0 ? (runs / ballsFaced) * 100.0 : 0.0;
  double get bowlEco =>
      ballsBowled > 0 ? (runsConceded * 6.0) / ballsBowled : 999.0;
  double get bowlAvg => wickets > 0 ? runsConceded / wickets : 999.0;
  int get totalFieldDis => catches + stumpings + runOuts;
  double get avgMatchRating => matches > 0 ? totalMatchRating / matches : 0.0;
  double get allRounderScore => (batInn > 0 && bowlInn > 0)
      ? (weightedBatRating + weightedBowlRating)
      : -9999.0;
}

class _AwardTeamAcc {
  final int teamId;
  String name;
  String shortName;
  String? logoPath;

  int matches = 0;
  int won = 0;
  int lost = 0;
  int tied = 0;
  int titles = 0;
  int nrrRunsFor = 0;
  int nrrBallsFor = 0;
  int nrrRunsAgainst = 0;
  int nrrBallsAgainst = 0;

  _AwardTeamAcc({
    required this.teamId,
    required this.name,
    required this.shortName,
    this.logoPath,
  });

  int get decided => won + lost + tied;
  double get winPct => decided > 0 ? (won / decided) * 100.0 : 0.0;
  double get nrr {
    final rf = nrrBallsFor == 0 ? 0.0 : (nrrRunsFor * 6.0) / nrrBallsFor;
    final ra = nrrBallsAgainst == 0
        ? 0.0
        : (nrrRunsAgainst * 6.0) / nrrBallsAgainst;
    return rf - ra;
  }

  double get powerScore {
    final clampedNrr = nrr.clamp(-3.0, 3.0).toDouble();
    return (won * 20.0) +
        (tied * 8.0) +
        (titles * 35.0) +
        (winPct * 0.5) +
        (clampedNrr * 8.0);
  }
}

class AwardsEngine {
  static String _oversFmt(int balls) => '${balls ~/ 6}.${balls % 6}';

  /// Retroactively freezes awards for all already-completed tournaments and past years.
  static Future<void> backfillAllAwardsOnDb(Database db) async {
    // 1. Completed tournaments
    final completedEditions = await db.query(
      'tournament_editions',
      columns: ['id'],
      where: "status = 'completed'",
    );
    for (final row in completedEditions) {
      final edId = (row['id'] as num).toInt();
      await generateTournamentAwardsOnDb(db, edId);
    }

    // 2. Past years (< current_year) across all councils with finalized matches
    final yearRows = await db.query(
      'app_settings',
      where: 'key = ?',
      whereArgs: ['current_year'],
      limit: 1,
    );
    final currentYear = yearRows.isNotEmpty
        ? (int.tryParse(yearRows.first['value'] as String) ?? 2025)
        : 2025;

    final pastCouncilYears = await db.rawQuery(
      '''
      SELECT DISTINCT c.council_id, m.year
      FROM matches m
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      WHERE m.status IN ('completed', 'abandoned')
        AND m.year < ?
      ORDER BY m.year ASC
    ''',
      [currentYear],
    );

    for (final row in pastCouncilYears) {
      final cid = (row['council_id'] as num).toInt();
      final yr = (row['year'] as num).toInt();
      await generateAnnualAwardsForCouncilYearOnDb(db, cid, yr);
    }
  }

  /// Generates & freezes up to 10 prestigious awards when a tournament finishes.
  static Future<List<AwardRecord>> generateTournamentAwardsOnDb(
    Database db,
    int editionId,
  ) async {
    final edRows = await db.rawQuery(
      '''
      SELECT te.*,
             comp.name AS competition_name,
             comp.council_id,
             c.name AS council_name,
             wt.name AS winner_name,
             wt.short_name AS winner_short,
             wt.logo_path AS winner_logo
      FROM tournament_editions te
      INNER JOIN competitions comp ON te.competition_id = comp.id
      INNER JOIN councils c ON comp.council_id = c.id
      LEFT JOIN teams wt ON te.winner_team_id = wt.id
      WHERE te.id = ?
      LIMIT 1
    ''',
      [editionId],
    );

    if (edRows.isEmpty) return [];
    final ed = edRows.first;
    final councilId = (ed['council_id'] as num).toInt();
    final councilName = (ed['council_name'] as String?) ?? '';
    final year = (ed['year'] as num).toInt();
    final seasonNum = (ed['season_number'] as num?)?.toInt() ?? 1;
    final compName = (ed['competition_name'] as String?) ?? 'Tournament';
    final editionLabel = '$compName • Season $seasonNum';
    final winnerTeamId = (ed['winner_team_id'] as num?)?.toInt();

    // Determine primary format played in this tournament
    final fmtRows = await db.rawQuery(
      '''
      SELECT format, COUNT(*) AS cnt
      FROM matches
      WHERE edition_id = ? AND status IN ('completed', 'abandoned')
      GROUP BY format
      ORDER BY cnt DESC
      LIMIT 1
    ''',
      [editionId],
    );
    final primaryFormat = fmtRows.isNotEmpty
        ? ((fmtRows.first['format'] as String?) ?? 'all')
        : 'all';

    final now = DateTime.now();
    final awards = <AwardRecord>[];

    // 1. Tournament Champion (Winner Team)
    if (winnerTeamId != null) {
      final wMatches = await db.rawQuery(
        '''
        SELECT status, winner_team_id
        FROM matches
        WHERE edition_id = ?
          AND (team_a_id = ? OR team_b_id = ?)
          AND status IN ('completed', 'abandoned')
      ''',
        [editionId, winnerTeamId, winnerTeamId],
      );
      int won = 0;
      int lost = 0;
      for (final m in wMatches) {
        final wid = (m['winner_team_id'] as num?)?.toInt();
        if (wid == winnerTeamId) {
          won++;
        } else if (wid != null) {
          lost++;
        }
      }

      awards.add(
        AwardRecord(
          councilId: councilId,
          councilName: councilName,
          year: year,
          editionId: editionId,
          editionName: editionLabel,
          format: primaryFormat,
          scope: AwardScope.tournament,
          awardType: 'champion',
          awardTitle: 'TOURNAMENT CHAMPION',
          recipientType: AwardRecipientType.team,
          recipientId: winnerTeamId,
          recipientName: (ed['winner_name'] as String?) ?? 'Champion',
          recipientSub: (ed['winner_short'] as String?) ?? '',
          recipientImage: ed['winner_logo'] as String?,
          statHeadline: 'CHAMPIONS',
          statDetails: wMatches.isNotEmpty
              ? '${wMatches.length} Matches  •  $won Won  •  $lost Lost'
              : 'Season $seasonNum Title Winners',
          prestigeRank: 1,
          createdAt: now,
        ),
      );
    }

    // Aggregate all player stats for this tournament edition
    final statRows = await db.rawQuery(
      '''
      SELECT mps.*,
             p.name AS player_name,
             p.photo_path AS player_photo,
             p.jersey_number AS player_jersey,
             t.short_name AS team_short,
             ot.short_name AS opp_short,
             m.match_stage,
             m.potm_player_id,
             m.format AS match_format
      FROM match_player_stats mps
      INNER JOIN matches m ON mps.match_id = m.id
      INNER JOIN players p ON mps.player_id = p.id
      INNER JOIN teams t ON mps.team_id = t.id
      INNER JOIN teams ot ON mps.opponent_team_id = ot.id
      WHERE m.edition_id = ?
        AND m.status IN ('completed', 'abandoned')
    ''',
      [editionId],
    );

    final players = _aggregatePlayers(statRows);

    if (players.isNotEmpty) {
      // 2. Player of the Tournament (POTT)
      final pottList = List<_AwardPlayerAcc>.from(players)
        ..sort((a, b) => b.weightedMvpRating.compareTo(a.weightedMvpRating));
      final pott = pottList.first;
      awards.add(
        AwardRecord(
          councilId: councilId,
          councilName: councilName,
          year: year,
          editionId: editionId,
          editionName: editionLabel,
          format: primaryFormat,
          scope: AwardScope.tournament,
          awardType: 'pott',
          awardTitle: 'PLAYER OF THE TOURNAMENT',
          recipientType: AwardRecipientType.player,
          recipientId: pott.playerId,
          recipientName: pott.name,
          recipientSub: pott.teamShort,
          recipientImage: pott.photoPath,
          recipientJersey: pott.jerseyNumber,
          statHeadline: '${pott.weightedMvpRating.toStringAsFixed(0)} POTT PTS',
          statDetails:
              '${pott.matches}M  •  ${pott.runs} Runs  •  ${pott.wickets} Wkts${pott.potmCount > 0 ? '  •  ${pott.potmCount} POTM' : ''}',
          prestigeRank: 2,
          createdAt: now,
        ),
      );

      // 3. Golden Bat (Most Runs)
      final runScorers = players.where((p) => p.runs > 0).toList()
        ..sort((a, b) {
          final c = b.runs.compareTo(a.runs);
          return c != 0 ? c : b.batAvg.compareTo(a.batAvg);
        });
      if (runScorers.isNotEmpty) {
        final gb = runScorers.first;
        awards.add(
          AwardRecord(
            councilId: councilId,
            councilName: councilName,
            year: year,
            editionId: editionId,
            editionName: editionLabel,
            format: primaryFormat,
            scope: AwardScope.tournament,
            awardType: 'golden_bat',
            awardTitle: 'GOLDEN BAT',
            recipientType: AwardRecipientType.player,
            recipientId: gb.playerId,
            recipientName: gb.name,
            recipientSub: gb.teamShort,
            recipientImage: gb.photoPath,
            recipientJersey: gb.jerseyNumber,
            statHeadline: '${gb.runs} RUNS',
            statDetails:
                '${gb.batInn} Inn  •  Avg ${gb.batAvg.toStringAsFixed(1)}  •  SR ${gb.batSr.toStringAsFixed(1)}',
            prestigeRank: 3,
            createdAt: now,
          ),
        );
      }

      // 4. Golden Ball (Most Wickets)
      final wicketTakers = players.where((p) => p.wickets > 0).toList()
        ..sort((a, b) {
          final c = b.wickets.compareTo(a.wickets);
          return c != 0 ? c : a.bowlEco.compareTo(b.bowlEco);
        });
      if (wicketTakers.isNotEmpty) {
        final gbl = wicketTakers.first;
        awards.add(
          AwardRecord(
            councilId: councilId,
            councilName: councilName,
            year: year,
            editionId: editionId,
            editionName: editionLabel,
            format: primaryFormat,
            scope: AwardScope.tournament,
            awardType: 'golden_ball',
            awardTitle: 'GOLDEN BALL',
            recipientType: AwardRecipientType.player,
            recipientId: gbl.playerId,
            recipientName: gbl.name,
            recipientSub: gbl.teamShort,
            recipientImage: gbl.photoPath,
            recipientJersey: gbl.jerseyNumber,
            statHeadline: '${gbl.wickets} WICKETS',
            statDetails:
                '${gbl.bowlInn} Inn  •  Eco ${gbl.bowlEco.toStringAsFixed(2)}  •  BBI ${gbl.bestBowlWkts}/${gbl.bestBowlRuns}',
            prestigeRank: 4,
            createdAt: now,
          ),
        );
      }

      // 5. Super Striker (Best SR with cutoff + early fallback)
      final minSrBalls = primaryFormat == 'odi'
          ? 30
          : (primaryFormat == 'test' ? 40 : 15);
      final strictSr = players
          .where((p) => p.ballsFaced >= minSrBalls)
          .toList();
      final srPool = strictSr.isNotEmpty
          ? strictSr
          : players.where((p) => p.ballsFaced >= 6 && p.runs > 0).toList();
      if (srPool.isNotEmpty) {
        srPool.sort((a, b) {
          final c = b.batSr.compareTo(a.batSr);
          return c != 0 ? c : b.runs.compareTo(a.runs);
        });
        final ss = srPool.first;
        awards.add(
          AwardRecord(
            councilId: councilId,
            councilName: councilName,
            year: year,
            editionId: editionId,
            editionName: editionLabel,
            format: primaryFormat,
            scope: AwardScope.tournament,
            awardType: 'super_striker',
            awardTitle: 'SUPER STRIKER',
            recipientType: AwardRecipientType.player,
            recipientId: ss.playerId,
            recipientName: ss.name,
            recipientSub: ss.teamShort,
            recipientImage: ss.photoPath,
            recipientJersey: ss.jerseyNumber,
            statHeadline: 'SR ${ss.batSr.toStringAsFixed(1)}',
            statDetails:
                '${ss.runs} Runs off ${ss.ballsFaced} Balls  •  ${ss.fours}x4s  •  ${ss.sixes}x6s',
            prestigeRank: 5,
            createdAt: now,
          ),
        );
      }

      // 6. Maximum Sixes Award
      final sixHitters = players.where((p) => p.sixes > 0).toList()
        ..sort((a, b) {
          final c = b.sixes.compareTo(a.sixes);
          return c != 0 ? c : a.ballsFaced.compareTo(b.ballsFaced);
        });
      if (sixHitters.isNotEmpty) {
        final sx = sixHitters.first;
        awards.add(
          AwardRecord(
            councilId: councilId,
            councilName: councilName,
            year: year,
            editionId: editionId,
            editionName: editionLabel,
            format: primaryFormat,
            scope: AwardScope.tournament,
            awardType: 'six_machine',
            awardTitle: 'MAXIMUM SIXES',
            recipientType: AwardRecipientType.player,
            recipientId: sx.playerId,
            recipientName: sx.name,
            recipientSub: sx.teamShort,
            recipientImage: sx.photoPath,
            recipientJersey: sx.jerseyNumber,
            statHeadline: '${sx.sixes} SIXES',
            statDetails:
                '${sx.batInn} Inn  •  ${sx.runs} Total Runs  •  ${sx.fours} Fours',
            prestigeRank: 6,
            createdAt: now,
          ),
        );
      }

      // 7. Mr. Economical (Best Bowling Economy with cutoff + fallback)
      final minEcoBalls = primaryFormat == 'odi'
          ? 48
          : (primaryFormat == 'test' ? 60 : 18);
      final strictEco = players
          .where((p) => p.ballsBowled >= minEcoBalls)
          .toList();
      final ecoPool = strictEco.isNotEmpty
          ? strictEco
          : players.where((p) => p.ballsBowled >= 6).toList();
      if (ecoPool.isNotEmpty) {
        ecoPool.sort((a, b) {
          final c = a.bowlEco.compareTo(b.bowlEco);
          return c != 0 ? c : b.ballsBowled.compareTo(a.ballsBowled);
        });
        final ec = ecoPool.first;
        awards.add(
          AwardRecord(
            councilId: councilId,
            councilName: councilName,
            year: year,
            editionId: editionId,
            editionName: editionLabel,
            format: primaryFormat,
            scope: AwardScope.tournament,
            awardType: 'best_economy',
            awardTitle: 'MR. ECONOMICAL',
            recipientType: AwardRecipientType.player,
            recipientId: ec.playerId,
            recipientName: ec.name,
            recipientSub: ec.teamShort,
            recipientImage: ec.photoPath,
            recipientJersey: ec.jerseyNumber,
            statHeadline: 'ECO ${ec.bowlEco.toStringAsFixed(2)}',
            statDetails:
                '${_oversFmt(ec.ballsBowled)} Overs  •  ${ec.runsConceded} Runs  •  ${ec.wickets} Wkts',
            prestigeRank: 7,
            createdAt: now,
          ),
        );
      }

      // 8. Safe Hands (Best Fielder)
      final fielders = players.where((p) => p.totalFieldDis > 0).toList()
        ..sort((a, b) => b.totalFieldDis.compareTo(a.totalFieldDis));
      if (fielders.isNotEmpty) {
        final fd = fielders.first;
        awards.add(
          AwardRecord(
            councilId: councilId,
            councilName: councilName,
            year: year,
            editionId: editionId,
            editionName: editionLabel,
            format: primaryFormat,
            scope: AwardScope.tournament,
            awardType: 'golden_gloves',
            awardTitle: 'SAFE HANDS AWARD',
            recipientType: AwardRecipientType.player,
            recipientId: fd.playerId,
            recipientName: fd.name,
            recipientSub: fd.teamShort,
            recipientImage: fd.photoPath,
            recipientJersey: fd.jerseyNumber,
            statHeadline: '${fd.totalFieldDis} DISMISSALS',
            statDetails:
                '${fd.catches} Catches  •  ${fd.stumpings} Stumpings  •  ${fd.runOuts} Run Outs',
            prestigeRank: 8,
            createdAt: now,
          ),
        );
      }

      // 9. Innings of the Tournament (Highest Individual Score)
      final hsPool = players.where((p) => p.highScore > 0).toList()
        ..sort((a, b) {
          final c = b.highScore.compareTo(a.highScore);
          if (c != 0) return c;
          if (a.highScoreNotOut != b.highScoreNotOut) {
            return b.highScoreNotOut ? 1 : -1;
          }
          return a.highScoreBalls.compareTo(b.highScoreBalls);
        });
      if (hsPool.isNotEmpty) {
        final hs = hsPool.first;
        awards.add(
          AwardRecord(
            councilId: councilId,
            councilName: councilName,
            year: year,
            editionId: editionId,
            editionName: editionLabel,
            format: primaryFormat,
            scope: AwardScope.tournament,
            awardType: 'best_knock',
            awardTitle: 'INNINGS OF THE TOURNAMENT',
            recipientType: AwardRecipientType.player,
            recipientId: hs.playerId,
            recipientName: hs.name,
            recipientSub: hs.teamShort,
            recipientImage: hs.photoPath,
            recipientJersey: hs.jerseyNumber,
            statHeadline:
                '${hs.highScore}${hs.highScoreNotOut ? '*' : ''} (${hs.highScoreBalls})',
            statDetails: 'vs ${hs.highScoreOpp}  •  Highest Individual Knock',
            prestigeRank: 9,
            createdAt: now,
          ),
        );
      }

      // 10. Spell of the Tournament (Best Bowling Figures)
      final spellPool = players.where((p) => p.bestBowlWkts > 0).toList()
        ..sort((a, b) {
          final c = b.bestBowlWkts.compareTo(a.bestBowlWkts);
          return c != 0 ? c : a.bestBowlRuns.compareTo(b.bestBowlRuns);
        });
      if (spellPool.isNotEmpty) {
        final sp = spellPool.first;
        awards.add(
          AwardRecord(
            councilId: councilId,
            councilName: councilName,
            year: year,
            editionId: editionId,
            editionName: editionLabel,
            format: primaryFormat,
            scope: AwardScope.tournament,
            awardType: 'best_spell',
            awardTitle: 'SPELL OF THE TOURNAMENT',
            recipientType: AwardRecipientType.player,
            recipientId: sp.playerId,
            recipientName: sp.name,
            recipientSub: sp.teamShort,
            recipientImage: sp.photoPath,
            recipientJersey: sp.jerseyNumber,
            statHeadline: '${sp.bestBowlWkts}/${sp.bestBowlRuns}',
            statDetails:
                'vs ${sp.bestBowlOpp}  •  ${_oversFmt(sp.bestBowlBalls)} Overs',
            prestigeRank: 10,
            createdAt: now,
          ),
        );
      }
    }

    // Persist atomically (idempotent per edition)
    await db.transaction((txn) async {
      await txn.delete(
        'awards',
        where: "edition_id = ? AND scope = 'tournament'",
        whereArgs: [editionId],
      );
      for (final a in awards) {
        await txn.insert('awards', a.toDbRow());
      }
    });

    return awards;
  }

  /// Generates & freezes format-separated Annual Ceremony awards for a (council, year).
  /// Skips formats with 0 finalized matches so inactive formats never produce empty awards.
  static Future<List<AwardRecord>> generateAnnualAwardsForCouncilYearOnDb(
    Database db,
    int councilId,
    int year,
  ) async {
    final cRows = await db.query(
      'councils',
      columns: ['name'],
      where: 'id = ?',
      whereArgs: [councilId],
      limit: 1,
    );
    if (cRows.isEmpty) return [];
    final councilName = (cRows.first['name'] as String?) ?? '';

    // Find every format actually played in this council & year
    final fmtRows = await db.rawQuery(
      '''
      SELECT DISTINCT m.format
      FROM matches m
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      WHERE c.council_id = ?
        AND m.year = ?
        AND m.status IN ('completed', 'abandoned')
      ORDER BY CASE m.format WHEN 't20' THEN 0 WHEN 'odi' THEN 1 ELSE 2 END
    ''',
      [councilId, year],
    );

    if (fmtRows.isEmpty) return [];

    final now = DateTime.now();
    final allAwards = <AwardRecord>[];

    for (final fr in fmtRows) {
      final fmtStr = (fr['format'] as String?) ?? 't20';
      final fmt = CricketFormat.fromString(fmtStr);
      final fmtLabel = fmt.label.toUpperCase();
      final fmtRankOffset = switch (fmt) {
        CricketFormat.t20 => 0,
        CricketFormat.odi => 20,
        CricketFormat.test => 40,
      };

      // A. Aggregate Player Stats for (council, year, format)
      final pRows = await db.rawQuery(
        '''
        SELECT mps.*,
               p.name AS player_name,
               p.photo_path AS player_photo,
               p.jersey_number AS player_jersey,
               t.short_name AS team_short,
               ot.short_name AS opp_short,
               m.match_stage,
               m.potm_player_id,
               m.format AS match_format
        FROM match_player_stats mps
        INNER JOIN matches m ON mps.match_id = m.id
        INNER JOIN tournament_editions te ON m.edition_id = te.id
        INNER JOIN competitions c ON te.competition_id = c.id
        INNER JOIN players p ON mps.player_id = p.id
        INNER JOIN teams t ON mps.team_id = t.id
        INNER JOIN teams ot ON mps.opponent_team_id = ot.id
        WHERE c.council_id = ?
          AND m.year = ?
          AND m.format = ?
          AND m.status IN ('completed', 'abandoned')
      ''',
        [councilId, year, fmt.name],
      );

      final players = _aggregatePlayers(pRows);

      // B. Aggregate Team Stats for (council, year, format)
      final teams = await _aggregateTeamsForYearFormat(
        db,
        councilId: councilId,
        year: year,
        format: fmt,
      );

      // 1. <FMT> Cricketer of the Year
      if (players.isNotEmpty) {
        final mvpList = List<_AwardPlayerAcc>.from(players)
          ..sort((a, b) => b.weightedMvpRating.compareTo(a.weightedMvpRating));
        final mvp = mvpList.first;
        allAwards.add(
          AwardRecord(
            councilId: councilId,
            councilName: councilName,
            year: year,
            format: fmt.name,
            scope: AwardScope.annual,
            awardType: 'cricketer_of_year',
            awardTitle: '$fmtLabel CRICKETER OF THE YEAR',
            recipientType: AwardRecipientType.player,
            recipientId: mvp.playerId,
            recipientName: mvp.name,
            recipientSub: mvp.teamShort,
            recipientImage: mvp.photoPath,
            recipientJersey: mvp.jerseyNumber,
            statHeadline: '${mvp.weightedMvpRating.toStringAsFixed(0)} MVP PTS',
            statDetails:
                '${mvp.matches}M  •  ${mvp.runs} Runs  •  ${mvp.wickets} Wkts  •  Avg Rtg ${mvp.avgMatchRating.toStringAsFixed(1)}',
            prestigeRank: 1 + fmtRankOffset,
            createdAt: now,
          ),
        );
      }

      // 2. <FMT> Team of the Year
      if (teams.isNotEmpty) {
        teams.sort((a, b) => b.powerScore.compareTo(a.powerScore));
        final bestTeam = teams.first;
        allAwards.add(
          AwardRecord(
            councilId: councilId,
            councilName: councilName,
            year: year,
            format: fmt.name,
            scope: AwardScope.annual,
            awardType: 'team_of_year',
            awardTitle: '$fmtLabel TEAM OF THE YEAR',
            recipientType: AwardRecipientType.team,
            recipientId: bestTeam.teamId,
            recipientName: bestTeam.name,
            recipientSub: bestTeam.shortName,
            recipientImage: bestTeam.logoPath,
            statHeadline: '${bestTeam.winPct.toStringAsFixed(0)}% WIN RATE',
            statDetails:
                '${bestTeam.matches}M  •  ${bestTeam.won}W - ${bestTeam.lost}L${bestTeam.titles > 0 ? '  •  ${bestTeam.titles} Title${bestTeam.titles == 1 ? '' : 's'}' : ''}',
            prestigeRank: 2 + fmtRankOffset,
            createdAt: now,
          ),
        );
      }

      // 3. <FMT> Batter of the Year
      final batters = players.where((p) => p.batInn > 0 && p.runs > 0).toList()
        ..sort((a, b) {
          final c = b.weightedBatRating.compareTo(a.weightedBatRating);
          return c != 0 ? c : b.runs.compareTo(a.runs);
        });
      if (batters.isNotEmpty) {
        final bat = batters.first;
        allAwards.add(
          AwardRecord(
            councilId: councilId,
            councilName: councilName,
            year: year,
            format: fmt.name,
            scope: AwardScope.annual,
            awardType: 'batter_of_year',
            awardTitle: '$fmtLabel BATTER OF THE YEAR',
            recipientType: AwardRecipientType.player,
            recipientId: bat.playerId,
            recipientName: bat.name,
            recipientSub: bat.teamShort,
            recipientImage: bat.photoPath,
            recipientJersey: bat.jerseyNumber,
            statHeadline: '${bat.runs} RUNS',
            statDetails:
                '${bat.batInn} Inn  •  Avg ${bat.batAvg.toStringAsFixed(1)}  •  SR ${bat.batSr.toStringAsFixed(1)}',
            prestigeRank: 3 + fmtRankOffset,
            createdAt: now,
          ),
        );
      }

      // 4. <FMT> Bowler of the Year
      final bowlers =
          players.where((p) => p.bowlInn > 0 && p.wickets > 0).toList()
            ..sort((a, b) {
              final c = b.weightedBowlRating.compareTo(a.weightedBowlRating);
              return c != 0 ? c : b.wickets.compareTo(a.wickets);
            });
      if (bowlers.isNotEmpty) {
        final bw = bowlers.first;
        allAwards.add(
          AwardRecord(
            councilId: councilId,
            councilName: councilName,
            year: year,
            format: fmt.name,
            scope: AwardScope.annual,
            awardType: 'bowler_of_year',
            awardTitle: '$fmtLabel BOWLER OF THE YEAR',
            recipientType: AwardRecipientType.player,
            recipientId: bw.playerId,
            recipientName: bw.name,
            recipientSub: bw.teamShort,
            recipientImage: bw.photoPath,
            recipientJersey: bw.jerseyNumber,
            statHeadline: '${bw.wickets} WICKETS',
            statDetails:
                '${bw.bowlInn} Inn  •  Eco ${bw.bowlEco.toStringAsFixed(2)}  •  BBI ${bw.bestBowlWkts}/${bw.bestBowlRuns}',
            prestigeRank: 4 + fmtRankOffset,
            createdAt: now,
          ),
        );
      }

      // 5. <FMT> All-Rounder of the Year
      final allRounders =
          players
              .where(
                (p) =>
                    p.batInn > 0 &&
                    p.bowlInn > 0 &&
                    (p.runs > 0 || p.wickets > 0),
              )
              .toList()
            ..sort((a, b) => b.allRounderScore.compareTo(a.allRounderScore));
      if (allRounders.isNotEmpty) {
        final ar = allRounders.first;
        allAwards.add(
          AwardRecord(
            councilId: councilId,
            councilName: councilName,
            year: year,
            format: fmt.name,
            scope: AwardScope.annual,
            awardType: 'allrounder_of_year',
            awardTitle: '$fmtLabel ALL-ROUNDER OF THE YEAR',
            recipientType: AwardRecipientType.player,
            recipientId: ar.playerId,
            recipientName: ar.name,
            recipientSub: ar.teamShort,
            recipientImage: ar.photoPath,
            recipientJersey: ar.jerseyNumber,
            statHeadline: '${ar.runs}R  &  ${ar.wickets}W',
            statDetails:
                '${ar.matches}M  •  Bat Avg ${ar.batAvg.toStringAsFixed(1)}  •  Eco ${ar.bowlEco.toStringAsFixed(2)}',
            prestigeRank: 5 + fmtRankOffset,
            createdAt: now,
          ),
        );
      }

      // 6. <FMT> Run Machine of the Year (Most Runs)
      final topScorers = players.where((p) => p.runs > 0).toList()
        ..sort((a, b) {
          final c = b.runs.compareTo(a.runs);
          return c != 0 ? c : b.batAvg.compareTo(a.batAvg);
        });
      if (topScorers.isNotEmpty) {
        final ts = topScorers.first;
        allAwards.add(
          AwardRecord(
            councilId: councilId,
            councilName: councilName,
            year: year,
            format: fmt.name,
            scope: AwardScope.annual,
            awardType: 'year_top_scorer',
            awardTitle: '$fmtLabel RUN MACHINE',
            recipientType: AwardRecipientType.player,
            recipientId: ts.playerId,
            recipientName: ts.name,
            recipientSub: ts.teamShort,
            recipientImage: ts.photoPath,
            recipientJersey: ts.jerseyNumber,
            statHeadline: '${ts.runs} RUNS',
            statDetails:
                'HS ${ts.highScore}${ts.highScoreNotOut ? '*' : ''}  •  ${ts.fifties}x50s  •  ${ts.hundreds}x100s',
            prestigeRank: 6 + fmtRankOffset,
            createdAt: now,
          ),
        );
      }

      // 7. <FMT> Wicket King of the Year (Most Wickets)
      final topWkts = players.where((p) => p.wickets > 0).toList()
        ..sort((a, b) {
          final c = b.wickets.compareTo(a.wickets);
          return c != 0 ? c : a.bowlEco.compareTo(b.bowlEco);
        });
      if (topWkts.isNotEmpty) {
        final tw = topWkts.first;
        allAwards.add(
          AwardRecord(
            councilId: councilId,
            councilName: councilName,
            year: year,
            format: fmt.name,
            scope: AwardScope.annual,
            awardType: 'year_top_wicket_taker',
            awardTitle: '$fmtLabel WICKET KING',
            recipientType: AwardRecipientType.player,
            recipientId: tw.playerId,
            recipientName: tw.name,
            recipientSub: tw.teamShort,
            recipientImage: tw.photoPath,
            recipientJersey: tw.jerseyNumber,
            statHeadline: '${tw.wickets} WICKETS',
            statDetails:
                'Avg ${tw.bowlAvg.toStringAsFixed(1)}  •  Eco ${tw.bowlEco.toStringAsFixed(2)}  •  ${tw.threeW}x3W+',
            prestigeRank: 7 + fmtRankOffset,
            createdAt: now,
          ),
        );
      }

      // 8. <FMT> Explosive Striker of the Year
      final minBalls = fmt == CricketFormat.odi
          ? 40
          : (fmt == CricketFormat.test ? 60 : 20);
      final strictSr = players.where((p) => p.ballsFaced >= minBalls).toList();
      final srPool = strictSr.isNotEmpty
          ? strictSr
          : players.where((p) => p.ballsFaced >= 6 && p.runs > 0).toList();
      if (srPool.isNotEmpty) {
        srPool.sort((a, b) {
          final c = b.batSr.compareTo(a.batSr);
          return c != 0 ? c : b.runs.compareTo(a.runs);
        });
        final st = srPool.first;
        allAwards.add(
          AwardRecord(
            councilId: councilId,
            councilName: councilName,
            year: year,
            format: fmt.name,
            scope: AwardScope.annual,
            awardType: 'year_super_striker',
            awardTitle: '$fmtLabel EXPLOSIVE STRIKER',
            recipientType: AwardRecipientType.player,
            recipientId: st.playerId,
            recipientName: st.name,
            recipientSub: st.teamShort,
            recipientImage: st.photoPath,
            recipientJersey: st.jerseyNumber,
            statHeadline: 'SR ${st.batSr.toStringAsFixed(1)}',
            statDetails:
                '${st.runs}(${st.ballsFaced})  •  ${st.sixes} Sixes  •  ${st.fours} Fours',
            prestigeRank: 8 + fmtRankOffset,
            createdAt: now,
          ),
        );
      }

      // 9. <FMT> Fielder of the Year
      final fielders = players.where((p) => p.totalFieldDis > 0).toList()
        ..sort((a, b) => b.totalFieldDis.compareTo(a.totalFieldDis));
      if (fielders.isNotEmpty) {
        final fd = fielders.first;
        allAwards.add(
          AwardRecord(
            councilId: councilId,
            councilName: councilName,
            year: year,
            format: fmt.name,
            scope: AwardScope.annual,
            awardType: 'year_golden_hands',
            awardTitle: '$fmtLabel FIELDER OF THE YEAR',
            recipientType: AwardRecipientType.player,
            recipientId: fd.playerId,
            recipientName: fd.name,
            recipientSub: fd.teamShort,
            recipientImage: fd.photoPath,
            recipientJersey: fd.jerseyNumber,
            statHeadline: '${fd.totalFieldDis} DISMISSALS',
            statDetails:
                '${fd.catches} Ct  •  ${fd.stumpings} St  •  ${fd.runOuts} RO',
            prestigeRank: 9 + fmtRankOffset,
            createdAt: now,
          ),
        );
      }

      // 10. <FMT> Match-Winner of the Year (Most POTMs)
      final potmPool = players.where((p) => p.potmCount > 0).toList()
        ..sort((a, b) {
          final c = b.potmCount.compareTo(a.potmCount);
          return c != 0 ? c : b.avgMatchRating.compareTo(a.avgMatchRating);
        });
      if (potmPool.isNotEmpty) {
        final mw = potmPool.first;
        allAwards.add(
          AwardRecord(
            councilId: councilId,
            councilName: councilName,
            year: year,
            format: fmt.name,
            scope: AwardScope.annual,
            awardType: 'year_clutch_king',
            awardTitle: '$fmtLabel MATCH-WINNER',
            recipientType: AwardRecipientType.player,
            recipientId: mw.playerId,
            recipientName: mw.name,
            recipientSub: mw.teamShort,
            recipientImage: mw.photoPath,
            recipientJersey: mw.jerseyNumber,
            statHeadline:
                '${mw.potmCount} POTM AWARD${mw.potmCount == 1 ? '' : 'S'}',
            statDetails:
                '${mw.matches} Matches  •  Avg Impact ${mw.avgMatchRating.toStringAsFixed(1)} pts',
            prestigeRank: 10 + fmtRankOffset,
            createdAt: now,
          ),
        );
      }
    }

    // Persist atomically (idempotent per council & year)
    await db.transaction((txn) async {
      await txn.delete(
        'awards',
        where: "council_id = ? AND year = ? AND scope = 'annual'",
        whereArgs: [councilId, year],
      );
      for (final a in allAwards) {
        await txn.insert('awards', a.toDbRow());
      }
    });

    return allAwards;
  }

  static List<_AwardPlayerAcc> _aggregatePlayers(DbRowList rows) {
    final Map<int, _AwardPlayerAcc> byPlayer = {};

    for (final r in rows) {
      final pid = (r['player_id'] as num).toInt();
      final matchId = (r['match_id'] as num).toInt();
      final teamShort = (r['team_short'] as String?) ?? '';
      final oppShort = (r['opp_short'] as String?) ?? '';
      final stage = MatchStage.fromString(
        (r['match_stage'] as String?) ?? 'match',
      );
      final fmt = CricketFormat.fromString(
        (r['match_format'] as String?) ?? 't20',
      );
      final potmId = (r['potm_player_id'] as num?)?.toInt();

      final acc = byPlayer.putIfAbsent(
        pid,
        () => _AwardPlayerAcc(
          playerId: pid,
          name: (r['player_name'] as String?) ?? 'Player',
          photoPath: r['player_photo'] as String?,
          jerseyNumber: (r['player_jersey'] as num?)?.toInt() ?? 0,
          teamShort: teamShort,
        ),
      );
      acc.teamShort = teamShort;
      final isNewMatch = acc.matchIds.add(matchId);

      final didBat = ((r['did_bat'] as num?)?.toInt() ?? 0) == 1;
      final runs = (r['runs_scored'] as num?)?.toInt() ?? 0;
      final ballsF = (r['balls_faced'] as num?)?.toInt() ?? 0;
      final fours = (r['fours'] as num?)?.toInt() ?? 0;
      final sixes = (r['sixes'] as num?)?.toInt() ?? 0;
      final isNotOut = ((r['is_not_out'] as num?)?.toInt() ?? 0) == 1;

      final ballsB = (r['balls_bowled'] as num?)?.toInt() ?? 0;
      final mdns = (r['maidens'] as num?)?.toInt() ?? 0;
      final runsC = (r['runs_conceded'] as num?)?.toInt() ?? 0;
      final wkts = (r['wickets_taken'] as num?)?.toInt() ?? 0;

      final ct = (r['catches'] as num?)?.toInt() ?? 0;
      final st = (r['stumpings'] as num?)?.toInt() ?? 0;
      final ro = (r['run_outs'] as num?)?.toInt() ?? 0;
      final mRating = (r['match_rating'] as num?)?.toDouble() ?? 0.0;

      if (didBat) {
        acc.batInn++;
        if (isNotOut) acc.notOuts++;
        acc.runs += runs;
        acc.ballsFaced += ballsF;
        acc.fours += fours;
        acc.sixes += sixes;
        if (runs >= 50 && runs < 100) acc.fifties++;
        if (runs >= 100) acc.hundreds++;

        final betterHs =
            runs > acc.highScore ||
            (runs == acc.highScore && isNotOut && !acc.highScoreNotOut) ||
            (runs == acc.highScore &&
                isNotOut == acc.highScoreNotOut &&
                ballsF < acc.highScoreBalls);
        if (betterHs) {
          acc.highScore = runs;
          acc.highScoreNotOut = isNotOut;
          acc.highScoreBalls = ballsF;
          acc.highScoreOpp = oppShort;
        }
      }

      if (ballsB > 0) {
        acc.bowlInn++;
        acc.ballsBowled += ballsB;
        acc.maidens += mdns;
        acc.runsConceded += runsC;
        acc.wickets += wkts;
        if (wkts >= 3) acc.threeW++;

        if (wkts > acc.bestBowlWkts ||
            (wkts == acc.bestBowlWkts && runsC < acc.bestBowlRuns)) {
          acc.bestBowlWkts = wkts;
          acc.bestBowlRuns = runsC;
          acc.bestBowlBalls = ballsB;
          acc.bestBowlOpp = oppShort;
        }
      }

      acc.catches += ct;
      acc.stumpings += st;
      acc.runOuts += ro;

      if (isNewMatch) {
        final isPotm = potmId != null && potmId == pid;
        if (isPotm) acc.potmCount++;
        acc.totalMatchRating += mRating;
        acc.weightedMvpRating += RatingEngine.calculatePottMatchContribution(
          matchRating: mRating,
          stage: stage,
          isPotm: isPotm,
        );
      }

      final split = RatingEngine.calculateMatchRating(
        format: fmt,
        didBat: didBat,
        runs: runs,
        ballsFaced: ballsF,
        fours: fours,
        sixes: sixes,
        isOut: didBat && !isNotOut,
        ballsBowled: ballsB,
        maidens: mdns,
        runsConceded: runsC,
        wickets: wkts,
        catches: ct,
        stumpings: st,
        runOuts: ro,
      );
      final stMult = RatingEngine.stageMultiplier(stage);
      if (didBat) acc.weightedBatRating += split.battingPoints * stMult;
      if (ballsB > 0) acc.weightedBowlRating += split.bowlingPoints * stMult;
    }

    return byPlayer.values.toList();
  }

  static Future<List<_AwardTeamAcc>> _aggregateTeamsForYearFormat(
    Database db, {
    required int councilId,
    required int year,
    required CricketFormat format,
  }) async {
    final matchRows = await db.rawQuery(
      '''
      SELECT m.id, m.team_a_id, m.team_b_id, m.overs_limit,
             m.status, m.result_type, m.winner_team_id,
             ta.name AS team_a_name, ta.short_name AS team_a_short, ta.logo_path AS team_a_logo,
             tb.name AS team_b_name, tb.short_name AS team_b_short, tb.logo_path AS team_b_logo
      FROM matches m
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      INNER JOIN teams ta ON m.team_a_id = ta.id
      INNER JOIN teams tb ON m.team_b_id = tb.id
      WHERE c.council_id = ?
        AND m.year = ?
        AND m.format = ?
        AND m.status IN ('completed', 'abandoned')
    ''',
      [councilId, year, format.name],
    );

    final Map<int, _AwardTeamAcc> byTeam = {};
    _AwardTeamAcc getTeam(int id, String name, String short, String? logo) =>
        byTeam.putIfAbsent(
          id,
          () => _AwardTeamAcc(
            teamId: id,
            name: name,
            shortName: short,
            logoPath: logo,
          ),
        );

    for (final m in matchRows) {
      final mid = (m['id'] as num).toInt();
      final aId = (m['team_a_id'] as num).toInt();
      final bId = (m['team_b_id'] as num).toInt();
      final oversLimit = (m['overs_limit'] as num?)?.toInt();
      final status = (m['status'] as String?) ?? '';
      final rType = m['result_type'] as String?;
      final winId = (m['winner_team_id'] as num?)?.toInt();

      final a = getTeam(
        aId,
        (m['team_a_name'] as String?) ?? '',
        (m['team_a_short'] as String?) ?? '',
        m['team_a_logo'] as String?,
      );
      final b = getTeam(
        bId,
        (m['team_b_name'] as String?) ?? '',
        (m['team_b_short'] as String?) ?? '',
        m['team_b_logo'] as String?,
      );
      a.matches++;
      b.matches++;

      if (status == 'completed' && rType != 'no_result') {
        if (winId == null || rType == 'tie') {
          a.tied++;
          b.tied++;
        } else if (winId == aId) {
          a.won++;
          b.lost++;
        } else if (winId == bId) {
          b.won++;
          a.lost++;
        }

        final innRows = await db.query(
          'match_innings',
          where: 'match_id = ? AND is_super_over = 0',
          whereArgs: [mid],
        );
        for (final ir in innRows) {
          final batId = (ir['batting_team_id'] as num).toInt();
          final bowlId = (ir['bowling_team_id'] as num).toInt();
          final runs = (ir['runs'] as num?)?.toInt() ?? 0;
          final balls = (ir['balls_bowled'] as num?)?.toInt() ?? 0;
          final isAllOut = ((ir['is_all_out'] as num?)?.toInt() ?? 0) == 1;
          final effBalls = (isAllOut && oversLimit != null)
              ? oversLimit * 6
              : balls;

          final batT = batId == aId ? a : b;
          final bowlT = bowlId == aId ? a : b;
          batT.nrrRunsFor += runs;
          batT.nrrBallsFor += effBalls;
          bowlT.nrrRunsAgainst += runs;
          bowlT.nrrBallsAgainst += effBalls;
        }
      }
    }

    // Count titles won in that year where this format was played
    final titleRows = await db.rawQuery(
      '''
      SELECT te.winner_team_id, COUNT(DISTINCT te.id) AS cnt
      FROM tournament_editions te
      INNER JOIN competitions c ON te.competition_id = c.id
      INNER JOIN matches m ON m.edition_id = te.id
      WHERE c.council_id = ?
        AND te.year = ?
        AND te.status = 'completed'
        AND te.winner_team_id IS NOT NULL
        AND m.format = ?
      GROUP BY te.winner_team_id
    ''',
      [councilId, year, format.name],
    );
    for (final tr in titleRows) {
      final tid = (tr['winner_team_id'] as num).toInt();
      final t = byTeam[tid];
      if (t != null) t.titles = (tr['cnt'] as num?)?.toInt() ?? 0;
    }

    return byTeam.values.toList();
  }
}
