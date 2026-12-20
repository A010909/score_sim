import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../models/team.dart';
import '../models/council.dart';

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
      version: 3,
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
  }

  // Runs ONLY when updating an existing database from v1 -> v2
  Future<void> _upgradeDB(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await _createTeamsTable(db);
    }
    if (oldVersion < 3) {
      await db.execute(
        "ALTER TABLE teams ADD COLUMN short_name TEXT NOT NULL DEFAULT ''",
      );
    }
  }

  // Shared helper so we don't write the same SQL twice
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

  Future<int> deleteTeam(int id) async {
    final db = await database;
    return await db.delete('teams', where: 'id = ?', whereArgs: [id]);
  }
}
