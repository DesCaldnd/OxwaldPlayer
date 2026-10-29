import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_library/oxwald_library.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  late OxwaldDatabase db;
  late DbScanStore store;
  setUp(() {
    db = openTestDb();
    store = DbScanStore(db);
  });
  tearDown(() => db.close());

  Future<int> add(Track t, {List<EmbeddedChapter> chapters = const []}) async {
    await store.upsertTracks([ScannedTrack(t, ScanChange.added, chapters: chapters)]);
    return (await db.tracksDao.byPath(t.path))!.id;
  }

  group('port contract', () {
    test('loadTracks returns present tracks (hidden ones too), not missing', () async {
      final a = await add(track('/m/a.mp3'));
      final b = await add(track('/m/b.mp3', hidden: true));
      final c = await add(track('/m/c.mp3'));
      await store.markMissing([c]);
      expect((await store.loadTracks()).map((t) => t.id), unorderedEquals([a, b]));
      expect(await store.missingIds(), {c});
      expect(await store.missingSince(c), testClock.nowMs());
      expect(await store.missingSince(a), isNull);
      // Missing rows disappear from default listings.
      expect((await db.tracksDao.all()).map((t) => t.id), [a]);
    });

    test('markMissing is idempotent and keeps the original hidden flag', () async {
      final a = await add(track('/m/a.mp3', hidden: true));
      await store.markMissing([]);
      await store.markMissing([a]);
      await store.markMissing([a, 999]);
      expect(await store.missingIds(), {a});
      final found = await store.findByHeadHash('h', 200000);
      expect(found, isEmpty);
    });

    test('findByHeadHash returns missing tracks with their real hidden flag', () async {
      final a = await add(track('/m/a.mp3', headHash: 'h'));
      final b = await add(track('/m/b.mp3', headHash: 'h', hidden: true, durationMs: 200500));
      await add(track('/m/c.mp3', headHash: 'h', durationMs: 300000));
      await store.markMissing([a, b]);
      final found = await store.findByHeadHash('h', 200000);
      expect({for (final t in found) t.id: t.hidden}, {a: false, b: true});
      expect(await store.findByHeadHash('h', 200000, toleranceMs: 100), hasLength(1));
    });

    test('moved track keeps id and stats and is restored from missing', () async {
      final a = await add(track('/m/a.mp3', headHash: 'h'));
      await db.playEventsDao.insert(event('e1', a));
      await store.markMissing([a]);
      final base = (await store.findByHeadHash('h', 200000)).single;
      await store.upsertTracks([ScannedTrack(base.copyWith(path: '/m/x/renamed.mp3'), ScanChange.moved)]);
      expect(await store.missingIds(), isEmpty);
      final t = (await db.tracksDao.byId(a))!;
      expect(t.path, '/m/x/renamed.mp3');
      expect(t.hidden, isFalse);
      final stats = await db.statsDao.statsFor(a);
      expect(stats?.plays, 1);
    });

    test('moved onto a path held by a stale row replaces that row', () async {
      final a = await add(track('/m/a.mp3', headHash: 'h'));
      final stale = await add(
        track('/m/b.mp3', headHash: 'other'),
        chapters: [const EmbeddedChapter(title: 'c', startMs: 0)],
      );
      await store.markMissing([a, stale]);
      await store.upsertTracks([ScannedTrack(track('/m/b.mp3', id: a, headHash: 'h'), ScanChange.moved)]);
      expect(await db.tracksDao.byId(stale), isNull);
      expect((await db.tracksDao.byId(a))!.path, '/m/b.mp3');
      expect(await store.missingIds(), isEmpty);
      expect(await store.chaptersFor([stale]), isEmpty);
    });

    test('moved with an unknown id falls back to upsert by path', () async {
      await store.upsertTracks([ScannedTrack(track('/m/n.mp3', id: 4242), ScanChange.moved)]);
      expect(await db.tracksDao.byPath('/m/n.mp3'), isNotNull);
    });

    test('a missing file re-added at the same path is restored', () async {
      final a = await add(track('/m/a.mp3', headHash: 'h1', hidden: true));
      await store.markMissing([a]);
      // Content changed: scanner reports a new file at the same path.
      await store.upsertTracks([ScannedTrack(track('/m/a.mp3', headHash: 'h2'), ScanChange.added)]);
      expect(await store.missingIds(), isEmpty);
      final t = (await db.tracksDao.byId(a))!;
      expect(t.headHash, 'h2');
      expect(t.hidden, isTrue, reason: 'original user hidden flag restored');
    });

    test('updated keeps manual kind and hidden', () async {
      final a = await add(track('/m/a.mp3'));
      await db.tracksDao.setKindManual([a], TrackKind.book);
      await store.upsertTracks([ScannedTrack(track('/m/a.mp3', id: a, title: 'New'), ScanChange.updated)]);
      final t = (await db.tracksDao.byId(a))!;
      expect(t.title, 'New');
      expect(t.kind, TrackKind.book);
    });

    test('chapters are stored, replaced and cleared', () async {
      const ch = [EmbeddedChapter(title: 'One', startMs: 0, endMs: 1000), EmbeddedChapter(title: 'Two', startMs: 1000)];
      final a = await add(track('/b/a.m4b'), chapters: ch);
      expect(await store.chaptersFor([a, 77]), {a: ch});
      await store.upsertTracks([ScannedTrack(track('/b/a.m4b', id: a), ScanChange.updated)]);
      expect(await store.chaptersFor([a]), isEmpty);
      await db.settingsDao.setString('${DbScanStore.chaptersKeyPrefix}$a', 'garbage');
      expect(await store.chaptersFor([a]), isEmpty);
      await db.settingsDao.setString('${DbScanStore.chaptersKeyPrefix}$a', '[]');
      expect(await store.chaptersFor([a]), isEmpty);
    });

    test('chapter JSON round trip', () {
      const ch = [EmbeddedChapter(title: 'A', startMs: 5, endMs: 9), EmbeddedChapter(title: 'B', startMs: 9)];
      expect(DbScanStore.decodeChapters(DbScanStore.encodeChapters(ch)), ch);
      expect(DbScanStore.decodeChapters('{"x":1}'), isEmpty);
    });

    test('ensureFolders creates folders and stores non-null mtimes only', () async {
      final ids = await store.ensureFolders({'/m/a': 5, '/m/b': null});
      expect(ids.keys, unorderedEquals(['/m/a', '/m/b']));
      expect((await db.foldersDao.byPath('/m/a'))!.id, ids['/m/a']);
      expect(await store.loadFolderMtimes(), {'/m/a': 5});
      await store.ensureFolders({'/m/a': null, '/m/b': 7});
      expect(await store.loadFolderMtimes(), {'/m/a': 5, '/m/b': 7});
      await store.ensureFolders({'/m/a': 5});
      expect(await store.ensureFolders({'/m/a': 5}), {'/m/a': ids['/m/a']});
    });

    test('corrupt state rows read as empty', () async {
      await db.settingsDao.setString(DbScanStore.folderMtimesKey, 'nope');
      await db.settingsDao.setString(DbScanStore.missingKey, '[1]');
      expect(await store.loadFolderMtimes(), isEmpty);
      expect(await store.missingIds(), isEmpty);
    });

    test('purgeMissing hard-deletes old missing tracks only', () async {
      final a = await add(track('/m/a.mp3'), chapters: [const EmbeddedChapter(title: 'c', startMs: 0)]);
      final b = await add(track('/m/b.mp3'));
      await store.markMissing([a]);
      expect(await store.purgeMissing(beforeMs: testClock.nowMs()), isEmpty);
      testClock.advance(const Duration(days: 1));
      await store.markMissing([b]);
      expect(await store.purgeMissing(beforeMs: testClock.nowMs()), [a]);
      expect(await db.tracksDao.byId(a), isNull);
      expect(await store.missingIds(), {b});
      expect(await store.chaptersFor([a]), isEmpty);
      testClock.advance(const Duration(days: 1));
      expect(await store.purgeMissing(beforeMs: testClock.nowMs()), [b]);
      expect(await db.settingsDao.getString(DbScanStore.missingKey), isNull);
    });
  });

  group('with LibraryScanner', () {
    late FakeFs fs;
    late FakeTags tags;
    late LibraryScanner scanner;
    const config = ScanConfig(roots: ['/music'], useMediaStore: false);

    setUp(() {
      fs = FakeFs();
      tags = FakeTags();
      scanner = LibraryScanner(store: store, fileSystem: fs, tagReader: tags, clock: testClock);
    });

    test('rename keeps id, stats and rating', () async {
      fs.put('/music/a/song.mp3', 'AAA');
      fs.put('/music/a/other.mp3', 'BBB');
      final r1 = await scanner.scan(config);
      expect(r1.added, 2);
      final id = (await db.tracksDao.byPath('/music/a/song.mp3'))!.id;
      await db.playEventsDao.insert(event('p1', id));
      await db.statsDao.setRating(id, Rating.like);

      fs.move('/music/a/song.mp3', '/music/b/renamed.mp3');
      final r2 = await scanner.scan(config);
      expect(r2.moved, 1);
      expect(r2.removed, 0);
      final t = (await db.tracksDao.byPath('/music/b/renamed.mp3'))!;
      expect(t.id, id);
      final stats = (await db.statsDao.statsFor(id))!;
      expect(stats.plays, 1);
      expect(stats.rating, Rating.like);
      expect(await db.tracksDao.byPath('/music/a/song.mp3'), isNull);
    });

    test('missing then restored keeps id and stats', () async {
      fs.put('/music/a/song.mp3', 'AAA');
      await scanner.scan(config);
      final id = (await db.tracksDao.byPath('/music/a/song.mp3'))!.id;
      await db.playEventsDao.insert(event('p1', id));

      fs.removeFile('/music/a/song.mp3');
      fs.put('/music/a/keep.mp3', 'KEEP');
      final r2 = await scanner.scan(config);
      expect(r2.removed, 1);
      expect(await store.missingIds(), {id});
      expect((await db.tracksDao.all()).map((t) => t.path), ['/music/a/keep.mp3']);

      fs.put('/music/a/song.mp3', 'AAA');
      final r3 = await scanner.scan(config, mode: ScanMode.full);
      expect(r3.moved, 1);
      expect(await store.missingIds(), isEmpty);
      final t = (await db.tracksDao.byId(id))!;
      expect(t.hidden, isFalse);
      expect((await db.statsDao.statsFor(id))!.plays, 1);
    });

    test('incremental scan trusts stored folder mtimes', () async {
      fs.put('/music/a/song.mp3', 'AAA');
      await scanner.scan(config);
      expect(await store.loadFolderMtimes(), isNotEmpty);
      final r = await scanner.scan(config);
      expect(r.unchanged, 1);
    });
  });
}
