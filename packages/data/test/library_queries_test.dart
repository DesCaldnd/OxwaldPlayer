import 'package:drift/drift.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  late OxwaldDatabase db;
  late TracksDao dao;
  setUp(() {
    db = openTestDb();
    dao = db.tracksDao;
  });
  tearDown(() => db.close());

  Future<void> plays(int id, int n) =>
      db.into(db.trackStats).insertOnConflictUpdate(TrackStatsCompanion(trackId: Value(id), plays: Value(n)));

  Future<void> analyze(int id) => db.embeddingsDao.put(
    EmbeddingRow(
      trackId: id,
      backbone: Uint8List(4),
      mood: Uint8List(4),
      style: Uint8List(4),
      valence: 0,
      arousal: 0,
      modelVer: 'v1',
      analyzedAt: 1,
    ),
  );

  group('watchListingTracks', () {
    test('applies every criterion', () async {
      final f = await db.foldersDao.ensurePath('/m/a');
      final ids = await dao.upsertAll([
        track('/m/a/1.mp3', title: 'Один', artist: 'Кино', album: 'Звезда', folderId: f),
        const Track(
          id: 0,
          path: '/m/a/2.mp3',
          size: 1,
          mtime: 1,
          durationMs: 1,
          title: 'Two',
          albumArtist: 'Кино',
          album: 'Звезда',
          addedAt: 1,
        ),
        track('/m/3.mp3', title: 'Три_%', artist: 'Other', kind: TrackKind.book),
        track('/m/4.mp3', title: 'Hidden', artist: 'Кино', hidden: true),
        track('/m/5.mp3', title: 'Gone'),
      ]);
      await dao.markMissing([ids[4]], 5);

      Future<List<int>> run({
        TrackKind? kind,
        bool? hidden,
        bool includeMissing = false,
        String search = '',
        int? folderId,
        String? artist,
        String? album,
      }) async => [
        for (final t
            in await dao
                .watchListingTracks(
                  kind: kind,
                  hidden: hidden,
                  includeMissing: includeMissing,
                  search: search,
                  folderId: folderId,
                  artist: artist,
                  album: album,
                )
                .first)
          t.id,
      ]..sort();

      expect([for (final t in await dao.watchListingTracks().first) t.id]..sort(), [ids[0], ids[1], ids[2]]);
      expect(await run(), [ids[0], ids[1], ids[2], ids[3]]);
      expect(await run(includeMissing: true), [ids[0], ids[1], ids[2], ids[3], ids[4]]);
      expect(await run(kind: TrackKind.book), [ids[2]]);
      expect(await run(hidden: true), [ids[3]]);
      expect(await run(hidden: false), [ids[0], ids[1], ids[2]]);
      expect(await run(folderId: f), [ids[0]]);
      expect(await run(artist: 'Кино'), [ids[0], ids[1], ids[3]]);
      expect(await run(album: 'Звезда'), [ids[0], ids[1]]);
      expect(await run(search: 'КИНО звезд'), [ids[0], ids[1]]);
      expect(await run(search: '_%'), [ids[2]]);
      expect(await run(search: '   '), [ids[0], ids[1], ids[2], ids[3]]);
    });

    test('maps every track column', () async {
      const full = Track(
        id: 0,
        path: '/m/full.flac',
        size: 1234,
        mtime: 99,
        headHash: 'abc',
        durationMs: 5000,
        title: 'Title',
        artist: 'Artist',
        albumArtist: 'AA',
        album: 'Album',
        year: 1999,
        genre: 'Rock',
        trackNo: 3,
        discNo: 2,
        format: 'flac',
        bitrate: 900,
        sampleRate: 44100,
        coverRef: 'embedded',
        kind: TrackKind.book,
        kindManual: true,
        hidden: true,
        drmProtected: true,
        addedAt: 77,
      );
      final f = await db.foldersDao.ensurePath('/m');
      final id = (await dao.upsertAll([full.copyWith(folderId: f)])).single;
      await dao.setKindManual([id], TrackKind.book);
      await dao.setHidden([id], true);
      final t = (await dao.watchListingTracks(hidden: null).first).single;
      expect(t, full.copyWith(id: id, folderId: f));
    });

    test('re-emits on track changes only', () async {
      final ids = await dao.upsertAll([track('/1'), track('/2')]);
      final seen = <int>[];
      final sub = dao.watchListingTracks().listen((l) => seen.add(l.length));
      await pumpEventQueue();
      await plays(ids[0], 1);
      await analyze(ids[1]);
      await pumpEventQueue();
      await dao.setHidden([ids[0]], true);
      await pumpEventQueue();
      await sub.cancel();
      expect(seen, [2, 1]);
    });
  });

  test('watchPlaysAndRatings lists tracks with a play or a rating; re-emits', () async {
    final ids = await dao.upsertAll([track('/1'), track('/2'), track('/3')]);
    await plays(ids[0], 4);
    await db.statsDao.setRating(ids[1], Rating.dislike);
    await db.statsDao.setRating(ids[2], Rating.none);
    final seen = <Map<int, PlaysAndRating>>[];
    final sub = db.statsDao.watchPlaysAndRatings().listen(seen.add);
    await pumpEventQueue();
    await db.statsDao.setRating(ids[0], Rating.like);
    await pumpEventQueue();
    await sub.cancel();
    expect(seen.first, {ids[0]: (plays: 4, rating: Rating.none), ids[1]: (plays: 0, rating: Rating.dislike)});
    expect(seen.last[ids[0]], (plays: 4, rating: Rating.like));
  });

  test('watchAnalyzedIds re-emits on embedding changes', () async {
    final ids = await dao.upsertAll([track('/1'), track('/2')]);
    final seen = <Set<int>>[];
    final sub = db.embeddingsDao.watchAnalyzedIds().listen(seen.add);
    await pumpEventQueue();
    await analyze(ids[1]);
    await pumpEventQueue();
    await sub.cancel();
    expect(seen, [
      <int>{},
      {ids[1]},
    ]);
  });

  test('watchArtistAggregates groups by display artist', () async {
    final ids = await dao.upsertAll([
      track('/1', artist: 'A', album: 'X'),
      track('/2', artist: 'A', album: 'Y'),
      const Track(
        id: 0,
        path: '/3',
        size: 1,
        mtime: 1,
        durationMs: 1,
        title: 't',
        albumArtist: 'A',
        album: 'Y',
        addedAt: 1,
      ),
      track('/4', artist: 'B'),
      track('/5', artist: 'B', hidden: true),
      track('/6', artist: 'C', kind: TrackKind.book),
    ]);
    await plays(ids[0], 2);
    await plays(ids[2], 5);
    final rows = await dao.watchArtistAggregates().first;
    final byName = {for (final r in rows) r.name: (r.albumCount, r.trackCount, r.plays)};
    expect(byName, {'A': (2, 3, 7), 'B': (1, 1, 0)});
    final books = await dao.watchArtistAggregates(kind: TrackKind.book).first;
    expect(books.single.name, 'C');
  });

  test('watchAlbumAggregates groups by album and display artist with cover seed', () async {
    final ids = await dao.upsertAll([
      track('/1', artist: 'A', album: 'X'),
      track('/2', artist: 'A', album: 'X'),
      track('/3', artist: 'B', album: 'X'),
      track('/4', artist: 'A', album: 'Y'),
    ]);
    await dao.updateTrack((await dao.byId(ids[1]))!.copyWith(coverRef: 'c2', year: 2001));
    await dao.updateTrack((await dao.byId(ids[0]))!.copyWith(year: 1999));
    final rows = await dao.watchAlbumAggregates().first;
    final ax = rows.firstWhere((r) => r.title == 'X' && r.artist == 'A');
    expect((ax.trackCount, ax.year, ax.coverRef, ax.seedTrackId), (2, 2001, 'c2', ids[1]));
    final bx = rows.firstWhere((r) => r.title == 'X' && r.artist == 'B');
    expect((bx.trackCount, bx.year, bx.coverRef, bx.seedTrackId), (1, null, null, ids[2]));
    expect(rows, hasLength(3));
    final ofA = await dao.watchAlbumAggregates(artist: 'A').first;
    expect(ofA.map((r) => r.title).toSet(), {'X', 'Y'});
  });

  test('watchTotals counts visible tracks, duration and analyzed; re-emits', () async {
    final ids = await dao.upsertAll([
      track('/1', durationMs: 1000),
      track('/2', durationMs: 2000),
      track('/3', durationMs: 4000, hidden: true),
      track('/4', durationMs: 8000, kind: TrackKind.book),
    ]);
    final seen = <(int, int, int)>[];
    final sub = dao.watchTotals(TrackKind.music).listen((t) => seen.add((t.count, t.totalMs, t.analyzed)));
    await pumpEventQueue();
    await analyze(ids[0]);
    await pumpEventQueue();
    await sub.cancel();
    expect(seen, [(2, 3000, 0), (2, 3000, 1)]);
    final empty = await openTestDb().tracksDao.watchTotals(TrackKind.book).first;
    expect((empty.count, empty.totalMs, empty.analyzed), (0, 0, 0));
  });

  group('watchWithTrackCounts', () {
    test('emits initially and after folder/track changes, coalescing bursts', () async {
      final folders = db.foldersDao;
      final seen = <List<int>>[];
      final sub = folders
          .watchWithTrackCounts(kind: TrackKind.music)
          .listen((l) => seen.add([for (final f in l) f.total]));
      await pumpEventQueue();
      final f = await folders.ensurePath('/m');
      await pumpEventQueue();
      await dao.upsertAll([track('/m/1', folderId: f)]);
      await pumpEventQueue();
      // Two writes in a row: the second arrives while the first re-query runs.
      await dao.upsertAll([track('/m/2', folderId: f)]);
      await dao.upsertAll([track('/m/3', folderId: f)]);
      await pumpEventQueue();
      await sub.cancel();
      expect(seen.first, isEmpty);
      expect(seen[1], [0]);
      expect(seen[2], [1]);
      expect(seen.last, [3]);
    });

    test('reports query errors on the stream', () async {
      final errors = <Object>[];
      final sub = db.foldersDao.watchWithTrackCounts().listen((_) {}, onError: errors.add);
      await pumpEventQueue();
      await db.customStatement('ALTER TABLE folder RENAME TO folder_gone');
      db.notifyUpdates({TableUpdate.onTable(db.folders)});
      await pumpEventQueue();
      await sub.cancel();
      expect(errors, hasLength(1));
    });
  });

  test('watchWithDirectTrackCounts emits on track changes', () async {
    final folders = db.foldersDao;
    final seen = <List<int>>[];
    final sub = folders
        .watchWithDirectTrackCounts(kind: TrackKind.music)
        .listen((l) => seen.add([for (final f in l) f.direct]));
    await pumpEventQueue();
    final f = await folders.ensurePath('/m');
    await dao.upsertAll([track('/m/1', folderId: f)]);
    await pumpEventQueue();
    await dao.upsertAll([track('/m/2', folderId: f)]);
    await pumpEventQueue();
    await sub.cancel();
    expect(seen.first, isEmpty);
    expect(seen.last, [2]);
  });
}
