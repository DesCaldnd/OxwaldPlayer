import 'dart:convert';

import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_stats/oxwald_stats.dart';
import 'package:oxwald_transfer/oxwald_transfer.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  late OxwaldDatabase src;
  late OxwaldDatabase dst;
  late List<int> s;
  late List<int> d;

  setUp(() async {
    src = openDb();
    dst = openDb();
    s = await seedSource(src);
    d = await seedSource(dst, reverse: true);
  });
  tearDown(() async {
    await src.close();
    await dst.close();
  });

  Future<ImportReport> run([ImportOptions o = const ImportOptions()]) async =>
      BackupImporter(dst).import(await readerOf(await exportBytes(src)), o);

  test('events merge by id: no duplicates, stats equal a full recompute', () async {
    // Shared history (same ids) plus events only the source / only the target has.
    final shared = [for (var k = 0; k < 4; k++) mkEvent('shared$k', 0, startedAt: 1000 + k * 500)];
    await insertEvents(src, [
      for (final e in shared) mkEvent(e.id, s[0], startedAt: e.startedAt),
      mkEvent('src-only', s[0], startedAt: 9000),
      mkEvent('src-skip', s[1], startedAt: 9100, reason: EndReason.next, playedMs: 4000),
    ]);
    await insertEvents(dst, [
      for (final e in shared) mkEvent(e.id, d[0], startedAt: e.startedAt),
      mkEvent('dst-only', d[0], startedAt: 7000),
    ]);
    final r = await run();
    expect(r.eventsAdded, 2);
    expect(r.eventsDuplicate, 4);
    expect(r.statsRecomputed, 2);

    final events = await dst.playEventsDao.eventsBetween(0, 1 << 62);
    expect(events.map((e) => e.id).toSet(), hasLength(events.length));
    expect(events.map((e) => e.id), containsAll(['shared0', 'src-only', 'dst-only', 'src-skip']));
    final expected = recomputeTrackStats(events);
    for (final id in [d[0], d[1]]) {
      final row = (await dst.statsDao.statsFor(id))!;
      final e = expected[id]!;
      expect((row.plays, row.quickSkips, row.totalMs), (e.plays, e.quickSkips, e.totalMs));
      expect((row.firstPlayed, row.lastPlayed), (e.firstPlayed, e.lastPlayed));
    }
    expect((await dst.statsDao.statsFor(d[0]))!.plays, 6);
  });

  test('ratings: union; real conflicts follow the policy', () async {
    await src.statsDao.setRating(s[0], Rating.like);
    await src.statsDao.setRating(s[1], Rating.dislike);
    await src.statsDao.setRating(s[2], Rating.like);
    await dst.statsDao.setRating(d[1], Rating.like); // conflict
    await dst.statsDao.setRating(d[2], Rating.like); // same
    await dst.statsDao.setRating(d[3], Rating.dislike); // local only: untouched
    final r = await run();
    expect(r.ratingsApplied, 1);
    expect(r.ratingConflicts, 1);
    expect(await dst.statsDao.rating(d[0]), Rating.like);
    expect(await dst.statsDao.rating(d[1]), Rating.like);
    expect(await dst.statsDao.rating(d[3]), Rating.dislike);
    final r2 = await run(const ImportOptions(ratingConflict: RatingConflict.preferIncoming));
    expect(r2.ratingsApplied, 1);
    expect(await dst.statsDao.rating(d[1]), Rating.dislike);
  });

  test('playlists merge by name; only missing items are appended', () async {
    final a = await src.playlistsDao.create('Mix');
    await src.playlistsDao.addTracks(a, [s[1], s[2], s[3]]);
    await src.playlistsDao.create('Auto', isAuto: true, rule: 'r1');
    final b = await dst.playlistsDao.create('Mix');
    await dst.playlistsDao.addTracks(b, [d[3], d[9]]);
    final auto = await dst.playlistsDao.create('Auto', isAuto: true, rule: 'local');
    final r = await run();
    expect(r.playlistsMerged, 2);
    expect(r.playlistsCreated, 0);
    expect(r.playlistItemsAdded, 2);
    final items = (await dst.playlistsDao.items(b)).map((i) => i.trackId).toList();
    expect(items, [d[3], d[9], d[1], d[2]]);
    expect((await dst.playlistsDao.byId(auto))!.rule, 'local');
    // Unmatched tracks in a playlist are skipped, not fatal.
    await dst.tracksDao.deleteByIds([d[2]]);
    final r2 = await run();
    expect(r2.matched, 32);
    expect(await dst.playlistsDao.count(b), 3);
  });

  group('books', () {
    Future<Book> bookOf(OxwaldDatabase db) async => (await db.booksDao.allBooks()).single;

    Future<List<int>> seedBook(OxwaldDatabase db, List<int> ids, {int updatedAt = 100, int pos = 10}) async {
      final id = await db.booksDao.insertBook(
        Book(id: 0, title: 'Moby', author: 'Melville', totalMs: 900, positionMs: pos, updatedAt: updatedAt),
      );
      await db.booksDao.setChapters(id, [
        for (var c = 0; c < 2; c++)
          BookChapter(bookId: id, idx: c, title: 'c$c', trackId: ids[30 + c], startMs: 0, endMs: 450),
      ]);
      return [id];
    }

    test('newer progress wins in both directions; bookmarks are unioned', () async {
      final sb = (await seedBook(src, s, updatedAt: 500, pos: 777)).single;
      await src.booksDao.addBookmark(sb, 5, note: 'a');
      await src.booksDao.addBookmark(sb, 6, note: 'src');
      final db_ = (await seedBook(dst, d, updatedAt: 100, pos: 11)).single;
      await dst.booksDao.addBookmark(db_, 5, note: 'a');
      var r = await run();
      expect(r.booksUpdated, 1);
      expect(r.bookmarksAdded, 1);
      var b = await bookOf(dst);
      expect((b.positionMs, b.updatedAt), (777, 500));
      expect((await dst.booksDao.bookmarksOf(b.id)).map((m) => m.note), ['a', 'src']);
      // Local progress is newer: stays.
      await dst.booksDao.updateBook(b.copyWith(positionMs: 888, updatedAt: 900));
      r = await run();
      b = await bookOf(dst);
      expect((b.positionMs, b.updatedAt), (888, 900));
      expect(r.booksUpdated, 0);
    });

    test('a book unknown to the target is created when all its files are matched, else skipped', () async {
      await seedBook(src, s);
      var r = await run();
      expect(r.booksCreated, 1);
      final b = await bookOf(dst);
      expect((await dst.booksDao.chapters(b.id)).map((c) => c.trackId), [d[30], d[31]]);
      await dst.booksDao.deleteBook(b.id);
      await dst.tracksDao.deleteByIds([d[31]]);
      r = await run();
      expect((r.booksCreated, r.booksSkipped), (0, 1));
      expect(await dst.booksDao.allBooks(), isEmpty);
    });

    test('target book without chapters gets them', () async {
      await seedBook(src, s);
      final id = await dst.booksDao.insertBook(
        const Book(id: 0, title: 'MOBY', author: 'melville', totalMs: 900, updatedAt: 1),
      );
      await run();
      expect((await dst.booksDao.chapters(id)), hasLength(2));
    });
  });

  group('queue', () {
    Future<void> srcQueue() => src.queueStateDao.save(
      SavedQueue(
        itemsJson: jsonEncode([
          for (var i = 0; i < 4; i++) {'uid': i + 1, 'track_id': s[i], 'origin': 'user'},
        ]),
        currentIdx: 2,
        modesJson: '{}',
        positionMs: 99,
      ),
    );

    test('restored only into an empty target unless replaceQueue', () async {
      await srcQueue();
      await dst.queueStateDao.save(
        const SavedQueue(itemsJson: '[]', currentIdx: -1, modesJson: '{"keep":1}', positionMs: 0),
      );
      var r = await run();
      expect(r.queueRestored, isFalse);
      expect((await dst.queueStateDao.load())!.modesJson, '{"keep":1}');
      r = await run(const ImportOptions(replaceQueue: true));
      expect(r.queueRestored, isTrue);
      expect(((await dst.queueStateDao.load())!).positionMs, 99);
    });

    test('remapQueue drops unmatched items and follows the current one', () {
      final q = BackupQueue(
        itemsJson: jsonEncode([
          for (var i = 1; i <= 5; i++) {'uid': i, 'track_id': i * 10, 'origin': 'user'},
        ]),
        shuffleItemsJson: jsonEncode([
          for (final i in [3, 1, 5, 2, 4]) {'uid': i, 'track_id': i * 10, 'origin': 'user'},
        ]),
        currentIdx: 2, // uid 5 in the shuffled order
        seedsJson: '[10,30,50]',
        seenUntil: 3,
        modesJson: '{"m":1}',
        positionMs: 5,
      );
      final m = remapQueue(q, {10: 1, 50: 5, 40: 4})!;
      expect((jsonDecode(m.itemsJson) as List).map((i) => (i as Map)['uid']), [1, 4, 5]);
      expect((jsonDecode(m.shuffleItemsJson!) as List).map((i) => (i as Map)['track_id']), [1, 5, 4]);
      expect(m.currentIdx, 1); // uid 5 is second among the survivors
      expect(m.positionMs, 5);
      expect(m.seedsJson, '[1,5]');
      expect(m.seenUntil, -1);
      // The current item vanished: the next survivor takes over, position restarts.
      final n = remapQueue(q, {10: 1, 40: 4})!;
      expect(n.currentIdx, 1);
      expect(n.positionMs, 0);
      expect(remapQueue(q, {99: 1}), isNull);
      // Unshuffled queue without seeds.
      final plain = remapQueue(
        BackupQueue(
          itemsJson: jsonEncode([
            {'uid': 1, 'track_id': 10},
            {'uid': 2, 'track_id': 20},
          ]),
          currentIdx: 1,
          modesJson: '{}',
          positionMs: 1,
        ),
        {10: 1, 20: 2},
      )!;
      expect((plain.shuffleItemsJson, plain.seedsJson, plain.seenUntil, plain.currentIdx), (null, null, null, 1));
    });
  });

  test('settings: applied only where the target has none, unless overwrite; device hints are opt-in', () async {
    await src.settingsDao.setString('ui.theme_mode', 'light');
    await src.settingsDao.setString('playback.gapless', 'false');
    await src.settingsDao.setString('library.scan_roots', '["/sdcard/Music"]');
    await src.settingsDao.setString('device.id', 'abc');
    await dst.settingsDao.setString('ui.theme_mode', 'dark');
    var r = await run();
    expect(r.settingsApplied, 1);
    expect(await dst.settingsDao.getString('ui.theme_mode'), 'dark');
    expect(await dst.settingsDao.getString('playback.gapless'), 'false');
    expect(await dst.settingsDao.getString('library.scan_roots'), isNull);
    r = await run(const ImportOptions(overwriteSettings: true));
    expect(await dst.settingsDao.getString('ui.theme_mode'), 'light');
    r = await run(const ImportOptions(applyDeviceHints: true));
    expect(await dst.settingsDao.getString('library.scan_roots'), '["/sdcard/Music"]');
    expect(await dst.settingsDao.getString('device.id'), 'abc');
    expect(r.settingsApplied, 2);
  });

  test('tags, hidden and manual kind flags', () async {
    final t = await src.tracksDao.byId(s[7]);
    await src.tracksDao.updateTrack(
      t!.copyWith(title: 'Edited', artist: 'New Artist', album: 'New Album', year: 1999, trackNo: 4, genre: 'Jazz'),
    );
    await src.tracksDao.setHidden([s[8]], true);
    await src.tracksDao.setKindManual([s[9]], TrackKind.book);
    await dst.tracksDao.setKindManual([d[10]], TrackKind.music);
    await src.tracksDao.setKindManual([s[10]], TrackKind.book);
    var r = await run(const ImportOptions(applyTags: false));
    expect(r.tagsUpdated, 0);
    expect((await dst.tracksDao.byId(d[7]))!.title, 'Song 7');
    expect((await dst.tracksDao.byId(d[8]))!.hidden, isTrue);
    expect((await dst.tracksDao.byId(d[9]))!.kind, TrackKind.book);
    expect((await dst.tracksDao.byId(d[10]))!.kind, TrackKind.music); // local manual choice wins
    r = await run();
    expect(r.tagsUpdated, 1);
    final u = (await dst.tracksDao.byId(d[7]))!;
    expect(
      (u.title, u.artist, u.album, u.year, u.trackNo, u.genre),
      ('Edited', 'New Artist', 'New Album', 1999, 4, 'Jazz'),
    );
    expect((await dst.tracksDao.search('edited')).single.id, d[7]);
  });

  test('embeddings of tracks that already have one are kept', () async {
    await seedState(src, s);
    await dst.embeddingsDao.put(
      EmbeddingRow(
        trackId: d[0],
        backbone: utf('local'),
        mood: utf('m'),
        style: utf('s'),
        valence: 0,
        arousal: 0,
        modelVer: 'local',
        analyzedAt: 1,
      ),
    );
    final r = await run();
    expect(r.embeddingsImported, 4);
    expect((await dst.embeddingsDao.get(d[0]))!.modelVer, 'local');
    expect((await dst.embeddingsDao.get(d[1]))!.modelVer, 'm1');
  });
}
