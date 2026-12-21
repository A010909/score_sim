import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../models/council.dart';
import '../models/player.dart';
import '../models/team.dart';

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
      version: 4,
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
        created_at TEXT NOT NULL
      )
    ''');

    await _createTeamsTable(db);
    await _createPlayersTables(db);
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
      // Clear this role from everyone else on the team first
      await txn.update(
        'team_players',
        {column: 0},
        where: 'team_id = ?',
        whereArgs: [teamId],
      );

      // If it wasn't already active on this player, activate it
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
}
