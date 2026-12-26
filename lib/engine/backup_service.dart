import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../database/database_helper.dart';

class BackupExportResult {
  final bool cancelled;
  final String fileName;
  final int totalBytes;
  final int mediaCount;
  final int councilsCount;
  final int matchesCount;
  final int playersCount;
  final int activeYear;

  const BackupExportResult({
    this.cancelled = false,
    this.fileName = '',
    this.totalBytes = 0,
    this.mediaCount = 0,
    this.councilsCount = 0,
    this.matchesCount = 0,
    this.playersCount = 0,
    this.activeYear = 2025,
  });

  String get sizeLabel {
    if (totalBytes < 1024) return '$totalBytes B';
    if (totalBytes < 1024 * 1024) {
      return '${(totalBytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(totalBytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }
}

class BackupRestoreResult {
  final bool cancelled;
  final int councilsCount;
  final int teamsCount;
  final int playersCount;
  final int matchesCount;
  final int awardsCount;
  final int mediaRestoredCount;
  final int activeYear;

  const BackupRestoreResult({
    this.cancelled = false,
    this.councilsCount = 0,
    this.teamsCount = 0,
    this.playersCount = 0,
    this.matchesCount = 0,
    this.awardsCount = 0,
    this.mediaRestoredCount = 0,
    this.activeYear = 2025,
  });
}

class BackupService {
  static const String _dbEntryName = 'score_sim.db';
  static const String _manifestEntryName = 'manifest.json';
  static const String _mediaDirName = 'score_sim_media';

  static const List<int> _sqliteMagicHeader = [
    0x53,
    0x51,
    0x4C,
    0x69,
    0x74,
    0x65,
    0x20,
    0x66,
    0x6F,
    0x72,
    0x6D,
    0x61,
    0x74,
    0x20,
    0x33,
    0x00,
  ];

  static bool _hasValidSqliteHeader(Uint8List bytes) {
    if (bytes.length < _sqliteMagicHeader.length) return false;
    for (int i = 0; i < _sqliteMagicHeader.length; i++) {
      if (bytes[i] != _sqliteMagicHeader[i]) return false;
    }
    return true;
  }

  /// Exports the entire Score Sim universe (SQLite DB + ball-by-ball JSON + all logos/photos/banners)
  /// into a single `.scoresim` archive via the native OS Save dialog (100% offline).
  static Future<BackupExportResult> exportFullBackup() async {
    final db = await DatabaseHelper.instance.database;

    // 1. Collect universe counts & all referenced media paths before closing DB
    final activeYear = await DatabaseHelper.instance.getCurrentYear();
    final councilCntRows = await db.rawQuery(
      'SELECT COUNT(*) AS cnt FROM councils',
    );
    final matchCntRows = await db.rawQuery(
      'SELECT COUNT(*) AS cnt FROM matches',
    );
    final playerCntRows = await db.rawQuery(
      'SELECT COUNT(*) AS cnt FROM players',
    );

    final councilsCount = (councilCntRows.first['cnt'] as num?)?.toInt() ?? 0;
    final matchesCount = (matchCntRows.first['cnt'] as num?)?.toInt() ?? 0;
    final playersCount = (playerCntRows.first['cnt'] as num?)?.toInt() ?? 0;

    final Set<String> imagePaths = {};
    Future<void> collectPaths(String table, String column) async {
      final rows = await db.rawQuery(
        'SELECT DISTINCT $column AS path FROM $table WHERE $column IS NOT NULL AND $column != ""',
      );
      for (final r in rows) {
        final raw = (r['path'] as String?)?.trim();
        if (raw != null && raw.isNotEmpty) imagePaths.add(raw);
      }
    }

    await collectPaths('councils', 'logo_path');
    await collectPaths('teams', 'logo_path');
    await collectPaths('players', 'photo_path');
    await collectPaths('tournament_editions', 'image_path');
    await collectPaths('awards', 'recipient_image');

    // 2. Close SQLite cleanly so WAL/journal flushes 100% into score_sim.db
    await DatabaseHelper.instance.closeDatabase();

    final dbFilePath = await DatabaseHelper.instance.getDatabaseFilePath();
    final dbFile = File(dbFilePath);
    if (!await dbFile.exists()) {
      throw Exception('Database file not found on device.');
    }

    final dbBytes = await dbFile.readAsBytes();
    final archive = Archive();
    archive.addFile(ArchiveFile(_dbEntryName, dbBytes.length, dbBytes));

    // 3. Embed every existing custom logo, player photo & tournament banner
    final Map<String, String> mediaMap = {};
    int mediaIdx = 1;
    for (final originalPath in imagePaths) {
      final imgFile = File(originalPath);
      if (!await imgFile.exists()) continue;
      final imgBytes = await imgFile.readAsBytes();
      final ext = p.extension(originalPath).isNotEmpty
          ? p.extension(originalPath).toLowerCase()
          : '.jpg';
      final archivePath =
          'media/img_${mediaIdx.toString().padLeft(4, '0')}$ext';
      archive.addFile(ArchiveFile(archivePath, imgBytes.length, imgBytes));
      mediaMap[originalPath] = archivePath;
      mediaIdx++;
    }

    // 4. Write manifest.json for version tracking & exact media path relinking
    final now = DateTime.now();
    final manifest = <String, dynamic>{
      'app': 'score_sim',
      'backup_format_version': 1,
      'db_version': 10,
      'exported_at': now.toIso8601String(),
      'active_year': activeYear,
      'councils_count': councilsCount,
      'matches_count': matchesCount,
      'players_count': playersCount,
      'media_map': mediaMap,
    };
    final manifestBytes = Uint8List.fromList(utf8.encode(jsonEncode(manifest)));
    archive.addFile(
      ArchiveFile(_manifestEntryName, manifestBytes.length, manifestBytes),
    );

    // 5. Encode into a single `.scoresim` ZIP file
    final zipBytes = Uint8List.fromList(ZipEncoder().encode(archive));

    // Reopen DB immediately so the app stays live
    await DatabaseHelper.instance.database;

    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_'
        '${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
    final fileName = 'score_sim_backup_$stamp.scoresim';

    final savedUri = await FilePicker.saveFile(
      dialogTitle: 'Save Score Sim Full Backup',
      fileName: fileName,
      bytes: zipBytes,
    );

    if (savedUri == null) {
      return const BackupExportResult(cancelled: true);
    }

    return BackupExportResult(
      cancelled: false,
      fileName: fileName,
      totalBytes: zipBytes.length,
      mediaCount: mediaMap.length,
      councilsCount: councilsCount,
      matchesCount: matchesCount,
      playersCount: playersCount,
      activeYear: activeYear,
    );
  }

  /// Restores a complete Score Sim universe from a single `.scoresim` backup file
  /// (with automatic rollback if the archive is invalid or interrupted).
  static Future<BackupRestoreResult> importFullBackup() async {
    final picked = await FilePicker.pickFile(
      dialogTitle: 'Select Score Sim Backup (.scoresim)',
      type: FileType.any,
    );
    if (picked == null) {
      return const BackupRestoreResult(cancelled: true);
    }

    final rawBytes = await picked.readAsBytes();
    if (rawBytes.isEmpty) {
      throw Exception('Selected backup file is empty.');
    }

    Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(rawBytes);
    } catch (_) {
      throw Exception(
        'Invalid backup file. Please select a valid .scoresim backup exported from Score Sim.',
      );
    }

    ArchiveFile? dbEntry;
    ArchiveFile? manifestEntry;
    final Map<String, ArchiveFile> mediaEntries = {};

    for (final file in archive.files) {
      if (!file.isFile) continue;
      if (file.name == _dbEntryName) {
        dbEntry = file;
      } else if (file.name == _manifestEntryName) {
        manifestEntry = file;
      } else if (file.name.startsWith('media/')) {
        mediaEntries[file.name] = file;
      }
    }

    if (dbEntry == null) {
      throw Exception(
        'Backup archive is missing score_sim.db. Please pick a valid .scoresim file.',
      );
    }

    final dbBytes = Uint8List.fromList(dbEntry.content as List<int>);
    if (!_hasValidSqliteHeader(dbBytes)) {
      throw Exception(
        'Corrupted database inside backup file (invalid SQLite header).',
      );
    }

    Map<String, String> originalToArchivePath = {};
    if (manifestEntry != null) {
      try {
        final decoded = jsonDecode(
          utf8.decode(manifestEntry.content as List<int>),
        ) as Map<String, dynamic>;
        final rawMap = decoded['media_map'] as Map<String, dynamic>? ?? {};
        for (final entry in rawMap.entries) {
          if (entry.value is String) {
            originalToArchivePath[entry.key] = entry.value as String;
          }
        }
      } catch (_) {}
    }

    // Prepare safety rollback copy of current DB before touching disk
    final dbFilePath = await DatabaseHelper.instance.getDatabaseFilePath();
    final dbFile = File(dbFilePath);
    final rollbackFile = File('$dbFilePath.rollback_tmp');

    await DatabaseHelper.instance.closeDatabase();

    if (await dbFile.exists()) {
      await dbFile.copy(rollbackFile.path);
    }

    try {
      // Remove any stale WAL/SHM/Journal files before replacing score_sim.db
      for (final suffix in ['-wal', '-shm', '-journal']) {
        final stale = File('$dbFilePath$suffix');
        if (await stale.exists()) {
          await stale.delete();
        }
      }

      // Write restored SQLite database
      await dbFile.parent.create(recursive: true);
      await dbFile.writeAsBytes(dbBytes, flush: true);

      // Extract embedded media files into permanent app documents storage
      final appDocDir = await getApplicationDocumentsDirectory();
      final mediaDir = Directory(p.join(appDocDir.path, _mediaDirName));
      if (!await mediaDir.exists()) {
        await mediaDir.create(recursive: true);
      }

      final Map<String, String> archiveToLocalPath = {};
      int mediaRestoredCount = 0;
      for (final entry in mediaEntries.entries) {
        final baseName = p.basename(entry.key);
        if (baseName.isEmpty) continue;
        final targetFile = File(p.join(mediaDir.path, baseName));
        final imgBytes = Uint8List.fromList(entry.value.content as List<int>);
        await targetFile.writeAsBytes(imgBytes, flush: true);
        archiveToLocalPath[entry.key] = targetFile.path;
        mediaRestoredCount++;
      }

      // Build oldPath -> newLocalPath map for DB relinking
      final Map<String, String> pathRemap = {};
      for (final entry in originalToArchivePath.entries) {
        final newLocal = archiveToLocalPath[entry.value];
        if (newLocal != null) {
          pathRemap[entry.key] = newLocal;
        }
      }

      // Reopen database (verifies integrity & runs onUpgrade if backup is from older DB version)
      final db = await DatabaseHelper.instance.database;

      if (pathRemap.isNotEmpty) {
        await db.transaction((txn) async {
          Future<void> relinkColumn(String table, String column) async {
            for (final pair in pathRemap.entries) {
              await txn.update(
                table,
                {column: pair.value},
                where: '$column = ?',
                whereArgs: [pair.key],
              );
            }
          }

          await relinkColumn('councils', 'logo_path');
          await relinkColumn('teams', 'logo_path');
          await relinkColumn('players', 'photo_path');
          await relinkColumn('tournament_editions', 'image_path');
          await relinkColumn('awards', 'recipient_image');
        });
      }

      // Read back restored universe summary
      final activeYear = await DatabaseHelper.instance.getCurrentYear();
      final cCnt = await db.rawQuery('SELECT COUNT(*) AS cnt FROM councils');
      final tCnt = await db.rawQuery('SELECT COUNT(*) AS cnt FROM teams');
      final pCnt = await db.rawQuery('SELECT COUNT(*) AS cnt FROM players');
      final mCnt = await db.rawQuery('SELECT COUNT(*) AS cnt FROM matches');
      final aCnt = await db.rawQuery('SELECT COUNT(*) AS cnt FROM awards');

      if (await rollbackFile.exists()) {
        await rollbackFile.delete();
      }

      return BackupRestoreResult(
        cancelled: false,
        councilsCount: (cCnt.first['cnt'] as num?)?.toInt() ?? 0,
        teamsCount: (tCnt.first['cnt'] as num?)?.toInt() ?? 0,
        playersCount: (pCnt.first['cnt'] as num?)?.toInt() ?? 0,
        matchesCount: (mCnt.first['cnt'] as num?)?.toInt() ?? 0,
        awardsCount: (aCnt.first['cnt'] as num?)?.toInt() ?? 0,
        mediaRestoredCount: mediaRestoredCount,
        activeYear: activeYear,
      );
    } catch (e) {
      // Automatic safety rollback if anything failed during restore
      await DatabaseHelper.instance.closeDatabase();
      if (await rollbackFile.exists()) {
        await rollbackFile.copy(dbFilePath);
        await rollbackFile.delete();
      }
      await DatabaseHelper.instance.database;
      rethrow;
    }
  }
}
