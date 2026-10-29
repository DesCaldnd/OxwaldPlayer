// drift is a dependency of oxwald_data (same pub workspace); only the test imports it directly.
// ignore_for_file: depend_on_referenced_packages
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/integration/books/db_books_repository.dart';
import 'package:oxwald_app/domain/books.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart';

const _hour = 3600000;

void main() {
  late OxwaldDatabase db;
  late DbBooksRepository repo;

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = OxwaldDatabase(NativeDatabase.memory(), clock: FakeClock(DateTime.utc(2026, 3, 2, 12)));
    repo = DbBooksRepository(db);
  });
  tearDown(() => db.close());

  Future<List<int>> addTracks(String folderPath, int n, {int durationMs = _hour}) async {
    final folder = await db.foldersDao.ensurePath(folderPath);
    return db.tracksDao.upsertAll([
      for (var i = 1; i <= n; i++)
        Track(
          id: 0,
          path: '$folderPath/Chapter $i.mp3',
          size: 1,
          mtime: 1,
          durationMs: durationMs,
          title: 'Chapter $i',
          artist: 'Author',
          album: 'The Book',
          kind: TrackKind.book,
          folderId: folder,
          addedAt: 1,
        ),
    ]);
  }

  Future<int> addBook(String title, {int chapters = 3, int updatedAt = 1, bool withFolder = true}) async {
    final ids = await addTracks('/books/$title', chapters);
    final folder = withFolder ? (await db.tracksDao.byId(ids.first))!.folderId : null;
    final id = await db.booksDao.insertBook(
      Book(id: 0, title: title, folderId: folder, totalMs: chapters * _hour, updatedAt: updatedAt),
    );
    await db.booksDao.setChapters(id, [
      for (var i = 0; i < ids.length; i++)
        BookChapter(bookId: id, idx: i, title: 'Ch $i', trackId: ids[i], startMs: 0, endMs: _hour),
    ]);
    return id;
  }

  test('watchBooks lists books with chapter counts and re-emits on changes', () async {
    final seen = <List<BookListItem>>[];
    final sub = repo.watchBooks().listen(seen.add);
    await pumpEventQueue();
    expect(seen.last, isEmpty);

    final a = await addBook('A', chapters: 2);
    await pumpEventQueue();
    expect([for (final i in seen.last) (i.id, i.chapterCount, i.status)], [(a, 2, BookStatus.notStarted)]);

    final b = await addBook('B', chapters: 3, updatedAt: 99999999999999);
    await pumpEventQueue();
    expect([for (final i in seen.last) (i.id, i.chapterCount)], [(b, 3), (a, 2)]);

    await repo.setStatus(a, BookStatus.listening);
    await pumpEventQueue();
    expect(seen.last.firstWhere((i) => i.id == a).status, BookStatus.listening);
    await sub.cancel();
  });

  test('watchBook emits the book, then null once it is gone', () async {
    final id = await addBook('A');
    final seen = <BookListItem?>[];
    final sub = repo.watchBook(id).listen(seen.add);
    await pumpEventQueue();
    expect(seen.single!.chapterCount, 3);

    await repo.deleteBook(id);
    await pumpEventQueue();
    expect(seen.last, isNull);
    await sub.cancel();

    expect(await repo.watchBook(12345).first, isNull);
  });

  test('chapters are ordered by idx', () async {
    final id = await addBook('A');
    expect([for (final c in await repo.chapters(id)) c.idx], [0, 1, 2]);
    expect(await repo.chapters(404), isEmpty);
  });

  test('bookmarks: add returns the stored row, the stream is ordered by position, delete removes', () async {
    final id = await addBook('A');
    final seen = <List<Bookmark>>[];
    final sub = repo.watchBookmarks(id).listen(seen.add);
    await pumpEventQueue();
    expect(seen.last, isEmpty);

    final late = await repo.addBookmark(id, 5000, note: 'later');
    final early = await repo.addBookmark(id, 1000);
    await pumpEventQueue();
    expect(late.note, 'later');
    expect(late.bookId, id);
    expect(early.note, '');
    expect([for (final b in seen.last) b.positionMs], [1000, 5000]);

    await repo.deleteBookmark(early.id);
    await pumpEventQueue();
    expect([for (final b in seen.last) b.id], [late.id]);
    await sub.cancel();
  });

  test('setStatus: notStarted resets, finished jumps to the end, listening keeps the position', () async {
    final id = await addBook('A');
    await db.booksDao.savePosition(id, positionMs: _hour + 5000, chapterIdx: 1);

    await repo.setStatus(id, BookStatus.listening);
    var book = (await db.booksDao.bookById(id))!;
    expect((book.status, book.positionMs, book.chapterIdx), (BookStatus.listening, _hour + 5000, 1));

    await repo.setStatus(id, BookStatus.finished);
    book = (await db.booksDao.bookById(id))!;
    expect((book.status, book.positionMs, book.chapterIdx), (BookStatus.finished, 3 * _hour, 2));

    await repo.setStatus(id, BookStatus.notStarted);
    book = (await db.booksDao.bookById(id))!;
    expect((book.status, book.positionMs, book.chapterIdx), (BookStatus.notStarted, 0, 0));

    await repo.setStatus(404, BookStatus.finished); // unknown books are ignored
  });

  test('setStatus finished on a book without chapters keeps chapter 0', () async {
    final id = await db.booksDao.insertBook(const Book(id: 0, title: 'Empty', totalMs: 1000, updatedAt: 1));
    await repo.setStatus(id, BookStatus.finished);
    final book = (await db.booksDao.bookById(id))!;
    expect((book.positionMs, book.chapterIdx), (1000, 0));
  });

  test('deleteBook removes only the book rows, not tracks', () async {
    final id = await addBook('A');
    await repo.addBookmark(id, 10);
    await repo.deleteBook(id);
    expect(await db.booksDao.bookById(id), isNull);
    expect(await db.booksDao.chapters(id), isEmpty);
    expect(await db.booksDao.bookmarksOf(id), isEmpty);
    expect(await db.tracksDao.tracksInFolder((await db.foldersDao.ensurePath('/books/A'))), hasLength(3));
  });

  group('markAsMusic', () {
    test('tracks become manual music and the book disappears', () async {
      final id = await addBook('A');
      final folderTracks = await db.tracksDao.tracksInFolder((await db.booksDao.bookById(id))!.folderId!);
      await repo.markAsMusic(id);
      expect(await db.booksDao.bookById(id), isNull);
      for (final t in await db.tracksDao.byIds([for (final t in folderTracks) t.id])) {
        expect((t.kind, t.kindManual), (TrackKind.music, true));
      }
      await repo.markAsMusic(id); // already gone: no-op
    });

    test('a book without folder or chapter files only loses its row', () async {
      final id = await db.booksDao.insertBook(const Book(id: 0, title: 'Empty', totalMs: 1, updatedAt: 1));
      await repo.markAsMusic(id);
      expect(await db.booksDao.bookById(id), isNull);
    });

    test('LibraryIndexer does not bring the book back', () async {
      await addTracks('/books/Real', 4);
      final indexer = LibraryIndexer(db);
      final first = await indexer.reindex();
      expect(first.created, hasLength(1), reason: 'the fixture must be recognised as a book');
      final id = first.created.single;
      await repo.markAsMusic(id);

      final again = await indexer.reindex();
      expect(again.created, isEmpty);
      expect(await db.booksDao.allBooks(), isEmpty);
      final tracks = await db.tracksDao.tracksInFolder(await db.foldersDao.ensurePath('/books/Real'));
      expect(tracks.every((t) => t.kind == TrackKind.music && t.kindManual), isTrue);
    });
  });
}
