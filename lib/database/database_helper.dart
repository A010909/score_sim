import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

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
      version: 1,
      onConfigure: (db) async {
        // Enables cascade deletes when we add Teams, Matches, etc.
        await db.execute('PRAGMA foreign_keys = ON');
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
        created_at TEXT NOT NULL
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
}
