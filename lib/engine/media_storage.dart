import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class MediaStorage {
  static const String _mediaDirName = 'score_sim_media';
  static final Random _rng = Random();

  /// Copies a picked image from Android's temporary cache into permanent app storage.
  /// Returns the new permanent path, or [sourcePath] if already persisted.
  static Future<String?> persistPickedImage(
    String? sourcePath, {
    required String prefix,
  }) async {
    if (sourcePath == null || sourcePath.trim().isEmpty) return null;

    final sourceFile = File(sourcePath);
    if (!await sourceFile.exists()) return null;

    final appDocDir = await getApplicationDocumentsDirectory();
    final mediaDir = Directory(p.join(appDocDir.path, _mediaDirName));
    if (!await mediaDir.exists()) {
      await mediaDir.create(recursive: true);
    }

    // Already stored in permanent app media directory
    if (p.isWithin(mediaDir.path, sourcePath)) {
      return sourcePath;
    }

    final ext = p.extension(sourcePath).isNotEmpty
        ? p.extension(sourcePath).toLowerCase()
        : '.jpg';
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final salt = _rng.nextInt(9000) + 1000;
    final destPath = p.join(mediaDir.path, '${prefix}_${stamp}_$salt$ext');

    final copied = await sourceFile.copy(destPath);
    return copied.path;
  }
}
