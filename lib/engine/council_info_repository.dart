import '../database/database_helper.dart';
import '../models/match.dart';
import '../models/tournament.dart';

class CouncilRecordItem {
  final String title;
  final String headline;
  final String holderName;
  final String holderSub;
  final String detail;
  final bool isTeam;
  final int entityId;
  final String? imagePath;
  final int jerseyNumber;
  final String shortName;
  final String iconKey;

  const CouncilRecordItem({
    required this.title,
    required this.headline,
    required this.holderName,
    required this.holderSub,
    required this.detail,
    required this.isTeam,
    required this.entityId,
    this.imagePath,
    this.jerseyNumber = 0,
    this.shortName = '',
    required this.iconKey,
  });
}

class CouncilChampionRollItem {
  final TournamentEdition edition;
  final String winnerShort;
  final String? winnerLogo;
  final int matchesPlayed;

  const CouncilChampionRollItem({
    required this.edition,
    required this.winnerShort,
    this.winnerLogo,
    required this.matchesPlayed,
  });
}

class CouncilInfoBundle {
  final int foundedYear;
  final int currentYear;
  final int totalTeams;
  final int totalPlayers;
  final int totalCompetitions;
  final int completedTournaments;
  final int ongoingTournaments;
  final int totalMatches;
  final int totalRuns;
  final int totalWickets;
  final int totalSixes;
  final int totalFours;
  final int totalAwards;

  final List<CouncilChampionRollItem> championsRoll;
  final List<CouncilRecordItem> teamRecords;
  final List<CouncilRecordItem> battingRecords;
  final List<CouncilRecordItem> bowlingRecords;
  final List<CouncilRecordItem> careerRecords;

  const CouncilInfoBundle({
    this.foundedYear = 2025,
    this.currentYear = 2025,
    this.totalTeams = 0,
    this.totalPlayers = 0,
    this.totalCompetitions = 0,
    this.completedTournaments = 0,
    this.ongoingTournaments = 0,
    this.totalMatches = 0,
    this.totalRuns = 0,
    this.totalWickets = 0,
    this.totalSixes = 0,
    this.totalFours = 0,
    this.totalAwards = 0,
    this.championsRoll = const [],
    this.teamRecords = const [],
    this.battingRecords = const [],
    this.bowlingRecords = const [],
    this.careerRecords = const [],
  });

  int get seasonsActive =>
      currentYear >= foundedYear ? (currentYear - foundedYear) + 1 : 1;

  bool get hasAnyRecords =>
      teamRecords.isNotEmpty ||
      battingRecords.isNotEmpty ||
      bowlingRecords.isNotEmpty ||
      careerRecords.isNotEmpty;
}

class CouncilInfoRepository {
  static String _oversFmt(int balls) => '${balls ~/ 6}.${balls % 6}';

  static Future<CouncilInfoBundle> loadCouncilInfo({
    required int councilId,
    required int foundedYear,
    CricketFormat? formatFilter,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final currentYear = await DatabaseHelper.instance.getCurrentYear();

    // 1. Universe Overview Counters (Council-wide)
    final teamCountRows = await db.rawQuery(
      'SELECT COUNT(*) AS cnt FROM teams WHERE council_id = ?',
      [councilId],
    );
    final totalTeams = (teamCountRows.first['cnt'] as num?)?.toInt() ?? 0;

    final playerCountRows = await db.rawQuery(
      '''
      SELECT COUNT(DISTINCT pid) AS cnt FROM (
        SELECT tp.player_id AS pid
        FROM team_players tp
        INNER JOIN teams t ON tp.team_id = t.id
        WHERE t.council_id = ?
        UNION
        SELECT mps.player_id AS pid
        FROM match_player_stats mps
        INNER JOIN matches m ON mps.match_id = m.id
        INNER JOIN tournament_editions te ON m.edition_id = te.id
        INNER JOIN competitions c ON te.competition_id = c.id
        WHERE c.council_id = ? AND m.status IN ('completed', 'abandoned')
      )
    ''',
      [councilId, councilId],
    );
    final totalPlayers = (playerCountRows.first['cnt'] as num?)?.toInt() ?? 0;

    final compCountRows = await db.rawQuery(
      'SELECT COUNT(*) AS cnt FROM competitions WHERE council_id = ?',
      [councilId],
    );
    final totalCompetitions =
        (compCountRows.first['cnt'] as num?)?.toInt() ?? 0;

    final tourStatusRows = await db.rawQuery(
      '''
      SELECT
        SUM(CASE WHEN te.status = 'completed' THEN 1 ELSE 0 END) AS completed_cnt,
        SUM(CASE WHEN te.status = 'ongoing' THEN 1 ELSE 0 END) AS ongoing_cnt
      FROM tournament_editions te
      INNER JOIN competitions c ON te.competition_id = c.id
      WHERE c.council_id = ?
    ''',
      [councilId],
    );
    final completedTournaments =
        (tourStatusRows.first['completed_cnt'] as num?)?.toInt() ?? 0;
    final ongoingTournaments =
        (tourStatusRows.first['ongoing_cnt'] as num?)?.toInt() ?? 0;

    final matchCountRows = await db.rawQuery(
      '''
      SELECT COUNT(*) AS cnt
      FROM matches m
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      WHERE c.council_id = ? AND m.status IN ('completed', 'abandoned')
    ''',
      [councilId],
    );
    final totalMatches = (matchCountRows.first['cnt'] as num?)?.toInt() ?? 0;

    final innAggRows = await db.rawQuery(
      '''
      SELECT COALESCE(SUM(mi.runs), 0) AS total_runs,
             COALESCE(SUM(mi.wickets), 0) AS total_wkts
      FROM match_innings mi
      INNER JOIN matches m ON mi.match_id = m.id
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      WHERE c.council_id = ?
        AND m.status IN ('completed', 'abandoned')
        AND mi.is_super_over = 0
    ''',
      [councilId],
    );
    final totalRuns = (innAggRows.first['total_runs'] as num?)?.toInt() ?? 0;
    final totalWickets = (innAggRows.first['total_wkts'] as num?)?.toInt() ?? 0;

    final bdryRows = await db.rawQuery(
      '''
      SELECT COALESCE(SUM(mps.sixes), 0) AS total_sixes,
             COALESCE(SUM(mps.fours), 0) AS total_fours
      FROM match_player_stats mps
      INNER JOIN matches m ON mps.match_id = m.id
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      WHERE c.council_id = ?
        AND m.status IN ('completed', 'abandoned')
    ''',
      [councilId],
    );
    final totalSixes = (bdryRows.first['total_sixes'] as num?)?.toInt() ?? 0;
    final totalFours = (bdryRows.first['total_fours'] as num?)?.toInt() ?? 0;

    final awardCountRows = await db.rawQuery(
      'SELECT COUNT(*) AS cnt FROM awards WHERE council_id = ?',
      [councilId],
    );
    final totalAwards = (awardCountRows.first['cnt'] as num?)?.toInt() ?? 0;

    // 2. Championship Roll of Honour (Completed Editions)
    final rollRows = await db.rawQuery(
      '''
      SELECT te.*,
             c.name AS competition_name,
             c.council_id AS council_id,
             wt.name AS winner_team_name,
             wt.short_name AS winner_short,
             wt.logo_path AS winner_logo,
             (
               SELECT COUNT(*)
               FROM matches m2
               WHERE m2.edition_id = te.id
                 AND m2.status IN ('completed', 'abandoned')
             ) AS matches_played
      FROM tournament_editions te
      INNER JOIN competitions c ON te.competition_id = c.id
      LEFT JOIN teams wt ON te.winner_team_id = wt.id
      WHERE c.council_id = ? AND te.status = 'completed'
      ORDER BY te.year DESC, te.created_at DESC
    ''',
      [councilId],
    );

    final championsRoll = rollRows.map((r) {
      return CouncilChampionRollItem(
        edition: TournamentEdition.fromJoinedMap(r),
        winnerShort: (r['winner_short'] as String?) ?? '',
        winnerLogo: r['winner_logo'] as String?,
        matchesPlayed: (r['matches_played'] as num?)?.toInt() ?? 0,
      );
    }).toList();

    // 3. Format Filter SQL Clause for the Records Wall
    final fmtSql = formatFilter != null ? ' AND m.format = ?' : '';
    final fmtArgs = formatFilter != null
        ? <Object?>[councilId, formatFilter.name]
        : <Object?>[councilId];

    // =========================================================================
    // A. TEAM RECORDS (Single Match & Innings)
    // =========================================================================
    final teamRecords = <CouncilRecordItem>[];

    // A1. Highest Team Total
    final highTeamRows = await db.rawQuery('''
      SELECT mi.runs, mi.wickets, mi.balls_bowled, m.year, m.format,
             bt.id AS team_id, bt.name AS team_name, bt.short_name AS team_short, bt.logo_path AS team_logo,
             ot.short_name AS opp_short
      FROM match_innings mi
      INNER JOIN matches m ON mi.match_id = m.id
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      INNER JOIN teams bt ON mi.batting_team_id = bt.id
      INNER JOIN teams ot ON mi.bowling_team_id = ot.id
      WHERE c.council_id = ?
        AND m.status IN ('completed', 'abandoned')
        AND mi.is_super_over = 0$fmtSql
      ORDER BY mi.runs DESC, mi.wickets ASC, mi.balls_bowled ASC
      LIMIT 1
    ''', fmtArgs);
    if (highTeamRows.isNotEmpty) {
      final r = highTeamRows.first;
      teamRecords.add(
        CouncilRecordItem(
          title: 'Highest Team Total',
          headline: '${r['runs']}/${r['wickets']}',
          holderName: (r['team_name'] as String?) ?? '',
          holderSub: (r['team_short'] as String?) ?? '',
          detail:
              'vs ${r['opp_short']}  •  ${_oversFmt((r['balls_bowled'] as num).toInt())} ov  •  ${r['year']}',
          isTeam: true,
          entityId: (r['team_id'] as num).toInt(),
          imagePath: r['team_logo'] as String?,
          shortName: (r['team_short'] as String?) ?? '',
          iconKey: 'team_high',
        ),
      );
    }

    // A2. Lowest Team Total (Completed match, excludes winning 2nd-innings chases)
    final lowTeamRows = await db.rawQuery('''
      SELECT mi.runs, mi.wickets, mi.balls_bowled, m.year,
             bt.id AS team_id, bt.name AS team_name, bt.short_name AS team_short, bt.logo_path AS team_logo,
             ot.short_name AS opp_short
      FROM match_innings mi
      INNER JOIN matches m ON mi.match_id = m.id
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      INNER JOIN teams bt ON mi.batting_team_id = bt.id
      INNER JOIN teams ot ON mi.bowling_team_id = ot.id
      WHERE c.council_id = ?
        AND m.status = 'completed'
        AND mi.is_super_over = 0
        AND mi.balls_bowled > 0
        AND NOT (mi.innings_number = 2 AND m.winner_team_id = mi.batting_team_id)$fmtSql
      ORDER BY mi.runs ASC, mi.wickets DESC
      LIMIT 1
    ''', fmtArgs);
    if (lowTeamRows.isNotEmpty) {
      final r = lowTeamRows.first;
      teamRecords.add(
        CouncilRecordItem(
          title: 'Lowest Team Total',
          headline: '${r['runs']}/${r['wickets']}',
          holderName: (r['team_name'] as String?) ?? '',
          holderSub: (r['team_short'] as String?) ?? '',
          detail:
              'vs ${r['opp_short']}  •  ${_oversFmt((r['balls_bowled'] as num).toInt())} ov  •  ${r['year']}',
          isTeam: true,
          entityId: (r['team_id'] as num).toInt(),
          imagePath: r['team_logo'] as String?,
          shortName: (r['team_short'] as String?) ?? '',
          iconKey: 'team_low',
        ),
      );
    }

    // Load 2-innings normal completed matches for Chase / Defend / Margin records
    final completedMatches = await db.rawQuery('''
      SELECT m.id, m.year, m.overs_limit, m.winner_team_id,
             i1.batting_team_id AS t1_id, i1.runs AS r1, i1.wickets AS w1, i1.balls_bowled AS b1,
             i2.batting_team_id AS t2_id, i2.runs AS r2, i2.wickets AS w2, i2.balls_bowled AS b2,
             t1.name AS t1_name, t1.short_name AS t1_short, t1.logo_path AS t1_logo,
             t2.name AS t2_name, t2.short_name AS t2_short, t2.logo_path AS t2_logo
      FROM matches m
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      INNER JOIN match_innings i1 ON i1.match_id = m.id AND i1.innings_number = 1 AND i1.is_super_over = 0
      INNER JOIN match_innings i2 ON i2.match_id = m.id AND i2.innings_number = 2 AND i2.is_super_over = 0
      INNER JOIN teams t1 ON i1.batting_team_id = t1.id
      INNER JOIN teams t2 ON i2.batting_team_id = t2.id
      WHERE c.council_id = ?
        AND m.status = 'completed'
        AND m.result_type = 'normal'
        AND m.winner_team_id IS NOT NULL$fmtSql
    ''', fmtArgs);

    CouncilRecordItem? bestChase;
    int bestChaseTarget = -1;

    CouncilRecordItem? lowestDefended;
    int lowestDefendedRuns = 99999;

    CouncilRecordItem? biggestRunWin;
    int maxRunMargin = -1;

    CouncilRecordItem? biggestWktWin;
    int maxWktMargin = -1;
    int maxWktBallsLeft = -1;

    for (final m in completedMatches) {
      final year = (m['year'] as num).toInt();
      final oversLimit = (m['overs_limit'] as num?)?.toInt();
      final winId = (m['winner_team_id'] as num).toInt();
      final t1Id = (m['t1_id'] as num).toInt();
      final t2Id = (m['t2_id'] as num).toInt();
      final r1 = (m['r1'] as num).toInt();
      final w1 = (m['w1'] as num).toInt();
      final r2 = (m['r2'] as num).toInt();
      final w2 = (m['w2'] as num).toInt();
      final b2 = (m['b2'] as num).toInt();

      if (winId == t2Id) {
        final target = r1 + 1;
        if (target > bestChaseTarget) {
          bestChaseTarget = target;
          bestChase = CouncilRecordItem(
            title: 'Highest Successful Chase',
            headline: '$r2/$w2',
            holderName: (m['t2_name'] as String?) ?? '',
            holderSub: (m['t2_short'] as String?) ?? '',
            detail:
                'Chased $target vs ${m['t1_short']}  •  ${_oversFmt(b2)} ov  •  $year',
            isTeam: true,
            entityId: t2Id,
            imagePath: m['t2_logo'] as String?,
            shortName: (m['t2_short'] as String?) ?? '',
            iconKey: 'chase',
          );
        }

        final wktMargin = (10 - w2).clamp(1, 10);
        final ballsLeft = oversLimit != null
            ? ((oversLimit * 6) - b2).clamp(0, 9999)
            : 0;
        if (wktMargin > maxWktMargin ||
            (wktMargin == maxWktMargin && ballsLeft > maxWktBallsLeft)) {
          maxWktMargin = wktMargin;
          maxWktBallsLeft = ballsLeft;
          biggestWktWin = CouncilRecordItem(
            title: 'Biggest Win (Wickets)',
            headline: '$wktMargin Wicket${wktMargin == 1 ? '' : 's'}',
            holderName: (m['t2_name'] as String?) ?? '',
            holderSub: (m['t2_short'] as String?) ?? '',
            detail:
                'vs ${m['t1_short']} ($r2/$w2)${oversLimit != null ? '  •  $ballsLeft balls left' : ''}  •  $year',
            isTeam: true,
            entityId: t2Id,
            imagePath: m['t2_logo'] as String?,
            shortName: (m['t2_short'] as String?) ?? '',
            iconKey: 'margin_wkt',
          );
        }
      } else if (winId == t1Id) {
        final runMargin = r1 - r2;
        if (r1 < lowestDefendedRuns) {
          lowestDefendedRuns = r1;
          lowestDefended = CouncilRecordItem(
            title: 'Lowest Total Defended',
            headline: '$r1/$w1',
            holderName: (m['t1_name'] as String?) ?? '',
            holderSub: (m['t1_short'] as String?) ?? '',
            detail: 'vs ${m['t2_short']} (won by $runMargin runs)  •  $year',
            isTeam: true,
            entityId: t1Id,
            imagePath: m['t1_logo'] as String?,
            shortName: (m['t1_short'] as String?) ?? '',
            iconKey: 'defend',
          );
        }

        if (runMargin > maxRunMargin) {
          maxRunMargin = runMargin;
          biggestRunWin = CouncilRecordItem(
            title: 'Biggest Win (Runs)',
            headline: '$runMargin Run${runMargin == 1 ? '' : 's'}',
            holderName: (m['t1_name'] as String?) ?? '',
            holderSub: (m['t1_short'] as String?) ?? '',
            detail: 'vs ${m['t2_short']} ($r1/$w1 vs $r2/$w2)  •  $year',
            isTeam: true,
            entityId: t1Id,
            imagePath: m['t1_logo'] as String?,
            shortName: (m['t1_short'] as String?) ?? '',
            iconKey: 'margin_run',
          );
        }
      }
    }

    if (bestChase != null) teamRecords.add(bestChase);
    if (lowestDefended != null) teamRecords.add(lowestDefended);
    if (biggestRunWin != null) teamRecords.add(biggestRunWin);
    if (biggestWktWin != null) teamRecords.add(biggestWktWin);

    // =========================================================================
    // B. BATTING RECORDS (Single Innings / Single Match)
    // =========================================================================
    final battingRecords = <CouncilRecordItem>[];

    // B1. Highest Individual Score
    final hsRows = await db.rawQuery('''
      SELECT mps.runs_scored, mps.balls_faced, mps.is_not_out, mps.fours, mps.sixes, m.year,
             p.id AS player_id, p.name AS player_name, p.photo_path, p.jersey_number,
             t.short_name AS team_short, ot.short_name AS opp_short
      FROM match_player_stats mps
      INNER JOIN matches m ON mps.match_id = m.id
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      INNER JOIN players p ON mps.player_id = p.id
      INNER JOIN teams t ON mps.team_id = t.id
      INNER JOIN teams ot ON mps.opponent_team_id = ot.id
      WHERE c.council_id = ?
        AND m.status IN ('completed', 'abandoned')
        AND mps.did_bat = 1
        AND mps.runs_scored > 0$fmtSql
      ORDER BY mps.runs_scored DESC, mps.is_not_out DESC, mps.balls_faced ASC
      LIMIT 1
    ''', fmtArgs);
    if (hsRows.isNotEmpty) {
      final r = hsRows.first;
      final notOut = ((r['is_not_out'] as num?)?.toInt() ?? 0) == 1;
      battingRecords.add(
        CouncilRecordItem(
          title: 'Highest Individual Score',
          headline:
              '${r['runs_scored']}${notOut ? '*' : ''} (${r['balls_faced']})',
          holderName: (r['player_name'] as String?) ?? '',
          holderSub: (r['team_short'] as String?) ?? '',
          detail:
              'vs ${r['opp_short']}  •  ${r['fours']}x4s, ${r['sixes']}x6s  •  ${r['year']}',
          isTeam: false,
          entityId: (r['player_id'] as num).toInt(),
          imagePath: r['photo_path'] as String?,
          jerseyNumber: (r['jersey_number'] as num?)?.toInt() ?? 0,
          iconKey: 'bat_hs',
        ),
      );
    }

    // B2. Fastest Innings SR (Min 10 balls T20 / 25 ODI / 40 Test)
    final minSrBalls = switch (formatFilter) {
      CricketFormat.odi => 25,
      CricketFormat.test => 40,
      _ => 10,
    };
    final srRows = await db.rawQuery(
      '''
      SELECT mps.runs_scored, mps.balls_faced, mps.is_not_out, m.year,
             (mps.runs_scored * 100.0 / mps.balls_faced) AS sr,
             p.id AS player_id, p.name AS player_name, p.photo_path, p.jersey_number,
             t.short_name AS team_short, ot.short_name AS opp_short
      FROM match_player_stats mps
      INNER JOIN matches m ON mps.match_id = m.id
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      INNER JOIN players p ON mps.player_id = p.id
      INNER JOIN teams t ON mps.team_id = t.id
      INNER JOIN teams ot ON mps.opponent_team_id = ot.id
      WHERE c.council_id = ?
        AND m.status IN ('completed', 'abandoned')
        AND mps.balls_faced >= ?$fmtSql
      ORDER BY sr DESC, mps.runs_scored DESC
      LIMIT 1
    ''',
      [councilId, minSrBalls, if (formatFilter != null) formatFilter.name],
    );
    if (srRows.isNotEmpty) {
      final r = srRows.first;
      final notOut = ((r['is_not_out'] as num?)?.toInt() ?? 0) == 1;
      final sr = (r['sr'] as num?)?.toDouble() ?? 0.0;
      battingRecords.add(
        CouncilRecordItem(
          title: 'Best Innings Strike Rate',
          headline: 'SR ${sr.toStringAsFixed(1)}',
          holderName: (r['player_name'] as String?) ?? '',
          holderSub: (r['team_short'] as String?) ?? '',
          detail:
              '${r['runs_scored']}${notOut ? '*' : ''}(${r['balls_faced']}) vs ${r['opp_short']}  •  Min ${minSrBalls}b  •  ${r['year']}',
          isTeam: false,
          entityId: (r['player_id'] as num).toInt(),
          imagePath: r['photo_path'] as String?,
          jerseyNumber: (r['jersey_number'] as num?)?.toInt() ?? 0,
          iconKey: 'bat_sr',
        ),
      );
    }

    // B3. Most Sixes in an Innings
    final innSixRows = await db.rawQuery('''
      SELECT mps.sixes, mps.runs_scored, mps.balls_faced, m.year,
             p.id AS player_id, p.name AS player_name, p.photo_path, p.jersey_number,
             t.short_name AS team_short, ot.short_name AS opp_short
      FROM match_player_stats mps
      INNER JOIN matches m ON mps.match_id = m.id
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      INNER JOIN players p ON mps.player_id = p.id
      INNER JOIN teams t ON mps.team_id = t.id
      INNER JOIN teams ot ON mps.opponent_team_id = ot.id
      WHERE c.council_id = ?
        AND m.status IN ('completed', 'abandoned')
        AND mps.sixes > 0$fmtSql
      ORDER BY mps.sixes DESC, mps.runs_scored DESC
      LIMIT 1
    ''', fmtArgs);
    if (innSixRows.isNotEmpty) {
      final r = innSixRows.first;
      battingRecords.add(
        CouncilRecordItem(
          title: 'Most Sixes in an Innings',
          headline: '${r['sixes']} Sixes',
          holderName: (r['player_name'] as String?) ?? '',
          holderSub: (r['team_short'] as String?) ?? '',
          detail:
              '${r['runs_scored']}(${r['balls_faced']}) vs ${r['opp_short']}  •  ${r['year']}',
          isTeam: false,
          entityId: (r['player_id'] as num).toInt(),
          imagePath: r['photo_path'] as String?,
          jerseyNumber: (r['jersey_number'] as num?)?.toInt() ?? 0,
          iconKey: 'sixes',
        ),
      );
    }

    // B4. Best Single-Match Impact Rating
    final bestImpactRows = await db.rawQuery('''
      SELECT mps.match_rating, mps.did_bat, mps.runs_scored, mps.balls_faced, mps.is_not_out,
             mps.balls_bowled, mps.wickets_taken, mps.runs_conceded, m.year,
             p.id AS player_id, p.name AS player_name, p.photo_path, p.jersey_number,
             t.short_name AS team_short, ot.short_name AS opp_short
      FROM match_player_stats mps
      INNER JOIN matches m ON mps.match_id = m.id
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      INNER JOIN players p ON mps.player_id = p.id
      INNER JOIN teams t ON mps.team_id = t.id
      INNER JOIN teams ot ON mps.opponent_team_id = ot.id
      WHERE c.council_id = ?
        AND m.status IN ('completed', 'abandoned')$fmtSql
      ORDER BY mps.match_rating DESC
      LIMIT 1
    ''', fmtArgs);
    if (bestImpactRows.isNotEmpty) {
      final r = bestImpactRows.first;
      final rtg = (r['match_rating'] as num?)?.toDouble() ?? 0.0;
      final parts = <String>[];
      if (((r['did_bat'] as num?)?.toInt() ?? 0) == 1) {
        final no = ((r['is_not_out'] as num?)?.toInt() ?? 0) == 1;
        parts.add('${r['runs_scored']}${no ? '*' : ''}(${r['balls_faced']})');
      }
      if (((r['balls_bowled'] as num?)?.toInt() ?? 0) > 0) {
        parts.add('${r['wickets_taken']}/${r['runs_conceded']}');
      }
      battingRecords.add(
        CouncilRecordItem(
          title: 'Best Match Impact Rating',
          headline: '${rtg.toStringAsFixed(0)} PTS',
          holderName: (r['player_name'] as String?) ?? '',
          holderSub: (r['team_short'] as String?) ?? '',
          detail: '${parts.join(' & ')} vs ${r['opp_short']}  •  ${r['year']}',
          isTeam: false,
          entityId: (r['player_id'] as num).toInt(),
          imagePath: r['photo_path'] as String?,
          jerseyNumber: (r['jersey_number'] as num?)?.toInt() ?? 0,
          iconKey: 'impact',
        ),
      );
    }

    // =========================================================================
    // C. BOWLING RECORDS (Single Spell)
    // =========================================================================
    final bowlingRecords = <CouncilRecordItem>[];

    // C1. Best Bowling Figures (BBI)
    final bbiRows = await db.rawQuery('''
      SELECT mps.wickets_taken, mps.runs_conceded, mps.balls_bowled, mps.maidens, m.year,
             p.id AS player_id, p.name AS player_name, p.photo_path, p.jersey_number,
             t.short_name AS team_short, ot.short_name AS opp_short
      FROM match_player_stats mps
      INNER JOIN matches m ON mps.match_id = m.id
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      INNER JOIN players p ON mps.player_id = p.id
      INNER JOIN teams t ON mps.team_id = t.id
      INNER JOIN teams ot ON mps.opponent_team_id = ot.id
      WHERE c.council_id = ?
        AND m.status IN ('completed', 'abandoned')
        AND mps.wickets_taken > 0$fmtSql
      ORDER BY mps.wickets_taken DESC, mps.runs_conceded ASC, mps.balls_bowled ASC
      LIMIT 1
    ''', fmtArgs);
    if (bbiRows.isNotEmpty) {
      final r = bbiRows.first;
      bowlingRecords.add(
        CouncilRecordItem(
          title: 'Best Bowling Figures',
          headline: '${r['wickets_taken']}/${r['runs_conceded']}',
          holderName: (r['player_name'] as String?) ?? '',
          holderSub: (r['team_short'] as String?) ?? '',
          detail:
              'vs ${r['opp_short']}  •  ${_oversFmt((r['balls_bowled'] as num).toInt())} ov  •  ${r['year']}',
          isTeam: false,
          entityId: (r['player_id'] as num).toInt(),
          imagePath: r['photo_path'] as String?,
          jerseyNumber: (r['jersey_number'] as num?)?.toInt() ?? 0,
          iconKey: 'bowl_bbi',
        ),
      );
    }

    // C2. Most Economical Spell (Min 2 overs T20 / 4 ODI / 6 Test; fallback 1 over)
    final minSpellBalls = switch (formatFilter) {
      CricketFormat.odi => 24,
      CricketFormat.test => 36,
      _ => 12,
    };
    var ecoSpellRows = await db.rawQuery(
      '''
      SELECT mps.runs_conceded, mps.balls_bowled, mps.wickets_taken, m.year,
             (mps.runs_conceded * 6.0 / mps.balls_bowled) AS eco,
             p.id AS player_id, p.name AS player_name, p.photo_path, p.jersey_number,
             t.short_name AS team_short, ot.short_name AS opp_short
      FROM match_player_stats mps
      INNER JOIN matches m ON mps.match_id = m.id
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      INNER JOIN players p ON mps.player_id = p.id
      INNER JOIN teams t ON mps.team_id = t.id
      INNER JOIN teams ot ON mps.opponent_team_id = ot.id
      WHERE c.council_id = ?
        AND m.status IN ('completed', 'abandoned')
        AND mps.balls_bowled >= ?$fmtSql
      ORDER BY eco ASC, mps.balls_bowled DESC, mps.wickets_taken DESC
      LIMIT 1
    ''',
      [councilId, minSpellBalls, if (formatFilter != null) formatFilter.name],
    );
    if (ecoSpellRows.isEmpty) {
      ecoSpellRows = await db.rawQuery('''
        SELECT mps.runs_conceded, mps.balls_bowled, mps.wickets_taken, m.year,
               (mps.runs_conceded * 6.0 / mps.balls_bowled) AS eco,
               p.id AS player_id, p.name AS player_name, p.photo_path, p.jersey_number,
               t.short_name AS team_short, ot.short_name AS opp_short
        FROM match_player_stats mps
        INNER JOIN matches m ON mps.match_id = m.id
        INNER JOIN tournament_editions te ON m.edition_id = te.id
        INNER JOIN competitions c ON te.competition_id = c.id
        INNER JOIN players p ON mps.player_id = p.id
        INNER JOIN teams t ON mps.team_id = t.id
        INNER JOIN teams ot ON mps.opponent_team_id = ot.id
        WHERE c.council_id = ?
          AND m.status IN ('completed', 'abandoned')
          AND mps.balls_bowled >= 6$fmtSql
        ORDER BY eco ASC, mps.balls_bowled DESC
        LIMIT 1
      ''', fmtArgs);
    }
    if (ecoSpellRows.isNotEmpty) {
      final r = ecoSpellRows.first;
      final eco = (r['eco'] as num?)?.toDouble() ?? 0.0;
      bowlingRecords.add(
        CouncilRecordItem(
          title: 'Most Economical Spell',
          headline: 'ECO ${eco.toStringAsFixed(2)}',
          holderName: (r['player_name'] as String?) ?? '',
          holderSub: (r['team_short'] as String?) ?? '',
          detail:
              '${_oversFmt((r['balls_bowled'] as num).toInt())}-0-${r['runs_conceded']}-${r['wickets_taken']} vs ${r['opp_short']}  •  ${r['year']}',
          isTeam: false,
          entityId: (r['player_id'] as num).toInt(),
          imagePath: r['photo_path'] as String?,
          jerseyNumber: (r['jersey_number'] as num?)?.toInt() ?? 0,
          iconKey: 'bowl_eco',
        ),
      );
    }

    // C3. Most Maidens in an Innings
    final mdnRows = await db.rawQuery('''
      SELECT mps.maidens, mps.balls_bowled, mps.runs_conceded, mps.wickets_taken, m.year,
             p.id AS player_id, p.name AS player_name, p.photo_path, p.jersey_number,
             t.short_name AS team_short, ot.short_name AS opp_short
      FROM match_player_stats mps
      INNER JOIN matches m ON mps.match_id = m.id
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      INNER JOIN players p ON mps.player_id = p.id
      INNER JOIN teams t ON mps.team_id = t.id
      INNER JOIN teams ot ON mps.opponent_team_id = ot.id
      WHERE c.council_id = ?
        AND m.status IN ('completed', 'abandoned')
        AND mps.maidens > 0$fmtSql
      ORDER BY mps.maidens DESC, mps.runs_conceded ASC
      LIMIT 1
    ''', fmtArgs);
    if (mdnRows.isNotEmpty) {
      final r = mdnRows.first;
      bowlingRecords.add(
        CouncilRecordItem(
          title: 'Most Maidens in an Innings',
          headline: '${r['maidens']} Maiden${r['maidens'] == 1 ? '' : 's'}',
          holderName: (r['player_name'] as String?) ?? '',
          holderSub: (r['team_short'] as String?) ?? '',
          detail:
              '${_oversFmt((r['balls_bowled'] as num).toInt())} ov, ${r['wickets_taken']}/${r['runs_conceded']} vs ${r['opp_short']}  •  ${r['year']}',
          isTeam: false,
          entityId: (r['player_id'] as num).toInt(),
          imagePath: r['photo_path'] as String?,
          jerseyNumber: (r['jersey_number'] as num?)?.toInt() ?? 0,
          iconKey: 'maidens',
        ),
      );
    }

    // =========================================================================
    // D. ALL-TIME CAREER & DYNASTY RECORDS (Council Scope)
    // =========================================================================
    final careerRecords = <CouncilRecordItem>[];

    // D1. Most Career Runs
    final careerRunRows = await db.rawQuery('''
      SELECT p.id AS player_id, p.name AS player_name, p.photo_path, p.jersey_number,
             COUNT(DISTINCT mps.match_id) AS matches,
             SUM(mps.runs_scored) AS runs,
             SUM(mps.balls_faced) AS balls,
             (
               SELECT t2.short_name FROM match_player_stats m2
               INNER JOIN teams t2 ON m2.team_id = t2.id
               WHERE m2.player_id = p.id ORDER BY m2.id DESC LIMIT 1
             ) AS team_short
      FROM match_player_stats mps
      INNER JOIN matches m ON mps.match_id = m.id
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      INNER JOIN players p ON mps.player_id = p.id
      WHERE c.council_id = ?
        AND m.status IN ('completed', 'abandoned')$fmtSql
      GROUP BY p.id
      HAVING SUM(mps.runs_scored) > 0
      ORDER BY runs DESC, balls ASC
      LIMIT 1
    ''', fmtArgs);
    if (careerRunRows.isNotEmpty) {
      final r = careerRunRows.first;
      final runs = (r['runs'] as num).toInt();
      final balls = (r['balls'] as num).toInt();
      final sr = balls > 0 ? (runs / balls) * 100.0 : 0.0;
      careerRecords.add(
        CouncilRecordItem(
          title: 'Most Career Runs',
          headline: '$runs Runs',
          holderName: (r['player_name'] as String?) ?? '',
          holderSub: (r['team_short'] as String?) ?? '',
          detail: '${r['matches']} Matches  •  SR ${sr.toStringAsFixed(1)}',
          isTeam: false,
          entityId: (r['player_id'] as num).toInt(),
          imagePath: r['photo_path'] as String?,
          jerseyNumber: (r['jersey_number'] as num?)?.toInt() ?? 0,
          iconKey: 'career_runs',
        ),
      );
    }

    // D2. Most Career Wickets
    final careerWktRows = await db.rawQuery('''
      SELECT p.id AS player_id, p.name AS player_name, p.photo_path, p.jersey_number,
             COUNT(DISTINCT mps.match_id) AS matches,
             SUM(mps.wickets_taken) AS wkts,
             SUM(mps.runs_conceded) AS runs_c,
             SUM(mps.balls_bowled) AS balls_b,
             (
               SELECT t2.short_name FROM match_player_stats m2
               INNER JOIN teams t2 ON m2.team_id = t2.id
               WHERE m2.player_id = p.id ORDER BY m2.id DESC LIMIT 1
             ) AS team_short
      FROM match_player_stats mps
      INNER JOIN matches m ON mps.match_id = m.id
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      INNER JOIN players p ON mps.player_id = p.id
      WHERE c.council_id = ?
        AND m.status IN ('completed', 'abandoned')$fmtSql
      GROUP BY p.id
      HAVING SUM(mps.wickets_taken) > 0
      ORDER BY wkts DESC, runs_c ASC
      LIMIT 1
    ''', fmtArgs);
    if (careerWktRows.isNotEmpty) {
      final r = careerWktRows.first;
      final ballsB = (r['balls_b'] as num).toInt();
      final runsC = (r['runs_c'] as num).toInt();
      final eco = ballsB > 0 ? (runsC * 6.0) / ballsB : 0.0;
      careerRecords.add(
        CouncilRecordItem(
          title: 'Most Career Wickets',
          headline: '${r['wkts']} Wickets',
          holderName: (r['player_name'] as String?) ?? '',
          holderSub: (r['team_short'] as String?) ?? '',
          detail: '${r['matches']} Matches  •  Eco ${eco.toStringAsFixed(2)}',
          isTeam: false,
          entityId: (r['player_id'] as num).toInt(),
          imagePath: r['photo_path'] as String?,
          jerseyNumber: (r['jersey_number'] as num?)?.toInt() ?? 0,
          iconKey: 'career_wkts',
        ),
      );
    }

    // D3. Most Career Sixes
    final careerSixRows = await db.rawQuery('''
      SELECT p.id AS player_id, p.name AS player_name, p.photo_path, p.jersey_number,
             COUNT(DISTINCT mps.match_id) AS matches,
             SUM(mps.sixes) AS sixes,
             SUM(mps.fours) AS fours,
             (
               SELECT t2.short_name FROM match_player_stats m2
               INNER JOIN teams t2 ON m2.team_id = t2.id
               WHERE m2.player_id = p.id ORDER BY m2.id DESC LIMIT 1
             ) AS team_short
      FROM match_player_stats mps
      INNER JOIN matches m ON mps.match_id = m.id
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      INNER JOIN players p ON mps.player_id = p.id
      WHERE c.council_id = ?
        AND m.status IN ('completed', 'abandoned')$fmtSql
      GROUP BY p.id
      HAVING SUM(mps.sixes) > 0
      ORDER BY sixes DESC, fours DESC
      LIMIT 1
    ''', fmtArgs);
    if (careerSixRows.isNotEmpty) {
      final r = careerSixRows.first;
      careerRecords.add(
        CouncilRecordItem(
          title: 'Most Career Sixes',
          headline: '${r['sixes']} Sixes',
          holderName: (r['player_name'] as String?) ?? '',
          holderSub: (r['team_short'] as String?) ?? '',
          detail: '${r['matches']} Matches  •  ${r['fours']} Fours',
          isTeam: false,
          entityId: (r['player_id'] as num).toInt(),
          imagePath: r['photo_path'] as String?,
          jerseyNumber: (r['jersey_number'] as num?)?.toInt() ?? 0,
          iconKey: 'sixes',
        ),
      );
    }

    // D4. Most Fielding Dismissals
    final careerFieldRows = await db.rawQuery('''
      SELECT p.id AS player_id, p.name AS player_name, p.photo_path, p.jersey_number,
             SUM(mps.catches) AS ct,
             SUM(mps.stumpings) AS st,
             SUM(mps.run_outs) AS ro,
             SUM(mps.catches + mps.stumpings + mps.run_outs) AS dis,
             (
               SELECT t2.short_name FROM match_player_stats m2
               INNER JOIN teams t2 ON m2.team_id = t2.id
               WHERE m2.player_id = p.id ORDER BY m2.id DESC LIMIT 1
             ) AS team_short
      FROM match_player_stats mps
      INNER JOIN matches m ON mps.match_id = m.id
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      INNER JOIN players p ON mps.player_id = p.id
      WHERE c.council_id = ?
        AND m.status IN ('completed', 'abandoned')$fmtSql
      GROUP BY p.id
      HAVING dis > 0
      ORDER BY dis DESC, ct DESC
      LIMIT 1
    ''', fmtArgs);
    if (careerFieldRows.isNotEmpty) {
      final r = careerFieldRows.first;
      careerRecords.add(
        CouncilRecordItem(
          title: 'Most Fielding Dismissals',
          headline: '${r['dis']} Dismissals',
          holderName: (r['player_name'] as String?) ?? '',
          holderSub: (r['team_short'] as String?) ?? '',
          detail: '${r['ct']} Ct  •  ${r['st']} St  •  ${r['ro']} RO',
          isTeam: false,
          entityId: (r['player_id'] as num).toInt(),
          imagePath: r['photo_path'] as String?,
          jerseyNumber: (r['jersey_number'] as num?)?.toInt() ?? 0,
          iconKey: 'fielding',
        ),
      );
    }

    // D5. Most POTM Awards
    final potmRows = await db.rawQuery('''
      SELECT p.id AS player_id, p.name AS player_name, p.photo_path, p.jersey_number,
             COUNT(*) AS potm_cnt,
             (
               SELECT t2.short_name FROM match_player_stats m2
               INNER JOIN teams t2 ON m2.team_id = t2.id
               WHERE m2.player_id = p.id ORDER BY m2.id DESC LIMIT 1
             ) AS team_short
      FROM matches m
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      INNER JOIN players p ON m.potm_player_id = p.id
      WHERE c.council_id = ?
        AND m.status = 'completed'
        AND m.potm_player_id IS NOT NULL$fmtSql
      GROUP BY p.id
      ORDER BY potm_cnt DESC
      LIMIT 1
    ''', fmtArgs);
    if (potmRows.isNotEmpty) {
      final r = potmRows.first;
      final cnt = (r['potm_cnt'] as num).toInt();
      careerRecords.add(
        CouncilRecordItem(
          title: 'Most POTM Awards',
          headline: '$cnt POTM${cnt == 1 ? '' : 's'}',
          holderName: (r['player_name'] as String?) ?? '',
          holderSub: (r['team_short'] as String?) ?? '',
          detail: 'All-Time Player of the Match Leader',
          isTeam: false,
          entityId: (r['player_id'] as num).toInt(),
          imagePath: r['photo_path'] as String?,
          jerseyNumber: (r['jersey_number'] as num?)?.toInt() ?? 0,
          iconKey: 'potm',
        ),
      );
    }

    // D6. Most Tournament Trophies (Team Dynasty)
    final trophyRows = await db.rawQuery(
      '''
      SELECT t.id AS team_id, t.name AS team_name, t.short_name AS team_short, t.logo_path AS team_logo,
             COUNT(*) AS titles
      FROM tournament_editions te
      INNER JOIN competitions c ON te.competition_id = c.id
      INNER JOIN teams t ON te.winner_team_id = t.id
      WHERE c.council_id = ?
        AND te.status = 'completed'
        AND te.winner_team_id IS NOT NULL
      GROUP BY t.id
      ORDER BY titles DESC, t.name ASC
      LIMIT 1
    ''',
      [councilId],
    );
    if (trophyRows.isNotEmpty) {
      final r = trophyRows.first;
      final titles = (r['titles'] as num).toInt();
      careerRecords.add(
        CouncilRecordItem(
          title: 'Most Tournament Trophies',
          headline: '$titles Title${titles == 1 ? '' : 's'}',
          holderName: (r['team_name'] as String?) ?? '',
          holderSub: (r['team_short'] as String?) ?? '',
          detail: 'Most Successful Franchise in Council History',
          isTeam: true,
          entityId: (r['team_id'] as num).toInt(),
          imagePath: r['team_logo'] as String?,
          shortName: (r['team_short'] as String?) ?? '',
          iconKey: 'trophies',
        ),
      );
    }

    return CouncilInfoBundle(
      foundedYear: foundedYear,
      currentYear: currentYear,
      totalTeams: totalTeams,
      totalPlayers: totalPlayers,
      totalCompetitions: totalCompetitions,
      completedTournaments: completedTournaments,
      ongoingTournaments: ongoingTournaments,
      totalMatches: totalMatches,
      totalRuns: totalRuns,
      totalWickets: totalWickets,
      totalSixes: totalSixes,
      totalFours: totalFours,
      totalAwards: totalAwards,
      championsRoll: championsRoll,
      teamRecords: teamRecords,
      battingRecords: battingRecords,
      bowlingRecords: bowlingRecords,
      careerRecords: careerRecords,
    );
  }
}
