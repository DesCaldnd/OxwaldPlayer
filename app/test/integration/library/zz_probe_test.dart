import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'db_library_repository_test.dart' show openDb, t;

void main() {
  test('probe', () async {
    final db = openDb();
    final r = Random(1);
    final ids = await db.tracksDao.upsertAll([
      for (var i = 0; i < 20000; i++)
        t('/m/$i.mp3', title: 'title ${r.nextInt(99999)}', artist: 'a${r.nextInt(800)}', album: 'b${r.nextInt(3000)}'),
    ]);
    final sw = Stopwatch()..start();
    final c = StreamController<int>.broadcast();
    final sub = db.tracksDao.watchListing().listen((l) => c.add(sw.elapsedMilliseconds));
    debugPrint('initial ${await c.stream.first}');
    for (var i = 0; i < 6; i++) {
      sw.reset();
      final next = c.stream.first;
      await db.statsDao.setRating(ids[i], Rating.like);
      final w = sw.elapsedMilliseconds;
      debugPrint('write $w emit ${await next}');
    }
    for (var i = 0; i < 3; i++) {
      sw.reset();
      final rows = await db.tracksDao.watchListing().first;
      debugPrint('fresh ${sw.elapsedMilliseconds} ${rows.length}');
    }
    await sub.cancel();
    await db.close();
  });
}
