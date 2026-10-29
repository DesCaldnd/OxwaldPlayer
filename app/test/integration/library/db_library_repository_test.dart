import 'dart:typed_data';

import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/library_repository.dart';
import 'package:oxwald_app/integration/library/db_library_repository.dart';
import 'package:oxwald_app/integration/library/file_deleter.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';

OxwaldDatabase openDb() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return OxwaldDatabase(NativeDatabase.memory(), clock: FakeClock(DateTime.utc(2026)));
}

Track t(
  String path, {
  String title = 'T',
  String artist = '',
  String albumArtist = '',
  String album = '',
  int durationMs = 1000,
  int addedAt = 1,
  int? folderId,
  TrackKind kind = TrackKind.music,
  bool hidden = false,
  int? year,
  int? trackNo,
  int? discNo,
  String? coverRef,
}) => Track(
  id: 0,
  path: path,
  size: 1,
  mtime: 1,
  durationMs: durationMs,
  title: title,
  artist: artist,
  albumArtist: albumArtist,
  album: album,
  addedAt: addedAt,
  folderId: folderId,
  kind: kind,
  hidden: hidden,
  year: year,
  trackNo: trackNo,
  discNo: discNo,
  coverRef: coverRef,
);

class RecordingDeleter implements FileDeleter {
  RecordingDeleter({this.refuse = const {}});
  final Set<String> refuse;
  final List<List<String>> calls = [];

  @override
  Future<Set<String>> delete(List<String> paths) async {
    calls.add(paths);
    return {
      for (final p in paths)
        if (!refuse.contains(p)) p,
    };
  }
}

void main() {
  late OxwaldDatabase db;
  late DbLibraryRepository repo;
  late RecordingDeleter deleter;

  setUp(() {
    db = openDb();
    deleter = RecordingDeleter(refuse: {'/m/keep.mp3'});
    repo = DbLibraryRepository(db, fileDeleter: deleter);
  });
  tearDown(() => db.close());

  Future<List<int>> add(List<Track> tracks) => db.tracksDao.upsertAll(tracks);

  Future<void> setPlays(int id, int plays) =>
      db.into(db.trackStats).insertOnConflictUpdate(TrackStatsCompanion(trackId: Value(id), plays: Value(plays)));

  Future<void> analyze(int id) => db.embeddingsDao.put(
    EmbeddingRow(
      trackId: id,
      backbone: Uint8List(2),
      mood: Uint8List(2),
      style: Uint8List(2),
      valence: 0,
      arousal: 0,
      modelVer: 'v',
      analyzedAt: 1,
    ),
  );

  Future<List<String>> titles(TrackQuery q) async => [for (final i in await repo.watchTracks(q).first) i.track.title];

  group('watchTracks', () {
    test('filters: all / neverPlayed / liked / hidden, kind, missing excluded', () async {
      final ids = await add([
        t('/m/1.mp3', title: 'Played'),
        t('/m/2.mp3', title: 'Liked'),
        t('/m/3.mp3', title: 'Hidden', hidden: true),
        t('/m/4.mp3', title: 'Book', kind: TrackKind.book),
        t('/m/5.mp3', title: 'Missing'),
      ]);
      await setPlays(ids[0], 2);
      await repo.setRating(ids[1], Rating.like);
      await db.tracksDao.markMissing([ids[4]], 1);
      expect(await titles(const TrackQuery()), ['Liked', 'Played']);
      expect(await titles(const TrackQuery(filter: TrackFilterKind.neverPlayed)), ['Liked']);
      expect(await titles(const TrackQuery(filter: TrackFilterKind.liked)), ['Liked']);
      expect(await titles(const TrackQuery(filter: TrackFilterKind.hidden)), ['Hidden']);
      expect(await titles(const TrackQuery(kind: TrackKind.book)), ['Book']);
    });

    test('items carry plays, rating and analyzed', () async {
      final ids = await add([t('/m/1.mp3')]);
      await setPlays(ids[0], 4);
      await repo.setRating(ids[0], Rating.dislike);
      await analyze(ids[0]);
      final item = (await repo.watchTracks(const TrackQuery()).first).single;
      expect((item.plays, item.rating, item.analyzed), (4, Rating.dislike, true));
    });

    test('search, folder (direct only), artist with album-artist fallback, album', () async {
      final folder = await db.foldersDao.ensurePath('/m/a');
      final sub = await db.foldersDao.ensurePath('/m/a/b');
      await add([
        t('/m/a/1.mp3', title: 'Ёлочка', artist: 'Кино', album: 'Х', folderId: folder),
        t('/m/a/2.mp3', title: 'Two', albumArtist: 'Кино', album: 'Х', folderId: folder),
        t('/m/a/b/3.mp3', title: 'Three', artist: 'Other', album: 'Х', folderId: sub),
      ]);
      expect(await titles(const TrackQuery(search: 'елоч')), ['Ёлочка']);
      expect(await titles(const TrackQuery(search: 'кино х')), ['Ёлочка', 'Two']);
      expect(await titles(TrackQuery(folderId: folder)), ['Ёлочка', 'Two']);
      expect(await titles(const TrackQuery(artist: 'Кино')), ['Ёлочка', 'Two']);
      expect(await titles(const TrackQuery(album: 'Х', artist: 'Other')), ['Three']);
      expect(await titles(const TrackQuery(album: 'nope')), isEmpty);
    });

    test('sorts by every key, both directions, title as tie-break', () async {
      final ids = await add([
        t('/1', title: 'Beta', artist: 'Zed', durationMs: 300, addedAt: 3),
        t('/2', title: 'Альфа', artist: 'Ёж', durationMs: 100, addedAt: 1),
        t('/3', title: '7 days', artist: 'Ёж', durationMs: 200, addedAt: 2),
        t('/4', title: 'alpha', albumArtist: 'Abba', durationMs: 200, addedAt: 2),
      ]);
      await setPlays(ids[0], 5);
      await setPlays(ids[3], 1);
      await repo.setRating(ids[1], Rating.like);
      await repo.setRating(ids[2], Rating.dislike);

      Future<List<String>> by(TrackSort s, {bool desc = false}) => titles(TrackQuery(sort: s, descending: desc));
      expect(await by(TrackSort.title), ['7 days', 'Альфа', 'alpha', 'Beta']);
      expect(await by(TrackSort.title, desc: true), ['Beta', 'alpha', 'Альфа', '7 days']);
      expect(await by(TrackSort.artist), ['7 days', 'Альфа', 'alpha', 'Beta']);
      expect(await by(TrackSort.artist, desc: true), ['Beta', 'alpha', '7 days', 'Альфа']);
      expect(await by(TrackSort.dateAdded), ['Альфа', '7 days', 'alpha', 'Beta']);
      expect(await by(TrackSort.dateAdded, desc: true), ['Beta', '7 days', 'alpha', 'Альфа']);
      expect(await by(TrackSort.plays), ['7 days', 'Альфа', 'alpha', 'Beta']);
      expect(await by(TrackSort.plays, desc: true), ['Beta', 'alpha', '7 days', 'Альфа']);
      expect(await by(TrackSort.duration), ['Альфа', '7 days', 'alpha', 'Beta']);
      expect(await by(TrackSort.rating, desc: true), ['Альфа', 'alpha', 'Beta', '7 days']);
    });

    test('artist sort orders by album, disc and track within an artist; equal titles by id', () async {
      await add([
        t('/1', title: 'b', artist: 'A', album: 'Y', discNo: 1, trackNo: 1),
        t('/2', title: 'a', artist: 'A', album: 'X', discNo: 2, trackNo: 1),
        t('/3', title: 'c', artist: 'A', album: 'X', discNo: 1, trackNo: 2),
        t('/4', title: 'd', artist: 'A', album: 'X', discNo: 1, trackNo: 1),
        t('/5', title: 'e', artist: 'A', album: 'X', discNo: 1, trackNo: 1),
        t('/6', title: 'e', artist: 'A', album: 'X', discNo: 1, trackNo: 1),
      ]);
      final items = await repo.watchTracks(const TrackQuery(sort: TrackSort.artist)).first;
      expect([for (final i in items) i.track.path], ['/4', '/5', '/6', '/3', '/2', '/1']);
      final byTitle = await repo.watchTracks(const TrackQuery()).first;
      expect([for (final i in byTitle) i.track.path], ['/2', '/1', '/3', '/4', '/5', '/6']);
    });

    test('re-emits on writes through the repository', () async {
      final ids = await add([t('/m/1.mp3', title: 'One'), t('/m/2.mp3', title: 'Two')]);
      final emissions = <List<String>>[];
      final sub = repo
          .watchTracks(const TrackQuery(filter: TrackFilterKind.liked))
          .listen((l) => emissions.add([for (final i in l) i.track.title]));
      await pumpEventQueue();
      await repo.setRating(ids[1], Rating.like);
      await pumpEventQueue();
      await repo.setHidden([ids[1]], true);
      await pumpEventQueue();
      await sub.cancel();
      expect(emissions, [
        <String>[],
        ['Two'],
        <String>[],
      ]);
    });
  });

  group('watchFolders', () {
    test('collapses wrapper folders, counts recursively, sorts by name or count', () async {
      final music = await db.foldersDao.ensurePath('/storage/emulated/0/Music');
      final rock = await db.foldersDao.ensurePath('/storage/emulated/0/Music/Rock');
      final deep = await db.foldersDao.ensurePath('/storage/emulated/0/Music/Rock/Deep/Deeper');
      final jazz = await db.foldersDao.ensurePath('/storage/emulated/0/Music/Jazz');
      final dl = await db.foldersDao.ensurePath('/storage/emulated/0/Download');
      final books = await db.foldersDao.ensurePath('/storage/emulated/0/Books');
      await db.foldersDao.ensurePath('/storage/emulated/0/Empty');
      await add([
        t('/storage/emulated/0/Music/Rock/1.mp3', folderId: rock),
        t('/storage/emulated/0/Music/Rock/Deep/Deeper/2.mp3', folderId: deep),
        t('/storage/emulated/0/Music/Rock/Deep/Deeper/3.mp3', folderId: deep),
        t('/storage/emulated/0/Music/Jazz/4.mp3', folderId: jazz),
        t('/storage/emulated/0/Download/5.mp3', folderId: dl),
        t('/storage/emulated/0/Books/6.mp3', folderId: books, kind: TrackKind.book),
        t('/storage/emulated/0/Download/7.mp3', folderId: dl, hidden: true),
      ]);
      final roots = await repo.watchFolders(null).first;
      expect([for (final f in roots) (f.name, f.trackCount)], [('Download', 1), ('Music', 4)]);
      expect(roots.last.id, music);
      expect(roots.last.path, '/storage/emulated/0/Music');

      final byName = await repo.watchFolders(music).first;
      expect([for (final f in byName) (f.name, f.trackCount)], [('Jazz', 1), ('Rock', 3)]);
      final byCount = await repo.watchFolders(music, sortByCount: true).first;
      expect([for (final f in byCount) f.name], ['Rock', 'Jazz']);

      final inRock = await repo.watchFolders(rock).first;
      expect([for (final f in inRock) (f.id, f.name, f.trackCount)], [(deep, 'Deeper', 2)]);
      expect(await repo.watchFolders(deep).first, isEmpty);
    });

    test('equal counts fall back to name; single-child wrappers collapse; re-emits', () async {
      final a = await db.foldersDao.ensurePath('/r/x/Same');
      final b = await db.foldersDao.ensurePath('/r/y/Same');
      final c = await db.foldersDao.ensurePath('/r/y/Other');
      await add([t('/r/x/Same/1', folderId: a), t('/r/y/Same/2', folderId: b), t('/r/y/Other/3', folderId: c)]);
      final emissions = <List<String>>[];
      final sub = repo
          .watchFolders(null, sortByCount: true)
          .listen((l) => emissions.add([for (final f in l) '${f.path}:${f.trackCount}']));
      await pumpEventQueue();
      expect(emissions.single, ['/r/y:2', '/r/x/Same:1']);
      final x = await repo.watchFolders(await db.foldersDao.ensurePath('/r/y')).first;
      expect([for (final f in x) f.path], ['/r/y/Other', '/r/y/Same']);
      await add([t('/r/x/Same/4', folderId: a)]);
      await pumpEventQueue();
      await sub.cancel();
      expect(emissions.last, ['/r/x/Same:2', '/r/y:2']);
      final named = await repo.watchFolders(null).first;
      expect([for (final f in named) f.path], ['/r/x/Same', '/r/y']);
      final s1 = await repo.watchFolders(null).first;
      expect(s1.first.name, 'Same');
    });

    test('relative folder paths use the whole path as name', () async {
      final f = await db.foldersDao.ensurePath('music');
      await add([t('music/1', folderId: f)]);
      expect((await repo.watchFolders(null).first).single.name, 'music');
    });
  });

  group('watchMusicFolders', () {
    test('flat list of folders with direct visible music; name / count sort; re-emits', () async {
      final rock = await db.foldersDao.ensurePath('/s/Music/Rock');
      final metal = await db.foldersDao.ensurePath('/s/Music/Rock/Metal');
      final jazz = await db.foldersDao.ensurePath('/s/Music/Jazz');
      final books = await db.foldersDao.ensurePath('/s/Books');
      final hidden = await db.foldersDao.ensurePath('/s/Hidden');
      await add([
        t('/s/Music/Rock/1.mp3', folderId: rock),
        t('/s/Music/Rock/Metal/2.mp3', folderId: metal),
        t('/s/Music/Rock/Metal/3.mp3', folderId: metal),
        t('/s/Music/Jazz/4.mp3', folderId: jazz),
        t('/s/Books/5.mp3', folderId: books, kind: TrackKind.book),
        t('/s/Hidden/6.mp3', folderId: hidden, hidden: true),
      ]);
      final byName = await repo.watchMusicFolders().first;
      expect([for (final f in byName) (f.name, f.trackCount)], [('Jazz', 1), ('Metal', 2), ('Rock', 1)]);
      expect(byName.last.path, '/s/Music/Rock');
      final byCount = await repo.watchMusicFolders(sortByCount: true).first;
      expect([for (final f in byCount) f.name], ['Metal', 'Jazz', 'Rock']);

      final seen = <int>[];
      final sub = repo.watchMusicFolders().listen((l) => seen.add(l.length));
      await pumpEventQueue();
      await add([t('/s/New/7.mp3', folderId: await db.foldersDao.ensurePath('/s/New'))]);
      await pumpEventQueue();
      await sub.cancel();
      expect(seen.first, 3);
      expect(seen.last, 4);
    });
  });

  group('watchArtists / watchAlbums / watchCounts', () {
    Future<List<int>> seed() async {
      final ids = await add([
        t('/1', title: 'a', artist: 'Ёлка', album: 'Новое', year: 2010),
        t('/2', title: 'b', artist: 'Ёлка', album: 'Старое', year: 2001, coverRef: 'c'),
        t('/3', title: 'c', albumArtist: 'Abba', album: 'Gold'),
        t('/4', title: 'd', artist: 'Abba', album: 'Gold', durationMs: 5000),
        t('/5', title: 'e', artist: 'Zz', album: 'Gold', year: 2010),
        t('/6', title: 'f', artist: 'Аквариум', album: 'Hidden', hidden: true),
        t('/7', title: 'g', artist: 'Book', kind: TrackKind.book),
      ]);
      await setPlays(ids[4], 10);
      await setPlays(ids[0], 3);
      return ids;
    }

    test('artists sorted by name (collation), track count, plays', () async {
      await seed();
      Future<List<String>> names(ArtistSort s) async => [
        for (final a in await repo.watchArtists(sort: s).first) a.name,
      ];
      expect(await names(ArtistSort.name), ['Ёлка', 'Abba', 'Zz']);
      expect(await names(ArtistSort.trackCount), ['Ёлка', 'Abba', 'Zz']);
      expect(await names(ArtistSort.plays), ['Zz', 'Ёлка', 'Abba']);
      final elka = (await repo.watchArtists().first).first;
      expect((elka.albumCount, elka.trackCount, elka.plays), (2, 2, 3));
    });

    test('albums sorted by title, year (newest first, undated last), artist; filtered by artist', () async {
      await seed();
      Future<List<String>> keys(AlbumSort s, {String? artist}) async => [
        for (final a in await repo.watchAlbums(sort: s, artist: artist).first) '${a.title}/${a.artist}',
      ];
      expect(await keys(AlbumSort.title), ['Новое/Ёлка', 'Старое/Ёлка', 'Gold/Abba', 'Gold/Zz']);
      expect(await keys(AlbumSort.year), ['Новое/Ёлка', 'Gold/Zz', 'Старое/Ёлка', 'Gold/Abba']);
      expect(await keys(AlbumSort.artist), ['Новое/Ёлка', 'Старое/Ёлка', 'Gold/Abba', 'Gold/Zz']);
      expect(await keys(AlbumSort.year, artist: 'Ёлка'), ['Новое/Ёлка', 'Старое/Ёлка']);
      final old = (await repo.watchAlbums(artist: 'Ёлка').first).last;
      expect((old.trackCount, old.year, old.coverRef, old.coverSeedTrackId != null), (1, 2001, 'c', true));
      final gold = (await repo.watchAlbums(artist: 'Abba').first).single;
      expect(gold.trackCount, 2);
    });

    test('albums with equal years and undated pairs fall back to title', () async {
      await add([
        t('/1', album: 'B', artist: 'x'),
        t('/2', album: 'A', artist: 'x'),
        t('/3', album: 'D', artist: 'x', year: 1),
        t('/4', album: 'C', artist: 'x', year: 1),
      ]);
      final list = await repo.watchAlbums(sort: AlbumSort.year).first;
      expect([for (final a in list) a.title], ['C', 'D', 'A', 'B']);
    });

    test('counts: tracks, duration, analyzed; re-emit', () async {
      final ids = await seed();
      final emissions = <LibraryCounts>[];
      final sub = repo.watchCounts(TrackKind.music).listen(emissions.add);
      await pumpEventQueue();
      await analyze(ids[0]);
      await pumpEventQueue();
      await sub.cancel();
      expect([for (final c in emissions) (c.tracks, c.totalMs, c.analyzed)], [(5, 9000, 0), (5, 9000, 1)]);
      final books = await repo.watchCounts(TrackKind.book).first;
      expect(books.tracks, 1);
    });
  });

  group('writes', () {
    test('lastPlayedTrackId: latest counted play among visible music; null when none', () async {
      expect(await repo.lastPlayedTrackId(), isNull);
      final ids = await add([t('/1'), t('/2'), t('/3', hidden: true), t('/4', kind: TrackKind.book)]);
      Future<void> played(int id, int at) => db
          .into(db.trackStats)
          .insertOnConflictUpdate(
            TrackStatsCompanion(trackId: Value(id), plays: const Value(1), lastPlayed: Value(at)),
          );
      await played(ids[0], 100);
      await played(ids[1], 50);
      await played(ids[2], 300);
      await played(ids[3], 400);
      expect(await repo.lastPlayedTrackId(), ids[0]);
    });

    test('tracksByIds keeps order and skips unknown', () async {
      final ids = await add([t('/1', title: 'A'), t('/2', title: 'B')]);
      expect(
        [
          for (final x in await repo.tracksByIds([ids[1], 99, ids[0]])) x.title,
        ],
        ['B', 'A'],
      );
    });

    test('setHidden / setKind (manual) / empty lists are no-ops', () async {
      final ids = await add([t('/1'), t('/2')]);
      await repo.setHidden([ids[0]], true);
      expect((await db.tracksDao.byId(ids[0]))!.hidden, isTrue);
      await repo.setHidden([ids[0]], false);
      expect((await db.tracksDao.byId(ids[0]))!.hidden, isFalse);
      await repo.setKind([ids[1]], TrackKind.book);
      final b = (await db.tracksDao.byId(ids[1]))!;
      expect((b.kind, b.kindManual), (TrackKind.book, true));
      await repo.setHidden([], true);
      await repo.setKind([], TrackKind.music);
      expect((await db.tracksDao.byId(ids[1]))!.kind, TrackKind.book);
    });

    test('setRating stores and clears', () async {
      final ids = await add([t('/1')]);
      await repo.setRating(ids[0], Rating.like);
      expect(await db.statsDao.rating(ids[0]), Rating.like);
      await repo.setRating(ids[0], Rating.none);
      expect(await db.statsDao.rating(ids[0]), Rating.none);
    });

    test('deleteFiles deletes through the port and drops rows of gone files only', () async {
      final ids = await add([t('/m/a.mp3'), t('/m/keep.mp3'), t('/m/gone.mp3')]);
      await db.tracksDao.markMissing([ids[2]], 1);
      await repo.deleteFiles([ids[0], ids[1], ids[2], 999]);
      expect(deleter.calls.single, ['/m/a.mp3', '/m/keep.mp3', '/m/gone.mp3']);
      expect(await db.tracksDao.byIds(ids, includeMissing: true), [isA<Track>().having((x) => x.id, 'id', ids[1])]);
      await repo.deleteFiles([]);
      await repo.deleteFiles([999]);
      await repo.deleteFiles([ids[1]]);
      expect(deleter.calls, hasLength(2));
      expect(await db.tracksDao.byId(ids[1]), isNotNull);
    });

    test('default deleter is IoFileDeleter', () async {
      final r = DbLibraryRepository(db);
      final ids = await add([t('/definitely/not/here.mp3')]);
      await r.deleteFiles(ids);
      expect(await db.tracksDao.byId(ids[0]), isNull);
    });
  });
}
