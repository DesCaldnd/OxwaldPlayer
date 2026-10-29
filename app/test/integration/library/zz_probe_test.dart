import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'db_library_repository_test.dart' show openDb, t;

void main() {
  test('probe', () async {
    final db = openDb();
    final r = Random(1);
    await db.tracksDao.upsertAll([for (var i = 0; i < 20000; i++) t('/m/$i.mp3', title: 'title ${r.nextInt(99999)}', artist: 'a${r.nextInt(800)}', album: 'b${r.nextInt(3000)}')]);
    for (var k = 0; k < 3; k++) {
      var sw = Stopwatch()..start();
      await db.tracksDao.watchListing().first;
      debugPrint('typed listing ${sw.elapsedMilliseconds}');
      sw = Stopwatch()..start();
      final rows = await db.customSelect('SELECT t.*, s.plays, s.rating, e.track_id IS NOT NULL AS analyzed FROM track t LEFT JOIN track_stats s ON s.track_id = t.id LEFT JOIN embedding e ON e.track_id = t.id WHERE t.missing_since IS NULL').get();
      debugPrint('custom get ${sw.elapsedMilliseconds}');
      sw = Stopwatch()..start();
      final rows2 = await db.customSelect('SELECT t.id, t.path, t.title, t.artist, t.album_artist, t.album, t.duration_ms, t.added_at FROM track t').get();
      debugPrint('custom narrow ${sw.elapsedMilliseconds} ${rows.length} ${rows2.length}');
      sw = Stopwatch()..start();
      await db.select(db.tracks).get();
      debugPrint('plain select ${sw.elapsedMilliseconds}');
    }
    await db.close();
  });
}
