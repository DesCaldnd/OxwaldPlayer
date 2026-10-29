import 'dart:async';

import 'package:drift/drift.dart' show ResultSetImplementation, TableUpdateQuery, countAll;
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_library/oxwald_library.dart' show embeddedCoverRef;

import '../../domain/books.dart';

/// [BooksRepository] over the database. Streams re-emit whenever the books, chapters or bookmarks change.
class DbBooksRepository implements BooksRepository {
  DbBooksRepository(this._db);

  final OxwaldDatabase _db;

  BooksDao get _books => _db.booksDao;

  /// [load] now and after every write to the given tables (latest-wins, never overlapping).
  Stream<T> _watch<T>(Future<T> Function() load, List<ResultSetImplementation<dynamic, dynamic>> tables) {
    late StreamController<T> out;
    StreamSubscription<Object?>? sub;
    var running = false;
    var again = false;
    Future<void> run() async {
      if (running) {
        again = true;
        return;
      }
      running = true;
      try {
        do {
          again = false;
          final value = await load();
          if (!out.isClosed) out.add(value);
        } while (again);
      } finally {
        running = false;
      }
    }

    out = StreamController<T>(
      onListen: () {
        sub = _db.tableUpdates(TableUpdateQuery.onAllTables(tables)).listen((_) => unawaited(run()));
        unawaited(run());
      },
      onCancel: () => sub?.cancel(),
    );
    return out.stream;
  }

  Future<List<BookListItem>> _loadAll() async {
    final books = await _books.allBooks();
    final counts = await _chapterCounts();
    return [
      for (final b in books)
        BookListItem(book: b, chapterCount: counts[b.id] ?? 0, coverAudioPath: await _coverAudioPath(b)),
    ];
  }

  /// First chapter's file of a book whose cover is the picture embedded in its audio.
  Future<String?> _coverAudioPath(Book book) async {
    if (book.cover != embeddedCoverRef) return null;
    final id = (await _books.chapters(book.id)).map((c) => c.trackId).whereType<int>().firstOrNull;
    return id == null ? null : (await _db.tracksDao.byId(id))?.path;
  }

  Future<Map<int, int>> _chapterCounts() async {
    final count = countAll();
    final rows =
        await (_db.selectOnly(_db.bookChapters)
              ..addColumns([_db.bookChapters.bookId, count])
              ..groupBy([_db.bookChapters.bookId]))
            .get();
    return {for (final r in rows) r.read(_db.bookChapters.bookId)!: r.read(count)!};
  }

  @override
  Stream<List<BookListItem>> watchBooks() => _watch(_loadAll, [_db.books, _db.bookChapters]);

  @override
  Stream<BookListItem?> watchBook(int bookId) => _watch<BookListItem?>(() async {
    final book = await _books.bookById(bookId);
    if (book == null) return null;
    return BookListItem(
      book: book,
      chapterCount: (await _books.chapters(bookId)).length,
      coverAudioPath: await _coverAudioPath(book),
    );
  }, [_db.books, _db.bookChapters]);

  @override
  Future<List<BookChapter>> chapters(int bookId) => _books.chapters(bookId);

  @override
  Stream<List<Bookmark>> watchBookmarks(int bookId) => _watch(() => _books.bookmarksOf(bookId), [_db.bookmarks]);

  @override
  Future<Bookmark> addBookmark(int bookId, int positionMs, {String note = ''}) async {
    final id = await _books.addBookmark(bookId, positionMs, note: note);
    return (await _books.bookmarksOf(bookId)).firstWhere((b) => b.id == id);
  }

  @override
  Future<void> deleteBookmark(int bookmarkId) async {
    await _books.deleteBookmark(bookmarkId);
  }

  @override
  Future<void> setStatus(int bookId, BookStatus status) => _db.transaction(() async {
    final book = await _books.bookById(bookId);
    if (book == null) return;
    switch (status) {
      case BookStatus.notStarted:
        await _books.savePosition(bookId, positionMs: 0, chapterIdx: 0, status: status);
      case BookStatus.finished:
        final count = (await _books.chapters(bookId)).length;
        await _books.savePosition(
          bookId,
          positionMs: book.totalMs,
          chapterIdx: count > 0 ? count - 1 : 0,
          status: status,
        );
      case BookStatus.listening:
        await _books.setStatus(bookId, status);
    }
  });

  @override
  Future<void> markAsMusic(int bookId) => _db.transaction(() async {
    final book = await _books.bookById(bookId);
    if (book == null) return;
    final ids = <int>{for (final c in await _books.chapters(bookId)) ?c.trackId};
    final folder = book.folderId;
    if (folder != null) ids.addAll([for (final t in await _db.tracksDao.tracksInFolder(folder)) t.id]);
    if (ids.isNotEmpty) await _db.tracksDao.setKindManual(ids.toList(), TrackKind.music);
    await _books.deleteBook(bookId);
  });

  @override
  Future<void> deleteBook(int bookId) async {
    await _books.deleteBook(bookId);
  }
}
