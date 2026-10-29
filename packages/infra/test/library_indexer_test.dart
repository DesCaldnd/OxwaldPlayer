import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_library/oxwald_library.dart';
import 'package:test/test.dart';

import 'helpers.dart';

const min30 = 30 * 60 * 1000;
const bookDir = '/sd/Books/Tolstoy - War';

void main() {
  late OxwaldDatabase db;
  late DbScanStore store;
  late LibraryIndexer indexer;
  setUp(() {
    db = openTestDb();
    store = DbScanStore(db);
    indexer = LibraryIndexer(db, store: store);
  });
  tearDown(() => db.close());

  Future<int> add(
    String path, {
    int durationMs = min30,
    String album = '',
    String? cover,
    List<EmbeddedChapter> chapters = const [],
  }) async {
    final dir = path.substring(0, path.lastIndexOf('/'));
    final folderId = (await store.ensureFolders({dir: null}))[dir];
    await store.upsertTracks([
      ScannedTrack(
        track(path, durationMs: durationMs, folderId: folderId, album: album, coverRef: cover, artist: 'Leo'),
        ScanChange.added,
        chapters: chapters,
      ),
    ]);
    return (await db.tracksDao.byPath(path))!.id;
  }

  Future<List<int>> addBook({List<String> names = const ['01.mp3', '02.mp3', '03.mp3']}) async => [
    for (final n in names) await add('$bookDir/$n', album: 'War and Peace', cover: '$bookDir/cover.jpg'),
  ];

  test('classifies, writes kinds and creates a folder book', () async {
    final ids = await addBook();
    final song = await add('/sd/Music/song.mp3', durationMs: 180000);
    final r = await indexer.reindex();
    expect(r.created, hasLength(1));
    expect(r.kindChanges, 3);
    expect(r.toString(), contains('+1'));
    expect((await db.tracksDao.byId(song))!.kind, TrackKind.music);
    for (final id in ids) {
      expect((await db.tracksDao.byId(id))!.kind, TrackKind.book);
    }
    final book = (await db.booksDao.allBooks()).single;
    expect(book.title, 'War and Peace');
    expect(book.author, 'Leo');
    expect(book.totalMs, 3 * min30);
    expect(book.cover, '$bookDir/cover.jpg');
    expect(book.folderId, (await db.foldersDao.byPath(bookDir))!.id);
    expect(r.bookIdByKey, {bookDir: book.id});
    final ch = await db.booksDao.chapters(book.id);
    expect(ch.map((c) => c.trackId), ids);

    final again = await indexer.reindex();
    expect(again.created, isEmpty);
    expect(again.updated, isEmpty);
    expect(again.removed, isEmpty);
    expect(again.kindChanges, 0);
    expect(again.bookIdByKey, {bookDir: book.id});
  });

  test('progress, speed and status survive a re-index that shifts chapters', () async {
    await addBook(names: ['02.mp3', '03.mp3']);
    await indexer.reindex();
    final id = (await db.booksDao.allBooks()).single.id;
    // Chapter 1 (03.mp3), 10 s in.
    await db.booksDao.savePosition(id, positionMs: min30 + 10000, chapterIdx: 1);
    await db.booksDao.setSpeed(id, 1.5);
    await db.booksDao.addBookmark(id, 5);
    final before = (await db.booksDao.bookById(id))!;

    await add('$bookDir/01.mp3', album: 'War and Peace');
    final r = await indexer.reindex();
    expect(r.updated, [id]);
    final b = (await db.booksDao.bookById(id))!;
    expect(b.chapterIdx, 2);
    expect(b.positionMs, 2 * min30 + 10000);
    expect(b.speed, 1.5);
    expect(b.status, BookStatus.listening);
    expect(b.updatedAt, before.updatedAt);
    expect(b.totalMs, 3 * min30);
    expect(await db.booksDao.bookmarksOf(id), hasLength(1));
    expect(await db.booksDao.chapters(id), hasLength(3));
  });

  test('position falls back to the absolute offset when its file left the book', () async {
    final ids = await addBook();
    await indexer.reindex();
    final id = (await db.booksDao.allBooks()).single.id;
    await db.booksDao.savePosition(id, positionMs: 2 * min30 + 5000, chapterIdx: 2);
    await db.tracksDao.deleteByIds([ids[2]]);
    await indexer.reindex();
    final b = (await db.booksDao.bookById(id))!;
    expect(b.positionMs, 2 * min30);
    expect(b.chapterIdx, 1);
  });

  test('manual kinds are respected', () async {
    final ids = await addBook(names: ['01.mp3', '02.mp3', '03.mp3', '04.mp3', '05.mp3']);
    await db.tracksDao.setKindManual([ids[4]], TrackKind.music);
    final song = await add('/sd/Music/long.mp3', durationMs: 180000);
    await db.tracksDao.setKindManual([song], TrackKind.book);
    final r = await indexer.reindex();
    expect((await db.tracksDao.byId(ids[4]))!.kind, TrackKind.music);
    expect(r.created, hasLength(2));
    final folderBook = r.bookIdByKey[bookDir]!;
    expect((await db.booksDao.chapters(folderBook)).map((c) => c.trackId), ids.take(4));
    expect(r.bookIdByKey['/sd/Music'], isNotNull, reason: 'sole track of its folder');
  });

  test('books whose tracks are gone are removed; missing tracks keep the book', () async {
    final ids = await addBook();
    final single = await add('/sd/Music/talk.m4b', durationMs: 180000);
    await indexer.reindex();
    expect(await db.booksDao.allBooks(), hasLength(2));

    await store.markMissing(ids);
    final r1 = await indexer.reindex();
    expect(r1.removed, isEmpty);
    expect(await db.booksDao.allBooks(), hasLength(2));

    await db.tracksDao.setKindManual([single], TrackKind.music);
    final r2 = await indexer.reindex();
    expect(r2.removed, hasLength(1));
    expect((await db.booksDao.allBooks()).single.folderId, isNotNull);

    await store.purgeMissing(beforeMs: testClock.nowMs() + 1);
    final r3 = await indexer.reindex();
    expect(r3.removed, hasLength(1));
    expect(await db.booksDao.allBooks(), isEmpty);
  });

  test('single-file book uses stored embedded chapters and follows a rename', () async {
    const chapters = [EmbeddedChapter(title: 'Intro', startMs: 0), EmbeddedChapter(title: 'Part 2', startMs: 60000)];
    final id = await add('/sd/Music/novel.m4b', durationMs: 180000, chapters: chapters);
    await add('/sd/Music/song.mp3', durationMs: 180000);
    final r = await indexer.reindex();
    final bookId = r.bookIdByKey['/sd/Music/novel.m4b']!;
    final ch = await db.booksDao.chapters(bookId);
    expect(ch.map((c) => c.title), ['Intro', 'Part 2']);
    expect(ch.map((c) => (c.startMs, c.endMs)), [(0, 60000), (60000, 180000)]);
    await db.booksDao.savePosition(bookId, positionMs: 70000, chapterIdx: 1);

    // Renamed by the scanner: id kept, chapters kept with it.
    final t = (await db.tracksDao.byId(id))!;
    await store.upsertTracks([
      ScannedTrack(t.copyWith(path: '/sd/Music/novel2.m4b'), ScanChange.moved, chapters: chapters),
    ]);
    final r2 = await indexer.reindex();
    expect(r2.bookIdByKey['/sd/Music/novel2.m4b'], bookId);
    final b = (await db.booksDao.bookById(bookId))!;
    expect(b.positionMs, 70000);
    expect(b.chapterIdx, 1);
  });

  test('a folder book whose files were all replaced keeps its record by folder', () async {
    final ids = await addBook(names: ['01.mp3', '02.mp3']);
    await indexer.reindex();
    final bookId = (await db.booksDao.allBooks()).single.id;
    await db.booksDao.savePosition(bookId, positionMs: 1000, chapterIdx: 0);
    await db.tracksDao.deleteByIds(ids);
    await addBook(names: ['a01.mp3', 'a02.mp3']);
    final r = await indexer.reindex();
    expect(r.created, isEmpty);
    expect(r.bookIdByKey[bookDir], bookId);
    final b = (await db.booksDao.bookById(bookId))!;
    expect(b.positionMs, 1000);
  });

  test('extras provider feeds the classifier', () async {
    // 10 min, no book signals except voice → 2 points: not enough alone…
    final id = await add('/sd/Music/podcast.mp3', durationMs: 25 * 60 * 1000);
    var calls = 0;
    final withExtras = LibraryIndexer(
      db,
      extras: (tracks) async {
        calls++;
        return {id: const TrackExtras(voiceScore: 0.9, musicality: 0.1)};
      },
    );
    final r = await withExtras.reindex();
    expect(calls, 1);
    // …but long duration (+2) and voice (+2) make it a book.
    expect((await db.tracksDao.byId(id))!.kind, TrackKind.book);
    expect(r.created, hasLength(1));
    // Without extras it is reclassified as music and the book goes away.
    final r2 = await indexer.reindex();
    expect((await db.tracksDao.byId(id))!.kind, TrackKind.music);
    expect(r2.removed, hasLength(1));
  });

  test('two drafts never claim the same book', () async {
    // Container files grouped by album inside a book folder.
    final a = await add('$bookDir/a.m4b', album: 'A');
    await add('$bookDir/b.m4b', album: 'B');
    final r = await indexer.reindex();
    expect(r.created, hasLength(2));
    final again = await indexer.reindex();
    expect(again.bookIdByKey.values.toSet(), hasLength(2));
    expect(again.bookIdByKey['$bookDir#A'], r.bookIdByKey['$bookDir#A']);
    expect(a, isPositive);
  });
}
