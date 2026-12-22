import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../models/council.dart';
import '../models/player.dart';
import '../models/team.dart';
import '../models/tournament.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('score_sim.db');
    return _database!;
  }

  Future<Database> _initDB(String fileName) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, fileName);

    return await openDatabase(
      path,
      version: 6,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: _createDB,
      onUpgrade: _upgradeDB,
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

    await _createTeamsTable(db);
    await _createPlayersTables(db);
    await _createAppSettingsTable(db);
    await _createTournamentTables(db);
    await _createTournamentGroupTables(db);
  }

  Future<void> _upgradeDB(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await _createTeamsTable(db);
    }
    if (oldVersion < 3) {
      await db.execute(
        "ALTER TABLE teams ADD COLUMN short_name TEXT NOT NULL DEFAULT ''",
      );
    }
    if (oldVersion < 4) {
      await _createPlayersTables(db);
    }
    if (oldVersion < 5) {
      await db.execute(
        'ALTER TABLE councils ADD COLUMN founded_year INTEGER NOT NULL DEFAULT 2025',
      );
      await _createAppSettingsTable(db);
      await _createTournamentTables(db);
    }
    if (oldVersion < 6) {
      await _createTournamentGroupTables(db);
    }
  }

  Future<void> _createTeamsTable(Database db) async {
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
  }

  Future<void> _createPlayersTables(Database db) async {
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
  }

  Future<void> _createAppSettingsTable(Database db) async {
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
  }

  Future<void> _createTournamentTables(Database db) async {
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
  }

  Future<void> _createTournamentGroupTables(Database db) async {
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
    return await db.delete('teams', where: 'id = ?', whereArgs: [id]);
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

  /// Permanently deletes a player's global identity across all teams & councils.
  Future<int> deletePlayerPermanently(int playerId) async {
    final db = await database;
    return await db.delete('players', where: 'id = ?', whereArgs: [playerId]);
  }

  /// Links an existing global player to a team. Returns false if already in squad.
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

  /// Removes a player from a specific team only (keeps global player intact).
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
    required String column, // 'is_captain' | 'is_vice_captain' | 'is_wk'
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
    return await db.update(
      'tournament_editions',
      {
        'status': TournamentStatus.completed.name,
        'winner_team_id': winnerTeamId,
      },
      where: 'id = ?',
      whereArgs: [editionId],
    );
  }

  Future<int> deleteTournamentEdition(int editionId) async {
    final db = await database;
    return await db.delete(
      'tournament_editions',
      where: 'id = ?',
      whereArgs: [editionId],
    );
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

    return result.map((map) => EditionTeam.fromJoinedMap(map)).toList();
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

  /// Removes a team from the tournament and any of its groups.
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

      final groupTeams = teamRows
          .map((m) => GroupTeamStanding.fromJoinedMap(m))
          .toList();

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
}
