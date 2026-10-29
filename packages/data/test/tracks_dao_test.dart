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

  group('upsertAll', () {
    test('inserts new tracks and returns ids in order', () async {
      final ids = await dao.upsertAll([track('/m/a.mp3', title: 'A'), track('/m/b.mp3', title: 'B')]);
      expect(ids, hasLength(2));
      expect((await dao.byId(ids[0]))!.title, 'A');
      expect((await dao.byId(ids[1]))!.path, '/m/b.mp3');
    });

    test('maps every column round-trip', () async {
      const t = Track(
        id: 0,
        path: '/m/full.flac',
        size: 1234,
        mtime: 99,
        headHash: 'abc',
        durationMs: 5000,
        title: 'Full',
        artist: 'Ar',
        albumArtist: 'AA',
        album: 'Al',
        year: 1999,
        genre: 'Rock',
        trackNo: 3,
        discNo: 2,
        format: 'flac',
        bitrate: 900,
        sampleRate: 44100,
        coverRef: 'c1',
        kind: TrackKind.book,
        drmProtected: true,
        rgTrackGain: -6.5,
        rgAlbumGain: 2.25,
        rgTrackPeak: 0.988,
        rgAlbumPeak: 1,
        addedAt: 77,
      );
      final id = (await dao.upsertAll([t])).single;
      expect(await dao.byId(id), t.copyWith(id: id));
    });

    test('ignores incoming ids for new rows', () async {
      final id = (await dao.upsertAll([track('/x', id: 500)])).single;
      expect(id, isNot(500));
    });

    test('updates by path, keeping id, addedAt, hidden and manual kind', () async {
      final id = (await dao.upsertAll([track('/m/a.mp3', addedAt: 5)])).single;
      await dao.setHidden([id], true);
      await dao.setKindManual([id], TrackKind.book);
      final ids = await dao.upsertAll([track('/m/a.mp3', title: 'New', addedAt: 999, kind: TrackKind.music)]);
      expect(ids.single, id);
      final t = (await dao.byId(id))!;
      expect(t.title, 'New');
      expect(t.addedAt, 5);
      expect(t.hidden, isTrue);
      expect(t.kind, TrackKind.book);
      expect(t.kindManual, isTrue);
    });

    test('updates kind when it was not set manually', () async {
      final id = (await dao.upsertAll([track('/a')])).single;
      await dao.upsertAll([track('/a', kind: TrackKind.book)]);
      expect((await dao.byId(id))!.kind, TrackKind.book);
    });

    test('duplicate paths in one call map to one row', () async {
      final ids = await dao.upsertAll([track('/a', title: '1'), track('/a', title: '2')]);
      expect(ids[0], ids[1]);
      expect((await dao.byId(ids[0]))!.title, '2');
    });

    test('handles more rows than one lookup chunk', () async {
      final input = [for (var i = 0; i < 1200; i++) track('/m/$i.mp3')];
      final ids = await dao.upsertAll(input);
      expect(ids.toSet(), hasLength(1200));
      final again = await dao.upsertAll(input);
      expect(again, ids);
      expect(await dao.byIds(ids), hasLength(1200));
    });
  });

  test('updateTrack replaces columns by id', () async {
    final id = (await dao.upsertAll([track('/old')])).single;
    final t = (await dao.byId(id))!;
    expect(await dao.updateTrack(t.copyWith(path: '/new')), isTrue);
    expect(await dao.byPath('/old'), isNull);
    expect((await dao.byPath('/new'))!.id, id);
    expect(await dao.updateTrack(t.copyWith(id: 12345)), isFalse);
  });

  test('byId / byPath return null when missing', () async {
    expect(await dao.byId(1), isNull);
    expect(await dao.byPath('/nope'), isNull);
  });

  test('byIds keeps requested order and skips missing', () async {
    final ids = await dao.upsertAll([track('/a'), track('/b')]);
    final got = await dao.byIds([ids[1], 999, ids[0]]);
    expect(got.map((t) => t.id), [ids[1], ids[0]]);
  });

  test('byHeadHash matches hash and duration within tolerance', () async {
    await dao.upsertAll([
      track('/a', headHash: 'h1', durationMs: 10000),
      track('/b', headHash: 'h1', durationMs: 13000),
      track('/c', headHash: 'h2', durationMs: 10000),
    ]);
    final r = await dao.byHeadHash('h1', 10500);
    expect(r.map((t) => t.path), ['/a']);
    final wide = await dao.byHeadHash('h1', 11500, toleranceMs: 2000);
    expect(wide.map((t) => t.path).toSet(), {'/a', '/b'});
  });

  group('all / watchAll filters', () {
    late List<int> ids;
    setUp(() async {
      ids = await dao.upsertAll([
        track('/1', title: 'b', artist: 'Z'),
        track('/2', title: 'a', artist: 'A', kind: TrackKind.book),
        track('/3', title: 'c', artist: 'A', hidden: true),
        track('/4', title: 'd', artist: 'M'),
      ]);
      await dao.setHidden([ids[2]], true);
    });

    test('defaults hide hidden and sort by artist', () async {
      final r = await dao.all();
      expect(r.map((t) => t.path), ['/2', '/4', '/1']);
    });

    test('hidden true / null', () async {
      expect((await dao.all(const TrackFilter(hidden: true))).map((t) => t.path), ['/3']);
      expect(await dao.all(const TrackFilter(hidden: null)), hasLength(4));
    });

    test('kind', () async {
      final r = await dao.all(const TrackFilter(kind: TrackKind.book));
      expect(r.map((t) => t.path), ['/2']);
    });

    test('likedOnly and neverPlayed', () async {
      await db.statsDao.setRating(ids[0], Rating.like);
      await db.statsDao.setRating(ids[3], Rating.dislike);
      await db.playEventsDao.insert(event('e1', ids[3]));
      expect((await dao.all(const TrackFilter(likedOnly: true))).map((t) => t.path), ['/1']);
      // /1 has a stats row (rating) with 0 plays, /2 has none, /4 played.
      expect((await dao.all(const TrackFilter(neverPlayed: true))).map((t) => t.path), ['/2', '/1']);
    });

    test('watchAll emits on change', () async {
      final stream = dao.watchAll(const TrackFilter(kind: TrackKind.music));
      final expectation = expectLater(stream.map((l) => l.length), emitsInOrder([2, 3]));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await dao.upsertAll([track('/5')]);
      await expectation;
    });
  });

  group('search', () {
    setUp(() async {
      await dao.upsertAll([
        track('/music/Кино/Группа крови.mp3', title: 'Группа крови', artist: 'Кино', album: 'Группа крови'),
        track('/music/ddt/x.mp3', title: 'Осень', artist: 'ДДТ'),
        track('/music/en/song.mp3', title: 'Yellow', artist: 'Coldplay'),
        track('/music/ё/ёлка.mp3', title: 'Ёлка', artist: 'Ёлка'),
        track('/music/odd/50%_off.mp3', title: 'Sale'),
      ]);
    });

    Future<List<String>> titles(String q) async => (await dao.search(q)).map((t) => t.title).toList();

    test('case-insensitive Cyrillic', () async {
      expect(await titles('КИНО'), ['Группа крови']);
      expect(await titles('кРоВи'), ['Группа крови']);
      expect(await titles('ддт'), ['Осень']);
    });

    test('ё and е are equivalent', () async {
      expect(await titles('елка'), ['Ёлка']);
      expect(await titles('ЁЛКА'), ['Ёлка']);
    });

    test('latin, path and multiple words', () async {
      expect(await titles('yellow'), ['Yellow']);
      expect(await titles('en/song'), ['Yellow']);
      expect(await titles('cold yell'), ['Yellow']);
      expect(await titles('cold kino'), isEmpty);
    });

    test('LIKE wildcards are literal', () async {
      expect(await titles('50%'), ['Sale']);
      expect(await titles('%'), ['Sale']);
      expect(await titles('_'), ['Sale']);
    });

    test('empty query, limit and filter', () async {
      expect(await titles('   '), isEmpty);
      expect(await dao.search('music', limit: 2), hasLength(2));
      expect(await dao.search('music', filter: const TrackFilter(kind: TrackKind.book)), isEmpty);
    });

    test('search text is refreshed on update', () async {
      await dao.upsertAll([track('/music/en/song.mp3', title: 'Blue')]);
      expect(await titles('yellow'), isEmpty);
      expect(await titles('blue'), ['Blue']);
    });
  });

  test('setKindManual / clearKindManual', () async {
    final ids = await dao.upsertAll([track('/a'), track('/b')]);
    await dao.setKindManual(ids, TrackKind.book);
    for (final id in ids) {
      final t = (await dao.byId(id))!;
      expect(t.kind, TrackKind.book);
      expect(t.kindManual, isTrue);
    }
    await dao.clearKindManual([ids[0]]);
    expect((await dao.byId(ids[0]))!.kindManual, isFalse);
    expect((await dao.byId(ids[1]))!.kindManual, isTrue);
  });

  test('setHidden toggles', () async {
    final id = (await dao.upsertAll([track('/a')])).single;
    await dao.setHidden([id], true);
    expect((await dao.byId(id))!.hidden, isTrue);
    await dao.setHidden([id], false);
    expect((await dao.byId(id))!.hidden, isFalse);
  });

  test('deleteByIds cascades to stats, events and embeddings', () async {
    final ids = await dao.upsertAll([track('/a'), track('/b')]);
    await db.playEventsDao.insert(event('e', ids[0]));
    expect(await dao.deleteByIds([ids[0]]), 1);
    expect(await dao.byId(ids[0]), isNull);
    expect(await db.statsDao.statsFor(ids[0]), isNull);
    expect(await db.playEventsDao.byId('e'), isNull);
    expect(await dao.byId(ids[1]), isNotNull);
  });

  test('tracksInFolder direct and recursive', () async {
    final f = await db.foldersDao.ensurePath('/m/rock');
    final sub = await db.foldersDao.ensurePath('/m/rock/live');
    final other = await db.foldersDao.ensurePath('/m/rock2');
    await dao.upsertAll([
      track('/m/rock/b.mp3', folderId: f),
      track('/m/rock/a.mp3', folderId: f),
      track('/m/rock/live/c.mp3', folderId: sub),
      track('/m/rock2/d.mp3', folderId: other),
    ]);
    expect((await dao.tracksInFolder(f)).map((t) => t.path), ['/m/rock/a.mp3', '/m/rock/b.mp3']);
    expect((await dao.tracksInFolder(f, recursive: true)).map((t) => t.path), [
      '/m/rock/a.mp3',
      '/m/rock/b.mp3',
      '/m/rock/live/c.mp3',
    ]);
    expect(await dao.tracksInFolder(9999, recursive: true), isEmpty);
  });

  test('fileIndex', () async {
    final id = (await dao.upsertAll([track('/a')])).single;
    final idx = await dao.fileIndex();
    expect(idx['/a'], (id: id, size: 100, mtime: 10));
  });

  test('escapeLike', () {
    expect(escapeLike(r'a%b_c\d'), r'a\%b\_c\\d');
  });

  test('all() with no filter conditions returns every row (incl. hidden & missing)', () async {
    final db = openTestDb();
    addTearDown(db.close);
    final ids = await db.tracksDao.upsertAll([
      const Track(id: 0, path: '/a.mp3', size: 1, mtime: 1, durationMs: 1000, title: 'a', addedAt: 0),
      const Track(id: 0, path: '/b.mp3', size: 1, mtime: 1, durationMs: 1000, title: 'b', addedAt: 0, hidden: true),
    ]);
    await db.tracksDao.markMissing([ids.first], 5);
    final all = await db.tracksDao.all(const TrackFilter(hidden: null, includeMissing: true));
    expect(all.map((t) => t.path).toSet(), {'/a.mp3', '/b.mp3'});
  });
}
