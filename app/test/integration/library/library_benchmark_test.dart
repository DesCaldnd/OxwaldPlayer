import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/library_repository.dart';
import 'package:oxwald_app/integration/library/db_library_repository.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';

import 'db_library_repository_test.dart' show openDb, t;

/// 20 000-track benchmark (host, `flutter test` JIT, in-memory DB). Stats and
/// analysis updates re-emit a sorted list (limits are generous: CI load); a `track`
/// table write re-reads all rows (looser bound). Timings are printed.
void main() {
  const n = 20000;
  late OxwaldDatabase db;
  late DbLibraryRepository repo;
  late List<int> ids;

  String word(Random r) {
    const ru = 'абвгдеёжзийклмнопрстуфхцчшщъыьэюя';
    const en = 'abcdefghijklmnopqrstuvwxyz';
    final alphabet = r.nextBool() ? ru : en;
    final len = 3 + r.nextInt(8);
    final s = String.fromCharCodes([for (var i = 0; i < len; i++) alphabet.codeUnitAt(r.nextInt(alphabet.length))]);
    return r.nextInt(4) == 0 ? s.toUpperCase() : s;
  }

  setUpAll(() async {
    db = openDb();
    repo = DbLibraryRepository(db);
    final r = Random(42);
    final artists = [for (var i = 0; i < 800; i++) word(r)];
    final sw = Stopwatch()..start();
    ids = await db.tracksDao.upsertAll([
      for (var i = 0; i < n; i++)
        t(
          '/storage/emulated/0/Music/$i.mp3',
          title: '${word(r)} ${word(r)}',
          artist: artists[r.nextInt(artists.length)],
          album: word(r),
          durationMs: 60000 + r.nextInt(300000),
          addedAt: r.nextInt(1 << 30),
          trackNo: r.nextInt(20),
        ),
    ]);
    debugPrint('benchmark: inserted $n tracks in ${sw.elapsedMilliseconds} ms');
  });
  tearDownAll(() => db.close());

  Future<int> firstEmissionMs(TrackQuery q) async {
    final sw = Stopwatch()..start();
    final list = await repo.watchTracks(q).first;
    expect(list, hasLength(n));
    return sw.elapsedMilliseconds;
  }

  /// Median time from a write ([write] with the round number) to the
  /// re-emitted, sorted list.
  Future<int> reEmissionMs(TrackQuery q, Future<void> Function(int i) write) async {
    final times = <int>[];
    final sw = Stopwatch();
    final done = StreamController<void>.broadcast();
    final sub = repo.watchTracks(q).listen((_) {
      times.add(sw.elapsedMilliseconds);
      done.add(null);
    });
    await done.stream.first; // initial
    for (var i = 0; i < 7; i++) {
      final next = done.stream.first;
      sw
        ..reset()
        ..start();
      await write(i);
      await next;
    }
    await sub.cancel();
    final rest = times.sublist(1)..sort();
    expect(rest, hasLength(7));
    return rest[rest.length ~/ 2];
  }

  // Every round really changes the rating: equal results are (deliberately) not re-emitted.
  var rounds = 0;
  Future<void> rate(int i) => repo.setRating(ids[i], (rounds++).isEven ? Rating.like : Rating.dislike);
  // Toggles the kind of one track back and forth: a `track` table write.
  Future<void> touchTrack(int i) => db.tracksDao.setKindManual([ids[0]], TrackKind.music);

  for (final (name, query) in [
    ('title', const TrackQuery()),
    ('artist', const TrackQuery(sort: TrackSort.artist)),
    ('plays', const TrackQuery(sort: TrackSort.plays, descending: true)),
  ]) {
    test('sorted by $name', () async {
      final cold = await firstEmissionMs(query);
      final rating = await reEmissionMs(query, rate);
      final tracks = await reEmissionMs(query, touchTrack);
      debugPrint(
        'benchmark: $name: first emission $cold ms; re-emission after rating $rating ms, '
        'after track write $tracks ms (medians of 7)',
      );
      expect(rating, lessThan(300));
      expect(tracks, lessThan(600));
    });
  }

  test('aggregations', () async {
    final sw = Stopwatch()..start();
    final artists = await repo.watchArtists().first;
    final a = sw.elapsedMilliseconds;
    sw.reset();
    final albums = await repo.watchAlbums().first;
    final b = sw.elapsedMilliseconds;
    sw.reset();
    await repo.watchCounts(TrackKind.music).first;
    final c = sw.elapsedMilliseconds;
    sw.reset();
    final search = await repo.watchTracks(const TrackQuery(search: 'ab')).first;
    debugPrint(
      'benchmark: artists(${artists.length}) $a ms, albums(${albums.length}) $b ms, counts $c ms, '
      'search(${search.length}) ${sw.elapsedMilliseconds} ms',
    );
  });
}
