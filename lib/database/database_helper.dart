import 'dart:convert';

import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../engine/awards_engine.dart';
import '../engine/rating_engine.dart';
import '../models/award.dart';
import '../models/council.dart';
import '../models/match.dart';
import '../models/player.dart';
import '../models/team.dart';
import '../models/tournament.dart';

class DatabaseHelper {
  static const int currentDbVersion = 1;

  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('score_sim.db');
    return _database!;
  }

  Future<String> getDatabaseFilePath() async {
    final dbPath = await getDatabasesPath();
    return join(dbPath, 'score_sim.db');
  }

  /// Flushes WAL frames cleanly into `score_sim.db` before single-file export.
  Future<void> checkpointWal() async {
    if (_database == null) return;
    try {
      await _database!.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
    } catch (_) {}
  }

  /// Safely closes the active SQLite connection before exporting or replacing `score_sim.db`.
  Future<void> closeDatabase() async {
    if (_database != null) {
      await checkpointWal();
      await _database!.close();
      _database = null;
    }
  }

  Future<Database> _initDB(String fileName) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, fileName);

    return await openDatabase(
      path,
      version: currentDbVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onOpen: (db) async {
        await db.rawQuery('PRAGMA journal_mode = WAL');
        await db.execute('PRAGMA synchronous = NORMAL');
        await db.execute('PRAGMA temp_store = MEMORY');
        await db.execute('PRAGMA cache_size = -16000');
      },
      onCreate: _createDB,
    );
  }

  Future<void> _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE councils (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        logo_path TEXT,
        founded_year INTEGER NOT NULL DEFAULT 2025,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE teams (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        council_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        short_name TEXT NOT NULL DEFAULT '',
        logo_path TEXT,
        created_at TEXT NOT NULL,
        FOREIGN KEY (council_id) REFERENCES councils (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE players (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        role TEXT NOT NULL,
        batting_style TEXT NOT NULL,
        jersey_number INTEGER NOT NULL DEFAULT 0,
        photo_path TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE team_players (
        team_id INTEGER NOT NULL,
        player_id INTEGER NOT NULL,
        is_captain INTEGER NOT NULL DEFAULT 0,
        is_vice_captain INTEGER NOT NULL DEFAULT 0,
        is_wk INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (team_id, player_id),
        FOREIGN KEY (team_id) REFERENCES teams (id) ON DELETE CASCADE,
        FOREIGN KEY (player_id) REFERENCES players (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE app_settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');

    await db.insert('app_settings', {
      'key': 'current_year',
      'value': '2025',
    }, conflictAlgorithm: ConflictAlgorithm.ignore);

    await db.execute('''
      CREATE TABLE competitions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        council_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        created_at TEXT NOT NULL,
        FOREIGN KEY (council_id) REFERENCES councils (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE tournament_editions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        competition_id INTEGER NOT NULL,
        year INTEGER NOT NULL,
        season_number INTEGER NOT NULL DEFAULT 1,
        image_path TEXT,
        status TEXT NOT NULL DEFAULT 'ongoing',
        winner_team_id INTEGER,
        created_at TEXT NOT NULL,
        FOREIGN KEY (competition_id) REFERENCES competitions (id) ON DELETE CASCADE,
        FOREIGN KEY (winner_team_id) REFERENCES teams (id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE edition_teams (
        edition_id INTEGER NOT NULL,
        team_id INTEGER NOT NULL,
        qualification_status TEXT NOT NULL DEFAULT 'none',
        PRIMARY KEY (edition_id, team_id),
        FOREIGN KEY (edition_id) REFERENCES tournament_editions (id) ON DELETE CASCADE,
        FOREIGN KEY (team_id) REFERENCES teams (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE tournament_groups (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        edition_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        display_order INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (edition_id) REFERENCES tournament_editions (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE tournament_group_teams (
        group_id INTEGER NOT NULL,
        team_id INTEGER NOT NULL,
        qualification_status TEXT NOT NULL DEFAULT 'none',
        PRIMARY KEY (group_id, team_id),
        FOREIGN KEY (group_id) REFERENCES tournament_groups (id) ON DELETE CASCADE,
        FOREIGN KEY (team_id) REFERENCES teams (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE matches (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        edition_id INTEGER NOT NULL,
        group_id INTEGER,
        counts_for_points INTEGER NOT NULL DEFAULT 0,
        match_stage TEXT NOT NULL DEFAULT 'match',
        match_title TEXT NOT NULL,
        format TEXT NOT NULL DEFAULT 't20',
        overs_limit INTEGER,
        year INTEGER NOT NULL,
        team_a_id INTEGER NOT NULL,
        team_b_id INTEGER NOT NULL,
        toss_winner_id INTEGER,
        toss_decision TEXT,
        status TEXT NOT NULL DEFAULT 'scheduled',
        result_type TEXT,
        winner_team_id INTEGER,
        result_summary TEXT,
        potm_player_id INTEGER,
        created_at TEXT NOT NULL,
        completed_at TEXT,
        live_state_json TEXT,
        FOREIGN KEY (edition_id) REFERENCES tournament_editions (id) ON DELETE CASCADE,
        FOREIGN KEY (group_id) REFERENCES tournament_groups (id) ON DELETE SET NULL,
        FOREIGN KEY (team_a_id) REFERENCES teams (id) ON DELETE CASCADE,
        FOREIGN KEY (team_b_id) REFERENCES teams (id) ON DELETE CASCADE,
        FOREIGN KEY (toss_winner_id) REFERENCES teams (id) ON DELETE SET NULL,
        FOREIGN KEY (winner_team_id) REFERENCES teams (id) ON DELETE SET NULL,
        FOREIGN KEY (potm_player_id) REFERENCES players (id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE match_squads (
        match_id INTEGER NOT NULL,
        team_id INTEGER NOT NULL,
        player_id INTEGER NOT NULL,
        is_playing_xi INTEGER NOT NULL DEFAULT 0,
        is_captain INTEGER NOT NULL DEFAULT 0,
        is_vice_captain INTEGER NOT NULL DEFAULT 0,
        is_wk INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (match_id, team_id, player_id),
        FOREIGN KEY (match_id) REFERENCES matches (id) ON DELETE CASCADE,
        FOREIGN KEY (team_id) REFERENCES teams (id) ON DELETE CASCADE,
        FOREIGN KEY (player_id) REFERENCES players (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE match_innings (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        match_id INTEGER NOT NULL,
        innings_number INTEGER NOT NULL,
        batting_team_id INTEGER NOT NULL,
        bowling_team_id INTEGER NOT NULL,
        runs INTEGER NOT NULL DEFAULT 0,
        wickets INTEGER NOT NULL DEFAULT 0,
        balls_bowled INTEGER NOT NULL DEFAULT 0,
        is_all_out INTEGER NOT NULL DEFAULT 0,
        is_super_over INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (match_id) REFERENCES matches (id) ON DELETE CASCADE,
        FOREIGN KEY (batting_team_id) REFERENCES teams (id) ON DELETE CASCADE,
        FOREIGN KEY (bowling_team_id) REFERENCES teams (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE match_player_stats (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        match_id INTEGER NOT NULL,
        innings_number INTEGER NOT NULL DEFAULT 1,
        player_id INTEGER NOT NULL,
        team_id INTEGER NOT NULL,
        opponent_team_id INTEGER NOT NULL,
        did_bat INTEGER NOT NULL DEFAULT 0,
        runs_scored INTEGER NOT NULL DEFAULT 0,
        balls_faced INTEGER NOT NULL DEFAULT 0,
        fours INTEGER NOT NULL DEFAULT 0,
        sixes INTEGER NOT NULL DEFAULT 0,
        is_not_out INTEGER NOT NULL DEFAULT 0,
        dismissal_type TEXT,
        bowler_id INTEGER,
        fielder_id INTEGER,
        balls_bowled INTEGER NOT NULL DEFAULT 0,
        maidens INTEGER NOT NULL DEFAULT 0,
        runs_conceded INTEGER NOT NULL DEFAULT 0,
        wickets_taken INTEGER NOT NULL DEFAULT 0,
        wides INTEGER NOT NULL DEFAULT 0,
        no_balls INTEGER NOT NULL DEFAULT 0,
        dot_balls_faced INTEGER NOT NULL DEFAULT 0,
        dot_balls_bowled INTEGER NOT NULL DEFAULT 0,
        catches INTEGER NOT NULL DEFAULT 0,
        stumpings INTEGER NOT NULL DEFAULT 0,
        run_outs INTEGER NOT NULL DEFAULT 0,
        match_rating REAL NOT NULL DEFAULT 0.0,
        FOREIGN KEY (match_id) REFERENCES matches (id) ON DELETE CASCADE,
        FOREIGN KEY (player_id) REFERENCES players (id) ON DELETE CASCADE,
        FOREIGN KEY (team_id) REFERENCES teams (id) ON DELETE CASCADE,
        FOREIGN KEY (opponent_team_id) REFERENCES teams (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE council_ratings (
        council_id INTEGER NOT NULL,
        format TEXT NOT NULL,
        category TEXT NOT NULL,
        entity_id INTEGER NOT NULL,
        rating REAL NOT NULL DEFAULT 0.0,
        raw_ema REAL NOT NULL DEFAULT 0.0,
        peak_rating REAL NOT NULL DEFAULT 0.0,
        matches_counted INTEGER NOT NULL DEFAULT 0,
        updated_at TEXT NOT NULL,
        PRIMARY KEY (council_id, format, category, entity_id),
        FOREIGN KEY (council_id) REFERENCES councils (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE awards (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        council_id INTEGER NOT NULL,
        year INTEGER NOT NULL,
        edition_id INTEGER,
        edition_name TEXT,
        format TEXT NOT NULL DEFAULT 'all',
        scope TEXT NOT NULL,
        award_type TEXT NOT NULL,
        award_title TEXT NOT NULL,
        recipient_type TEXT NOT NULL,
        recipient_id INTEGER NOT NULL,
        recipient_name TEXT NOT NULL,
        recipient_sub TEXT NOT NULL DEFAULT '',
        recipient_image TEXT,
        recipient_jersey INTEGER NOT NULL DEFAULT 0,
        stat_headline TEXT NOT NULL,
        stat_details TEXT NOT NULL,
        prestige_rank INTEGER NOT NULL DEFAULT 50,
        created_at TEXT NOT NULL,
        FOREIGN KEY (council_id) REFERENCES councils (id) ON DELETE CASCADE,
        FOREIGN KEY (edition_id) REFERENCES tournament_editions (id) ON DELETE CASCADE
      )
    ''');

    // 17 Composite Indexes tuned for 20,000+ matches (~440,000+ player stat rows)
    await db.execute(
      'CREATE INDEX idx_matches_edition_status ON matches (edition_id, status)',
    );
    await db.execute(
      'CREATE INDEX idx_matches_year_format ON matches (year, format, status)',
    );
    await db.execute(
      'CREATE INDEX idx_matches_team_a ON matches (team_a_id, status)',
    );
    await db.execute(
      'CREATE INDEX idx_matches_team_b ON matches (team_b_id, status)',
    );
    await db.execute(
      'CREATE INDEX idx_matches_potm ON matches (potm_player_id)',
    );
    await db.execute(
      'CREATE INDEX idx_matches_edition_points ON matches (edition_id, group_id, counts_for_points, status)',
    );
    await db.execute(
      'CREATE INDEX idx_match_innings_match ON match_innings (match_id, is_super_over)',
    );
    await db.execute(
      'CREATE INDEX idx_match_innings_batting ON match_innings (batting_team_id, is_super_over)',
    );
    await db.execute(
      'CREATE INDEX idx_mps_match ON match_player_stats (match_id)',
    );
    await db.execute(
      'CREATE INDEX idx_mps_player ON match_player_stats (player_id)',
    );
    await db.execute(
      'CREATE INDEX idx_mps_team ON match_player_stats (team_id)',
    );
    await db.execute(
      'CREATE INDEX idx_mps_team_player ON match_player_stats (team_id, player_id)',
    );
    await db.execute(
      'CREATE INDEX idx_mps_player_opp ON match_player_stats (player_id, opponent_team_id)',
    );
    await db.execute(
      'CREATE INDEX idx_mps_match_rating ON match_player_stats (match_rating DESC)',
    );
    await db.execute(
      'CREATE INDEX idx_council_ratings_lookup ON council_ratings (council_id, format, category, rating DESC)',
    );
    await db.execute(
      'CREATE INDEX idx_awards_council_year ON awards (council_id, year DESC, prestige_rank ASC)',
    );
    await db.execute(
      'CREATE INDEX idx_awards_recipient ON awards (recipient_type, recipient_id)',
    );
  }

  // --- App-Level Calendar Year Operations ---

  Future<int> getCurrentYear() async {
    final db = await database;
    final result = await db.query(
      'app_settings',
      where: 'key = ?',
      whereArgs: ['current_year'],
      limit: 1,
    );
    if (result.isEmpty) return 2025;
    return int.tryParse(result.first['value'] as String) ?? 2025;
  }

  Future<int> advanceYear() async {
    final db = await database;
    final current = await getCurrentYear();
    final nextYear = current + 1;
    await db.insert('app_settings', {
      'key': 'current_year',
      'value': nextYear.toString(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    return nextYear;
  }

  /// Strict Year-End Gate: counts unfinished tournaments across ALL councils.
  Future<int> countOngoingTournaments() async {
    final db = await database;
    final result = await db.rawQuery(
      "SELECT COUNT(*) as cnt FROM tournament_editions WHERE status = 'ongoing'",
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  // --- Council CRUD Operations ---

  Future<Council> createCouncil(Council council) async {
    final db = await database;
    final id = await db.insert('councils', council.toMap());
    return council.copyWith(id: id);
  }

  Future<List<Council>> getAllCouncils() async {
    final db = await database;
    final result = await db.query('councils', orderBy: 'created_at DESC');
    return result.map((map) => Council.fromMap(map)).toList();
  }

  Future<int> updateCouncil(Council council) async {
    final db = await database;
    return await db.update(
      'councils',
      council.toMap(),
      where: 'id = ?',
      whereArgs: [council.id],
    );
  }

  Future<int> deleteCouncil(int id) async {
    final db = await database;
    return await db.delete('councils', where: 'id = ?', whereArgs: [id]);
  }

  // --- Team CRUD Operations ---

  Future<Team> createTeam(Team team) async {
    final db = await database;
    final id = await db.insert('teams', team.toMap());
    return team.copyWith(id: id);
  }

  Future<List<Team>> getTeamsByCouncil(int councilId) async {
    final db = await database;
    final result = await db.query(
      'teams',
      where: 'council_id = ?',
      whereArgs: [councilId],
      orderBy: 'created_at ASC',
    );
    return result.map((map) => Team.fromMap(map)).toList();
  }

  Future<int> updateTeam(Team team) async {
    final db = await database;
    return await db.update(
      'teams',
      team.toMap(),
      where: 'id = ?',
      whereArgs: [team.id],
    );
  }

  Future<int> deleteTeam(int id) async {
    final db = await database;
    return await db.transaction((txn) async {
      await txn.delete(
        'council_ratings',
        where: "category = 'team' AND entity_id = ?",
        whereArgs: [id],
      );
      return await txn.delete('teams', where: 'id = ?', whereArgs: [id]);
    });
  }

  // --- Global Player & Squad Operations ---

  Future<Player> createPlayer(Player player) async {
    final db = await database;
    final id = await db.insert('players', player.toMap());
    return player.copyWith(id: id);
  }

  Future<Player?> getPlayerById(int playerId) async {
    final db = await database;
    final result = await db.query(
      'players',
      where: 'id = ?',
      whereArgs: [playerId],
      limit: 1,
    );
    if (result.isEmpty) return null;
    return Player.fromMap(result.first);
  }

  Future<int> updatePlayer(Player player) async {
    final db = await database;
    return await db.update(
      'players',
      player.toMap(),
      where: 'id = ?',
      whereArgs: [player.id],
    );
  }

  Future<int> deletePlayerPermanently(int playerId) async {
    final db = await database;
    return await db.transaction((txn) async {
      await txn.delete(
        'council_ratings',
        where: "category IN ('batting', 'bowling', 'all_rounder') AND entity_id = ?",
        whereArgs: [playerId],
      );
      return await txn.delete(
        'players',
        where: 'id = ?',
        whereArgs: [playerId],
      );
    });
  }

  Future<bool> addPlayerToTeam(int teamId, int playerId) async {
    final db = await database;
    final existing = await db.query(
      'team_players',
      where: 'team_id = ? AND player_id = ?',
      whereArgs: [teamId, playerId],
      limit: 1,
    );
    if (existing.isNotEmpty) return false;

    await db.insert('team_players', {
      'team_id': teamId,
      'player_id': playerId,
      'is_captain': 0,
      'is_vice_captain': 0,
      'is_wk': 0,
    });
    return true;
  }

  Future<int> removePlayerFromTeam(int teamId, int playerId) async {
    final db = await database;
    return await db.delete(
      'team_players',
      where: 'team_id = ? AND player_id = ?',
      whereArgs: [teamId, playerId],
    );
  }

  Future<List<TeamPlayer>> getTeamPlayers(int teamId) async {
    final db = await database;
    final result = await db.rawQuery(
      '''
      SELECT p.*, tp.team_id, tp.is_captain, tp.is_vice_captain, tp.is_wk
      FROM players p
      INNER JOIN team_players tp ON p.id = tp.player_id
      WHERE tp.team_id = ?
      ORDER BY p.name ASC
    ''',
      [teamId],
    );

    return result.map((map) => TeamPlayer.fromJoinedMap(map)).toList();
  }

  Future<void> toggleTeamRole({
    required int teamId,
    required int playerId,
    required String column,
    required bool currentlyActive,
  }) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.update(
        'team_players',
        {column: 0},
        where: 'team_id = ?',
        whereArgs: [teamId],
      );

      if (!currentlyActive) {
        await txn.update(
          'team_players',
          {column: 1},
          where: 'team_id = ? AND player_id = ?',
          whereArgs: [teamId, playerId],
        );
      }
    });
  }

  // --- Competitions & Tournament Editions Operations ---

  Future<List<Competition>> getCompetitionsByCouncil(int councilId) async {
    final db = await database;
    final result = await db.query(
      'competitions',
      where: 'council_id = ?',
      whereArgs: [councilId],
      orderBy: 'name ASC',
    );
    return result.map((map) => Competition.fromMap(map)).toList();
  }

  Future<int> getNextSeasonNumber(int councilId, String name) async {
    final db = await database;
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 1;

    final compRows = await db.rawQuery(
      'SELECT id FROM competitions WHERE council_id = ? AND LOWER(name) = LOWER(?) LIMIT 1',
      [councilId, trimmed],
    );
    if (compRows.isEmpty) return 1;

    final compId = compRows.first['id'] as int;
    final maxResult = await db.rawQuery(
      'SELECT MAX(season_number) as max_season FROM tournament_editions WHERE competition_id = ?',
      [compId],
    );
    final maxSeason = Sqflite.firstIntValue(maxResult) ?? 0;
    return maxSeason + 1;
  }

  Future<TournamentEdition> createTournament({
    required int councilId,
    required String name,
    required int year,
    required int seasonNumber,
    String? imagePath,
  }) async {
    final db = await database;
    final trimmedName = name.trim();
    final now = DateTime.now();

    int competitionId;
    String resolvedName = trimmedName;

    final existing = await db.rawQuery(
      'SELECT id, name FROM competitions WHERE council_id = ? AND LOWER(name) = LOWER(?) LIMIT 1',
      [councilId, trimmedName],
    );

    if (existing.isNotEmpty) {
      competitionId = existing.first['id'] as int;
      resolvedName = existing.first['name'] as String;
    } else {
      competitionId = await db.insert('competitions', {
        'council_id': councilId,
        'name': trimmedName,
        'created_at': now.toIso8601String(),
      });
    }

    final editionId = await db.insert('tournament_editions', {
      'competition_id': competitionId,
      'year': year,
      'season_number': seasonNumber,
      'image_path': imagePath,
      'status': TournamentStatus.ongoing.name,
      'winner_team_id': null,
      'created_at': now.toIso8601String(),
    });

    return TournamentEdition(
      id: editionId,
      competitionId: competitionId,
      councilId: councilId,
      name: resolvedName,
      year: year,
      seasonNumber: seasonNumber,
      imagePath: imagePath,
      status: TournamentStatus.ongoing,
      createdAt: now,
    );
  }

  Future<List<TournamentEdition>> getTournamentsByCouncilAndYear(
    int councilId,
    int year,
  ) async {
    final db = await database;
    final result = await db.rawQuery(
      '''
      SELECT te.*,
             c.name AS competition_name,
             c.council_id AS council_id,
             t.name AS winner_team_name
      FROM tournament_editions te
      INNER JOIN competitions c ON te.competition_id = c.id
      LEFT JOIN teams t ON te.winner_team_id = t.id
      WHERE c.council_id = ? AND te.year = ?
      ORDER BY te.created_at DESC
    ''',
      [councilId, year],
    );

    return result.map((map) => TournamentEdition.fromJoinedMap(map)).toList();
  }

  Future<TournamentEdition?> getTournamentEditionById(int editionId) async {
    final db = await database;
    final result = await db.rawQuery(
      '''
      SELECT te.*,
             c.name AS competition_name,
             c.council_id AS council_id,
             t.name AS winner_team_name
      FROM tournament_editions te
      INNER JOIN competitions c ON te.competition_id = c.id
      LEFT JOIN teams t ON te.winner_team_id = t.id
      WHERE te.id = ?
      LIMIT 1
    ''',
      [editionId],
    );

    if (result.isEmpty) return null;
    return TournamentEdition.fromJoinedMap(result.first);
  }

  Future<int> updateTournamentEdition({
    required int editionId,
    required int seasonNumber,
    String? imagePath,
  }) async {
    final db = await database;
    return await db.update(
      'tournament_editions',
      {'season_number': seasonNumber, 'image_path': imagePath},
      where: 'id = ?',
      whereArgs: [editionId],
    );
  }

  Future<int> completeTournamentEdition({
    required int editionId,
    int? winnerTeamId,
  }) async {
    final db = await database;
    final updated = await db.update(
      'tournament_editions',
      {
        'status': TournamentStatus.completed.name,
        'winner_team_id': winnerTeamId,
      },
      where: 'id = ?',
      whereArgs: [editionId],
    );
    await AwardsEngine.generateTournamentAwardsOnDb(db, editionId);
    return updated;
  }

  Future<int> deleteTournamentEdition(int editionId) async {
    final db = await database;
    final meta = await db.rawQuery(
      '''
      SELECT DISTINCT c.council_id, m.format
      FROM matches m
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      WHERE m.edition_id = ? AND m.status IN ('completed', 'abandoned')
    ''',
      [editionId],
    );

    final deleted = await db.delete(
      'tournament_editions',
      where: 'id = ?',
      whereArgs: [editionId],
    );

    for (final row in meta) {
      final councilId = (row['council_id'] as num).toInt();
      final fmt = CricketFormat.fromString((row['format'] as String?) ?? 't20');
      await _recalculateCouncilRatingsOnDb(db, councilId, fmt);
    }
    return deleted;
  }

  // --- Participating Teams (Edition Teams) Operations ---

  Future<List<EditionTeam>> getEditionTeams(int editionId) async {
    final db = await database;
    final result = await db.rawQuery(
      '''
      SELECT t.*, et.edition_id, et.qualification_status
      FROM teams t
      INNER JOIN edition_teams et ON t.id = et.team_id
      WHERE et.edition_id = ?
      ORDER BY t.name ASC
    ''',
      [editionId],
    );

    final statsByTeam = await _computeStandingsMap(
      db,
      editionId: editionId,
      groupId: null,
    );

    final list = result.map((map) {
      final base = EditionTeam.fromJoinedMap(map);
      final s = statsByTeam[base.team.id];
      if (s == null) return base;
      return EditionTeam(
        editionId: base.editionId,
        team: base.team,
        qualificationStatus: base.qualificationStatus,
        matches: s.matches,
        won: s.won,
        lost: s.lost,
        noResult: s.noResult,
        points: s.points,
        nrr: s.nrr,
      );
    }).toList();

    list.sort((a, b) {
      final pCmp = b.points.compareTo(a.points);
      if (pCmp != 0) return pCmp;
      final nrrCmp = b.nrr.compareTo(a.nrr);
      if (nrrCmp != 0) return nrrCmp;
      final wCmp = b.won.compareTo(a.won);
      if (wCmp != 0) return wCmp;
      return a.team.name.compareTo(b.team.name);
    });

    return list;
  }

  Future<void> addTeamsToEdition(int editionId, List<int> teamIds) async {
    final db = await database;
    await db.transaction((txn) async {
      for (final teamId in teamIds) {
        await txn.insert('edition_teams', {
          'edition_id': editionId,
          'team_id': teamId,
          'qualification_status': QualificationStatus.none.name,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
    });
  }

  Future<void> removeTeamFromEdition(int editionId, int teamId) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.rawDelete(
        '''
        DELETE FROM tournament_group_teams
        WHERE team_id = ?
          AND group_id IN (
            SELECT id FROM tournament_groups WHERE edition_id = ?
          )
      ''',
        [teamId, editionId],
      );

      await txn.delete(
        'edition_teams',
        where: 'edition_id = ? AND team_id = ?',
        whereArgs: [editionId, teamId],
      );
    });
  }

  Future<int> updateEditionTeamQualification({
    required int editionId,
    required int teamId,
    required QualificationStatus status,
  }) async {
    final db = await database;
    return await db.update(
      'edition_teams',
      {'qualification_status': status.name},
      where: 'edition_id = ? AND team_id = ?',
      whereArgs: [editionId, teamId],
    );
  }

  // --- Tournament Groups Operations ---

  Future<int> createTournamentGroup(int editionId, String name) async {
    final db = await database;
    final countResult = await db.rawQuery(
      'SELECT COUNT(*) as cnt FROM tournament_groups WHERE edition_id = ?',
      [editionId],
    );
    final order = Sqflite.firstIntValue(countResult) ?? 0;

    return await db.insert('tournament_groups', {
      'edition_id': editionId,
      'name': name.trim(),
      'display_order': order,
    });
  }

  Future<int> deleteTournamentGroup(int groupId) async {
    final db = await database;
    return await db.delete(
      'tournament_groups',
      where: 'id = ?',
      whereArgs: [groupId],
    );
  }

  Future<List<TournamentGroup>> getTournamentGroupsWithTeams(
    int editionId,
  ) async {
    final db = await database;
    final groupRows = await db.query(
      'tournament_groups',
      where: 'edition_id = ?',
      whereArgs: [editionId],
      orderBy: 'display_order ASC, id ASC',
    );

    final groups = <TournamentGroup>[];
    for (final row in groupRows) {
      final groupId = row['id'] as int;
      final teamRows = await db.rawQuery(
        '''
        SELECT t.*, tgt.group_id, tgt.qualification_status
        FROM teams t
        INNER JOIN tournament_group_teams tgt ON t.id = tgt.team_id
        WHERE tgt.group_id = ?
        ORDER BY t.name ASC
      ''',
        [groupId],
      );

      final statsByTeam = await _computeStandingsMap(
        db,
        editionId: editionId,
        groupId: groupId,
      );

      final groupTeams = teamRows.map((m) {
        final base = GroupTeamStanding.fromJoinedMap(m);
        final s = statsByTeam[base.team.id];
        if (s == null) return base;
        return GroupTeamStanding(
          groupId: base.groupId,
          team: base.team,
          qualificationStatus: base.qualificationStatus,
          matches: s.matches,
          won: s.won,
          lost: s.lost,
          noResult: s.noResult,
          points: s.points,
          nrr: s.nrr,
        );
      }).toList();

      groupTeams.sort((a, b) {
        final pCmp = b.points.compareTo(a.points);
        if (pCmp != 0) return pCmp;
        final nrrCmp = b.nrr.compareTo(a.nrr);
        if (nrrCmp != 0) return nrrCmp;
        final wCmp = b.won.compareTo(a.won);
        if (wCmp != 0) return wCmp;
        return a.team.name.compareTo(b.team.name);
      });

      groups.add(TournamentGroup.fromMap(row, teams: groupTeams));
    }
    return groups;
  }

  Future<void> addTeamsToGroup(int groupId, List<int> teamIds) async {
    final db = await database;
    await db.transaction((txn) async {
      for (final teamId in teamIds) {
        await txn.insert('tournament_group_teams', {
          'group_id': groupId,
          'team_id': teamId,
          'qualification_status': QualificationStatus.none.name,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
    });
  }

  Future<int> removeTeamFromGroup(int groupId, int teamId) async {
    final db = await database;
    return await db.delete(
      'tournament_group_teams',
      where: 'group_id = ? AND team_id = ?',
      whereArgs: [groupId, teamId],
    );
  }

  Future<int> updateGroupTeamQualification({
    required int groupId,
    required int teamId,
    required QualificationStatus status,
  }) async {
    final db = await database;
    return await db.update(
      'tournament_group_teams',
      {'qualification_status': status.name},
      where: 'group_id = ? AND team_id = ?',
      whereArgs: [groupId, teamId],
    );
  }

  // --- Match Setup, Fixtures & Squads Operations ---

  Future<int> saveMatchWithSquads({
    int? existingMatchId,
    required int editionId,
    int? groupId,
    required bool countsForPoints,
    required MatchStage matchStage,
    required String matchTitle,
    required CricketFormat format,
    int? oversLimit,
    required int year,
    required int teamAId,
    required int teamBId,
    int? tossWinnerId,
    TossDecision? tossDecision,
    required MatchStatus status,
    required List<TeamPlayer> teamARoster,
    required SelectedMatchSquad teamASquad,
    required List<TeamPlayer> teamBRoster,
    required SelectedMatchSquad teamBSquad,
  }) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();

    return await db.transaction((txn) async {
      int matchId;
      if (existingMatchId != null) {
        matchId = existingMatchId;
        await txn.update(
          'matches',
          {
            'group_id': groupId,
            'counts_for_points': countsForPoints ? 1 : 0,
            'match_stage': matchStage.name,
            'match_title': matchTitle,
            'format': format.name,
            'overs_limit': oversLimit,
            'team_a_id': teamAId,
            'team_b_id': teamBId,
            'toss_winner_id': tossWinnerId,
            'toss_decision': tossDecision?.name,
            'status': status.name,
          },
          where: 'id = ?',
          whereArgs: [matchId],
        );

        await txn.delete(
          'match_squads',
          where: 'match_id = ?',
          whereArgs: [matchId],
        );
      } else {
        matchId = await txn.insert('matches', {
          'edition_id': editionId,
          'group_id': groupId,
          'counts_for_points': countsForPoints ? 1 : 0,
          'match_stage': matchStage.name,
          'match_title': matchTitle,
          'format': format.name,
          'overs_limit': oversLimit,
          'year': year,
          'team_a_id': teamAId,
          'team_b_id': teamBId,
          'toss_winner_id': tossWinnerId,
          'toss_decision': tossDecision?.name,
          'status': status.name,
          'created_at': now,
        });
      }

      Future<void> insertTeamSquad(
        int teamId,
        List<TeamPlayer> roster,
        SelectedMatchSquad selection,
      ) async {
        for (final tp in roster) {
          final pid = tp.player.id;
          if (pid == null) continue;
          final isXI = selection.playingXiIds.contains(pid);
          await txn.insert('match_squads', {
            'match_id': matchId,
            'team_id': teamId,
            'player_id': pid,
            'is_playing_xi': isXI ? 1 : 0,
            'is_captain': (isXI && selection.captainId == pid) ? 1 : 0,
            'is_vice_captain': (isXI && selection.viceCaptainId == pid) ? 1 : 0,
            'is_wk': (isXI && selection.wkId == pid) ? 1 : 0,
          });
        }
      }

      await insertTeamSquad(teamAId, teamARoster, teamASquad);
      await insertTeamSquad(teamBId, teamBRoster, teamBSquad);

      return matchId;
    });
  }

  Future<SelectedMatchSquad> getSavedMatchSquad(int matchId, int teamId) async {
    final db = await database;
    final rows = await db.query(
      'match_squads',
      where: 'match_id = ? AND team_id = ?',
      whereArgs: [matchId, teamId],
    );

    final xiIds = <int>{};
    int? captainId;
    int? vcId;
    int? wkId;

    for (final row in rows) {
      final pid = row['player_id'] as int;
      final isXI = (row['is_playing_xi'] as int? ?? 0) == 1;
      if (isXI) {
        xiIds.add(pid);
        if ((row['is_captain'] as int? ?? 0) == 1) captainId = pid;
        if ((row['is_vice_captain'] as int? ?? 0) == 1) vcId = pid;
        if ((row['is_wk'] as int? ?? 0) == 1) wkId = pid;
      }
    }

    return SelectedMatchSquad(
      playingXiIds: xiIds,
      captainId: captainId,
      viceCaptainId: vcId,
      wkId: wkId,
    );
  }

  /// Batched single-pass query (zero N+1 queries per match).
  Future<List<CricketMatch>> getMatchesByEdition(int editionId) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT m.*,
             ta.name AS team_a_name,
             ta.short_name AS team_a_short,
             ta.logo_path AS team_a_logo,
             tb.name AS team_b_name,
             tb.short_name AS team_b_short,
             tb.logo_path AS team_b_logo,
             tw.name AS winner_team_name
      FROM matches m
      INNER JOIN teams ta ON m.team_a_id = ta.id
      INNER JOIN teams tb ON m.team_b_id = tb.id
      LEFT JOIN teams tw ON m.winner_team_id = tw.id
      WHERE m.edition_id = ?
      ORDER BY
        CASE m.status
          WHEN 'ongoing' THEN 0
          WHEN 'scheduled' THEN 1
          ELSE 2
        END,
        m.created_at DESC
    ''',
      [editionId],
    );

    if (rows.isEmpty) return [];

    // Fetch all main-match innings for this edition in ONE batched query
    final allInningsRows = await db.rawQuery(
      '''
      SELECT mi.match_id, mi.batting_team_id, mi.runs, mi.wickets, mi.balls_bowled
      FROM match_innings mi
      INNER JOIN matches m ON mi.match_id = m.id
      WHERE m.edition_id = ? AND mi.is_super_over = 0
      ORDER BY mi.match_id ASC, mi.innings_number ASC
    ''',
      [editionId],
    );

    final Map<int, DbRowList> inningsByMatch = {};
    for (final ir in allInningsRows) {
      final mid = (ir['match_id'] as num).toInt();
      inningsByMatch.putIfAbsent(mid, () => <DbRow>[]).add(ir);
    }

    final matches = <CricketMatch>[];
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
        final wickets = (inn['wickets'] as num?)?.toInt() ?? 0;
        final balls = (inn['balls_bowled'] as num?)?.toInt() ?? 0;
        final formatted =
            '$runs-$wickets (${CricketMatch.formatBallsAsOvers(balls)})';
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
          final liveInnings = decoded['innings'] as List<dynamic>? ?? [];
          for (final item in liveInnings) {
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

      matches.add(
        CricketMatch.fromJoinedMap(row, teamAScore: scoreA, teamBScore: scoreB),
      );
    }
    return matches;
  }

  Future<List<CricketMatch>> getScheduledMatchesByTeam(int teamId) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT m.*,
             ta.name AS team_a_name,
             ta.short_name AS team_a_short,
             ta.logo_path AS team_a_logo,
             tb.name AS team_b_name,
             tb.short_name AS team_b_short,
             tb.logo_path AS team_b_logo,
             tw.name AS winner_team_name
      FROM matches m
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN teams ta ON m.team_a_id = ta.id
      INNER JOIN teams tb ON m.team_b_id = tb.id
      LEFT JOIN teams tw ON m.winner_team_id = tw.id
      WHERE (m.team_a_id = ? OR m.team_b_id = ?)
        AND m.status = 'scheduled'
        AND te.status = 'ongoing'
      ORDER BY m.created_at DESC
    ''',
      [teamId, teamId],
    );

    return rows.map((row) => CricketMatch.fromJoinedMap(row)).toList();
  }

  Future<int> countOngoingMatchesInEdition(int editionId) async {
    final db = await database;
    final result = await db.rawQuery(
      "SELECT COUNT(*) as cnt FROM matches WHERE edition_id = ? AND status = 'ongoing'",
      [editionId],
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  Future<int> deleteMatch(int matchId) async {
    final db = await database;
    final meta = await db.rawQuery(
      '''
      SELECT c.council_id, m.format, m.status
      FROM matches m
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      WHERE m.id = ?
      LIMIT 1
    ''',
      [matchId],
    );

    final deleted = await db.delete(
      'matches',
      where: 'id = ?',
      whereArgs: [matchId],
    );

    if (meta.isNotEmpty) {
      final status = meta.first['status'] as String?;
      if (status == 'completed' || status == 'abandoned') {
        final councilId = (meta.first['council_id'] as num).toInt();
        final fmt = CricketFormat.fromString(
          (meta.first['format'] as String?) ?? 't20',
        );
        await _recalculateCouncilRatingsOnDb(db, councilId, fmt);
      }
    }
    return deleted;
  }

  // --- Live Match Resume, Playing XI & Finalization Operations ---

  Future<CricketMatch?> getMatchById(int matchId) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT m.*,
             ta.name AS team_a_name,
             ta.short_name AS team_a_short,
             ta.logo_path AS team_a_logo,
             tb.name AS team_b_name,
             tb.short_name AS team_b_short,
             tb.logo_path AS team_b_logo,
             tw.name AS winner_team_name
      FROM matches m
      INNER JOIN teams ta ON m.team_a_id = ta.id
      INNER JOIN teams tb ON m.team_b_id = tb.id
      LEFT JOIN teams tw ON m.winner_team_id = tw.id
      WHERE m.id = ?
      LIMIT 1
    ''',
      [matchId],
    );
    if (rows.isEmpty) return null;
    return CricketMatch.fromJoinedMap(rows.first);
  }

  Future<List<TeamPlayer>> getMatchPlayingXI(int matchId, int teamId) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT p.*, ms.team_id, ms.is_captain, ms.is_vice_captain, ms.is_wk
      FROM players p
      INNER JOIN match_squads ms ON p.id = ms.player_id
      WHERE ms.match_id = ? AND ms.team_id = ? AND ms.is_playing_xi = 1
      ORDER BY p.name ASC
    ''',
      [matchId, teamId],
    );
    return rows.map((m) => TeamPlayer.fromJoinedMap(m)).toList();
  }

  Future<void> saveMatchLiveState(int matchId, String liveStateJson) async {
    final db = await database;
    await db.update(
      'matches',
      {'live_state_json': liveStateJson},
      where: 'id = ?',
      whereArgs: [matchId],
    );
  }

  Future<String?> getMatchLiveState(int matchId) async {
    final db = await database;
    final rows = await db.query(
      'matches',
      columns: ['live_state_json'],
      where: 'id = ?',
      whereArgs: [matchId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['live_state_json'] as String?;
  }

  /// Commits match status, innings totals, official player stats, and O(1) incremental
  /// ICC ratings atomically when a match finishes (`completed` or `abandoned`).
  Future<void> finalizeMatch({
    required int matchId,
    required MatchStatus status,
    required String resultType,
    int? winnerTeamId,
    int? potmPlayerId,
    required String resultSummary,
    required String liveStateJson,
    required List<DbRow> inningsRows,
    required List<DbRow> playerStatRows,
  }) async {
    final db = await database;
    final completedAt = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      await txn.update(
        'matches',
        {
          'status': status.name,
          'result_type': resultType,
          'winner_team_id': winnerTeamId,
          'potm_player_id': potmPlayerId,
          'result_summary': resultSummary,
          'live_state_json': liveStateJson,
          'completed_at': completedAt,
        },
        where: 'id = ?',
        whereArgs: [matchId],
      );

      await txn.delete(
        'match_innings',
        where: 'match_id = ?',
        whereArgs: [matchId],
      );
      for (final row in inningsRows) {
        await txn.insert('match_innings', row);
      }

      await txn.delete(
        'match_player_stats',
        where: 'match_id = ?',
        whereArgs: [matchId],
      );
      for (final row in playerStatRows) {
        await txn.insert('match_player_stats', row);
      }
    });

    await recalculateRatingsForMatch(matchId);
  }

  /// Batched standings & exact ICC NRR computation (zero N+1 queries).
  Future<StandingMap> _computeStandingsMap(
    Database db, {
    required int editionId,
    int? groupId,
  }) async {
    final whereClause = groupId != null
        ? "m.edition_id = ? AND m.group_id = ? AND m.counts_for_points = 1 AND m.status IN ('completed', 'abandoned')"
        : "m.edition_id = ? AND m.counts_for_points = 1 AND m.status IN ('completed', 'abandoned')";
    final whereArgs = groupId != null ? [editionId, groupId] : [editionId];

    final matchRows = await db.rawQuery('''
      SELECT m.id, m.team_a_id, m.team_b_id, m.overs_limit,
             m.status, m.result_type, m.winner_team_id
      FROM matches m
      WHERE $whereClause
    ''', whereArgs);

    if (matchRows.isEmpty) return {};

    final allInnings = await db.rawQuery('''
      SELECT mi.match_id, mi.batting_team_id, mi.bowling_team_id,
             mi.runs, mi.balls_bowled, mi.is_all_out
      FROM match_innings mi
      INNER JOIN matches m ON mi.match_id = m.id
      WHERE $whereClause AND mi.is_super_over = 0
    ''', whereArgs);

    final Map<int, DbRowList> inningsByMatch = {};
    for (final ir in allInnings) {
      final mid = (ir['match_id'] as num).toInt();
      inningsByMatch.putIfAbsent(mid, () => <DbRow>[]).add(ir);
    }

    final StandingMap acc = {};
    _TeamStandingAcc getTeam(int teamId) =>
        acc.putIfAbsent(teamId, () => _TeamStandingAcc());

    for (final m in matchRows) {
      final matchId = (m['id'] as num).toInt();
      final teamAId = (m['team_a_id'] as num).toInt();
      final teamBId = (m['team_b_id'] as num).toInt();
      final oversLimit = (m['overs_limit'] as num?)?.toInt();
      final status = (m['status'] as String?) ?? '';
      final resultType = m['result_type'] as String?;
      final winnerId = (m['winner_team_id'] as num?)?.toInt();

      final a = getTeam(teamAId);
      final b = getTeam(teamBId);
      a.matches++;
      b.matches++;

      if (status == 'abandoned' || resultType == 'no_result') {
        a.noResult++;
        b.noResult++;
        a.points += 1;
        b.points += 1;
        continue;
      }

      if (winnerId == null || resultType == 'tie') {
        a.noResult++;
        b.noResult++;
        a.points += 1;
        b.points += 1;
      } else if (winnerId == teamAId) {
        a.won++;
        a.points += 2;
        b.lost++;
      } else if (winnerId == teamBId) {
        b.won++;
        b.points += 2;
        a.lost++;
      }

      final inningsRows = inningsByMatch[matchId] ?? const [];
      for (final inn in inningsRows) {
        final batId = (inn['batting_team_id'] as num).toInt();
        final bowlId = (inn['bowling_team_id'] as num).toInt();
        final runs = (inn['runs'] as num?)?.toInt() ?? 0;
        final balls = (inn['balls_bowled'] as num?)?.toInt() ?? 0;
        final isAllOut = ((inn['is_all_out'] as num?)?.toInt() ?? 0) == 1;

        final effectiveBalls = (isAllOut && oversLimit != null)
            ? oversLimit * 6
            : balls;

        final batAcc = getTeam(batId);
        final bowlAcc = getTeam(bowlId);

        batAcc.runsFor += runs;
        batAcc.ballsFor += effectiveBalls;
        bowlAcc.runsAgainst += runs;
        bowlAcc.ballsAgainst += effectiveBalls;
      }
    }

    return acc;
  }

  /// Tournament HOME tab live highlights (strictly finalized matches only).
  Future<TournamentHighlights> getTournamentHomeHighlights(
    int editionId,
  ) async {
    final db = await database;

    final topRunsRows = await db.rawQuery(
      '''
      SELECT p.name AS player_name,
             t.name AS team_name,
             SUM(mps.runs_scored) AS total_runs
      FROM match_player_stats mps
      INNER JOIN matches m ON mps.match_id = m.id
      INNER JOIN players p ON mps.player_id = p.id
      INNER JOIN teams t ON mps.team_id = t.id
      WHERE m.edition_id = ?
        AND m.status IN ('completed', 'abandoned')
      GROUP BY mps.player_id, mps.team_id
      HAVING SUM(mps.runs_scored) > 0
      ORDER BY SUM(mps.runs_scored) DESC, SUM(mps.balls_faced) ASC
      LIMIT 1
    ''',
      [editionId],
    );

    final topWktsRows = await db.rawQuery(
      '''
      SELECT p.name AS player_name,
             t.name AS team_name,
             SUM(mps.wickets_taken) AS total_wickets
      FROM match_player_stats mps
      INNER JOIN matches m ON mps.match_id = m.id
      INNER JOIN players p ON mps.player_id = p.id
      INNER JOIN teams t ON mps.team_id = t.id
      WHERE m.edition_id = ?
        AND m.status IN ('completed', 'abandoned')
      GROUP BY mps.player_id, mps.team_id
      HAVING SUM(mps.wickets_taken) > 0
      ORDER BY SUM(mps.wickets_taken) DESC, SUM(mps.runs_conceded) ASC
      LIMIT 1
    ''',
      [editionId],
    );

    final boundaryRows = await db.rawQuery(
      '''
      SELECT COALESCE(SUM(mps.sixes), 0) AS total_sixes,
             COALESCE(SUM(mps.fours), 0) AS total_fours
      FROM match_player_stats mps
      INNER JOIN matches m ON mps.match_id = m.id
      WHERE m.edition_id = ?
        AND m.status IN ('completed', 'abandoned')
    ''',
      [editionId],
    );

    final bRow = boundaryRows.isNotEmpty ? boundaryRows.first : null;
    final rRow = topRunsRows.isNotEmpty ? topRunsRows.first : null;
    final wRow = topWktsRows.isNotEmpty ? topWktsRows.first : null;

    return TournamentHighlights(
      topRunsPlayerName: rRow?['player_name'] as String?,
      topRunsTeamName: rRow?['team_name'] as String?,
      topRuns: (rRow?['total_runs'] as num?)?.toInt() ?? 0,
      topWicketsPlayerName: wRow?['player_name'] as String?,
      topWicketsTeamName: wRow?['team_name'] as String?,
      topWickets: (wRow?['total_wickets'] as num?)?.toInt() ?? 0,
      totalSixes: (bRow?['total_sixes'] as num?)?.toInt() ?? 0,
      totalFours: (bRow?['total_fours'] as num?)?.toInt() ?? 0,
    );
  }

  // --- O(1) Incremental ICC Ratings Update & Full Replay Fallback ---

  Future<void> recalculateRatingsForMatch(int matchId) async {
    final db = await database;
    final matchRows = await db.rawQuery(
      '''
      SELECT m.id, m.team_a_id, m.team_b_id, m.status,
             m.result_type, m.winner_team_id, m.match_stage,
             m.format, c.council_id
      FROM matches m
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      WHERE m.id = ?
      LIMIT 1
    ''',
      [matchId],
    );
    if (matchRows.isEmpty) return;

    final m = matchRows.first;
    final councilId = (m['council_id'] as num).toInt();
    final format = CricketFormat.fromString((m['format'] as String?) ?? 't20');
    final teamAId = (m['team_a_id'] as num).toInt();
    final teamBId = (m['team_b_id'] as num).toInt();

    final playerRows = await db.query(
      'match_player_stats',
      where: 'match_id = ?',
      whereArgs: [matchId],
    );

    final inningsRows = await db.query(
      'match_innings',
      where: 'match_id = ? AND is_super_over = 0',
      whereArgs: [matchId],
      orderBy: 'innings_number ASC',
    );

    final Set<int> playedIds = {
      for (final r in playerRows) (r['player_id'] as num).toInt(),
    };

    // Find previously-active players for Team A / Team B in this council+format for 1.5% decay
    final knownRows = await db.rawQuery(
      '''
      SELECT DISTINCT mps.player_id
      FROM match_player_stats mps
      INNER JOIN matches m2 ON mps.match_id = m2.id
      INNER JOIN tournament_editions te ON m2.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      WHERE c.council_id = ?
        AND m2.format = ?
        AND mps.team_id IN (?, ?)
        AND m2.status IN ('completed', 'abandoned')
        AND m2.id != ?
    ''',
      [councilId, format.name, teamAId, teamBId, matchId],
    );

    final Set<int> inactiveIds = {
      for (final r in knownRows) (r['player_id'] as num).toInt(),
    }..removeAll(playedIds);

    // Load only the relevant existing council_ratings rows (chunk-safe)
    final Map<String, CouncilRatingRecord> existingMap = {};

    final teamRatingRows = await db.query(
      'council_ratings',
      where: "council_id = ? AND format = ? AND category = 'team' AND entity_id IN (?, ?)",
      whereArgs: [councilId, format.name, teamAId, teamBId],
    );
    for (final row in teamRatingRows) {
      final rec = CouncilRatingRecord.fromDbRow(row);
      existingMap[rec.lookupKey] = rec;
    }

    final allPlayerIds = <int>{...playedIds, ...inactiveIds}.toList();
    const chunkSize = 400;
    for (int i = 0; i < allPlayerIds.length; i += chunkSize) {
      final end = (i + chunkSize < allPlayerIds.length)
          ? i + chunkSize
          : allPlayerIds.length;
      final chunk = allPlayerIds.sublist(i, end);
      final placeholders = List.filled(chunk.length, '?').join(',');
      final pRatingRows = await db.rawQuery(
        '''
        SELECT *
        FROM council_ratings
        WHERE council_id = ?
          AND format = ?
          AND category IN ('batting', 'bowling', 'all_rounder')
          AND entity_id IN ($placeholders)
      ''',
        [councilId, format.name, ...chunk],
      );
      for (final row in pRatingRows) {
        final rec = CouncilRatingRecord.fromDbRow(row);
        existingMap[rec.lookupKey] = rec;
      }
    }

    final updatedRecords = RatingEngine.applyIncrementalMatchUpdate(
      councilId: councilId,
      format: format,
      matchRow: m,
      matchPlayerRows: playerRows,
      matchInningsRows: inningsRows,
      existingRatings: existingMap,
      inactivePlayerIds: inactiveIds,
    );

    if (updatedRecords.isEmpty) return;

    final now = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      for (final rec in updatedRecords) {
        await txn.insert(
          'council_ratings',
          rec.toDbRow(now),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  /// Full replay fallback — invoked only when deleting a finalized match or tournament.
  Future<void> _recalculateCouncilRatingsOnDb(
    Database db,
    int councilId,
    CricketFormat format,
  ) async {
    final matchRows = await db.rawQuery(
      '''
      SELECT m.id, m.team_a_id, m.team_b_id, m.status,
             m.result_type, m.winner_team_id, m.match_stage
      FROM matches m
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      WHERE c.council_id = ?
        AND m.format = ?
        AND m.status IN ('completed', 'abandoned')
      ORDER BY COALESCE(m.completed_at, m.created_at) ASC, m.id ASC
    ''',
      [councilId, format.name],
    );

    final Map<int, DbRowList> statsByMatch = {};
    final Map<int, DbRowList> inningsByMatch = {};

    if (matchRows.isNotEmpty) {
      final statRows = await db.rawQuery(
        '''
        SELECT mps.*
        FROM match_player_stats mps
        INNER JOIN matches m ON mps.match_id = m.id
        INNER JOIN tournament_editions te ON m.edition_id = te.id
        INNER JOIN competitions c ON te.competition_id = c.id
        WHERE c.council_id = ?
          AND m.format = ?
          AND m.status IN ('completed', 'abandoned')
      ''',
        [councilId, format.name],
      );
      for (final sr in statRows) {
        final mid = (sr['match_id'] as num).toInt();
        statsByMatch.putIfAbsent(mid, () => <DbRow>[]).add(sr);
      }

      final innRows = await db.rawQuery(
        '''
        SELECT mi.*
        FROM match_innings mi
        INNER JOIN matches m ON mi.match_id = m.id
        INNER JOIN tournament_editions te ON m.edition_id = te.id
        INNER JOIN competitions c ON te.competition_id = c.id
        WHERE c.council_id = ?
          AND m.format = ?
          AND m.status IN ('completed', 'abandoned')
          AND mi.is_super_over = 0
        ORDER BY mi.innings_number ASC
      ''',
        [councilId, format.name],
      );
      for (final ir in innRows) {
        final mid = (ir['match_id'] as num).toInt();
        inningsByMatch.putIfAbsent(mid, () => <DbRow>[]).add(ir);
      }
    }

    final records = RatingEngine.computeCouncilRatings(
      councilId: councilId,
      format: format,
      chronologicalMatches: matchRows,
      statsByMatchId: statsByMatch,
      inningsByMatchId: inningsByMatch,
    );

    final now = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      await txn.delete(
        'council_ratings',
        where: 'council_id = ? AND format = ?',
        whereArgs: [councilId, format.name],
      );
      for (final rec in records) {
        await txn.insert('council_ratings', rec.toDbRow(now));
      }
    });
  }

  // --- Frozen Awards & Hall of Fame Operations ---

  /// Freezes format-separated Annual Awards for every active council in [closingYear],
  /// then advances the global app calendar to [closingYear + 1].
  Future<List<AwardRecord>> endYearWithAwards(int closingYear) async {
    final db = await database;
    final activeCouncils = await db.rawQuery(
      '''
      SELECT DISTINCT c.council_id
      FROM matches m
      INNER JOIN tournament_editions te ON m.edition_id = te.id
      INNER JOIN competitions c ON te.competition_id = c.id
      WHERE m.year = ?
        AND m.status IN ('completed', 'abandoned')
    ''',
      [closingYear],
    );

    final allFrozen = <AwardRecord>[];
    for (final row in activeCouncils) {
      final cid = (row['council_id'] as num).toInt();
      final councilAwards =
          await AwardsEngine.generateAnnualAwardsForCouncilYearOnDb(
            db,
            cid,
            closingYear,
          );
      allFrozen.addAll(councilAwards);
    }

    await advanceYear();
    return allFrozen;
  }

  Future<List<AwardRecord>> getAwardsByCouncil(int councilId) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT a.*, c.name AS council_name
      FROM awards a
      INNER JOIN councils c ON a.council_id = c.id
      WHERE a.council_id = ?
      ORDER BY a.year DESC,
               CASE a.scope WHEN 'annual' THEN 0 ELSE 1 END,
               a.prestige_rank ASC,
               a.id ASC
    ''',
      [councilId],
    );
    return rows.map((m) => AwardRecord.fromMap(m)).toList();
  }

  Future<List<AwardRecord>> getAwardsByEdition(int editionId) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT a.*, c.name AS council_name
      FROM awards a
      INNER JOIN councils c ON a.council_id = c.id
      WHERE a.edition_id = ?
      ORDER BY a.prestige_rank ASC, a.id ASC
    ''',
      [editionId],
    );
    return rows.map((m) => AwardRecord.fromMap(m)).toList();
  }

  Future<List<AwardRecord>> getAwardsByPlayer(int playerId) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT a.*, c.name AS council_name
      FROM awards a
      INNER JOIN councils c ON a.council_id = c.id
      WHERE a.recipient_type = 'player' AND a.recipient_id = ?
      ORDER BY a.year DESC, a.prestige_rank ASC, a.id DESC
    ''',
      [playerId],
    );
    return rows.map((m) => AwardRecord.fromMap(m)).toList();
  }

  Future<Team?> getTeamById(int teamId) async {
    final db = await database;
    final rows = await db.query(
      'teams',
      where: 'id = ?',
      whereArgs: [teamId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Team.fromMap(rows.first);
  }
}

typedef StandingMap = Map<int, _TeamStandingAcc>;

class _TeamStandingAcc {
  int matches = 0;
  int won = 0;
  int lost = 0;
  int noResult = 0;
  int points = 0;
  int runsFor = 0;
  int ballsFor = 0;
  int runsAgainst = 0;
  int ballsAgainst = 0;

  double get nrr {
    final rpoFor = ballsFor == 0 ? 0.0 : (runsFor * 6.0) / ballsFor;
    final rpoAgainst = ballsAgainst == 0
        ? 0.0
        : (runsAgainst * 6.0) / ballsAgainst;
    return rpoFor - rpoAgainst;
  }
}
