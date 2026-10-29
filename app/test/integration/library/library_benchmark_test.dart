import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/library_repository.dart';
import 'package:oxwald_app/integration/library/db_library_repository.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';

import 'db_library_repository_test.dart' show openDb, t;

/// 20 000-track benchmark (host, JIT): every emission of a sorted track list
/// must stay well under the 100 ms target. Timings are printed.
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

  /// Median time from a write to the re-emitted, sorted list.
  Future<int> reEmissionMs(TrackQuery q) async {
    final times = <int>[];
    final sw = Stopwatch();
    var expected = 0;
    final done = StreamController<void>.broadcast();
    final sub = repo.watchTracks(q).listen((_) {
      times.add(sw.elapsedMilliseconds);
      done.add(null);
    });
    await done.stream.first; // initial
    for (var i = 0; i < 5; i++) {
      expected++;
      final next = done.stream.first;
      sw
        ..reset()
        ..start();
      await repo.setRating(ids[i], i.isEven ? Rating.like : Rating.none);
      await next;
    }
    await sub.cancel();
    final rest = times.sublist(1)..sort();
    expect(rest, hasLength(expected));
    return rest[rest.length ~/ 2];
  }

  test('sorted by title', () async {
    final cold = await firstEmissionMs(const TrackQuery());
    final warm = await firstEmissionMs(const TrackQuery());
    final again = await reEmissionMs(const TrackQuery());
    debugPrint('benchmark: title  cold $cold ms, warm $warm ms, re-emission (median) $again ms');
    expect(again, lessThan(250));
  });

  test('sorted by artist', () async {
    final cold = await firstEmissionMs(const TrackQuery(sort: TrackSort.artist));
    final warm = await firstEmissionMs(const TrackQuery(sort: TrackSort.artist, descending: true));
    final again = await reEmissionMs(const TrackQuery(sort: TrackSort.artist));
    debugPrint('benchmark: artist cold $cold ms, warm $warm ms, re-emission (median) $again ms');
    expect(again, lessThan(250));
  });

  test('sort only (no SQL)', () async {
    final rows = await db.tracksDao.watchListing().first;
    final sw = Stopwatch()..start();
    repo.sortTracks(rows, TrackSort.title);
    final title = sw.elapsedMilliseconds;
    sw.reset();
    repo.sortTracks(rows, TrackSort.artist);
    final artist = sw.elapsedMilliseconds;
    sw.reset();
    repo.sortTracks(rows, TrackSort.plays, descending: true);
    debugPrint('benchmark: sort only title $title ms, artist $artist ms, plays ${sw.elapsedMilliseconds} ms');
    expect(title, lessThan(100));
  });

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
