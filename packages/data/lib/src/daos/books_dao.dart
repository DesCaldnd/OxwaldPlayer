import 'package:drift/drift.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../database.dart';
import '../mappers.dart';
import '../tables.dart';

part 'books_dao.g.dart';

@DriftAccessor(tables: [Books, BookChapters, Bookmarks])
class BooksDao extends DatabaseAccessor<OxwaldDatabase> with _$BooksDaoMixin {
  BooksDao(super.attachedDatabase);

  int get _now => attachedDatabase.clock.nowMs();

  /// Inserts [book] (id assigned when `book.id <= 0`). Returns the id.
  Future<int> insertBook(Book book) =>
      into(books).insert(book.toCompanion());

  /// Replaces all columns of `book.id`. Returns false when no such book.
  Future<bool> updateBook(Book book) async =>
      await (update(books)..where((b) => b.id.equals(book.id))).write(
        book.toCompanion().copyWith(id: const Value.absent()),
      ) >
      0;

  /// Deletes the book with its chapters and bookmarks.
  Future<int> deleteBook(int id) =>
      (delete(books)..where((b) => b.id.equals(id))).go();

  Future<Book?> bookById(int id) async => (await (select(
    books,
  )..where((b) => b.id.equals(id))).getSingleOrNull())?.toModel();

  Future<Book?> bookByFolder(int folderId) async => (await (select(books)
            ..where((b) => b.folderId.equals(folderId))
            ..limit(1))
          .getSingleOrNull())
      ?.toModel();

  SimpleSelectStatement<$BooksTable, BookRow> _booksQuery(BookStatus? status) =>
      select(books)
        ..where(
          (b) => status == null
              ? const Constant(true)
              : b.status.equalsValue(status),
        )
        ..orderBy([
          (b) => OrderingTerm.desc(b.updatedAt),
          (b) => OrderingTerm.asc(b.title),
        ]);

  /// Books, most recently updated first; optionally of one [status].
  Future<List<Book>> allBooks({BookStatus? status}) async =>
      (await _booksQuery(status).get()).map((r) => r.toModel()).toList();

  Stream<List<Book>> watchBooks({BookStatus? status}) => _booksQuery(
    status,
  ).watch().map((rows) => rows.map((r) => r.toModel()).toList());

  /// Saves the listening position; `updated_at` = now. When [status] is
  /// omitted a `notStarted` book becomes `listening`.
  Future<void> savePosition(
    int bookId, {
    required int positionMs,
    required int chapterIdx,
    BookStatus? status,
  }) => transaction(() async {
    final book = await bookById(bookId);
    if (book == null) return;
    final s =
        status ??
        (book.status == BookStatus.notStarted ? BookStatus.listening : null);
    await (update(books)..where((b) => b.id.equals(bookId))).write(
      BooksCompanion(
        positionMs: Value(positionMs),
        chapterIdx: Value(chapterIdx),
        status: s == null ? const Value.absent() : Value(s),
        updatedAt: Value(_now),
      ),
    );
  });

  Future<void> setSpeed(int bookId, double speed) =>
      (update(books)..where((b) => b.id.equals(bookId))).write(
        BooksCompanion(speed: Value(speed), updatedAt: Value(_now)),
      );

  Future<void> setStatus(int bookId, BookStatus status) =>
      (update(books)..where((b) => b.id.equals(bookId))).write(
        BooksCompanion(status: Value(status), updatedAt: Value(_now)),
      );

  /// Replaces all chapters of [bookId] with [chapters] (their `bookId` is
  /// ignored).
  Future<void> setChapters(int bookId, List<BookChapter> chapters) =>
      transaction(() async {
        await (delete(bookChapters)..where((c) => c.bookId.equals(bookId))).go();
        await batch((b) {
          b.insertAll(bookChapters, [
            for (final c in chapters)
              BookChaptersCompanion.insert(
                bookId: bookId,
                idx: c.idx,
                title: c.title,
                trackId: Value(c.trackId),
                startMs: c.startMs,
                endMs: c.endMs,
              ),
          ]);
        });
      });

  Future<List<BookChapter>> chapters(int bookId) async =>
      (await (select(bookChapters)
                ..where((c) => c.bookId.equals(bookId))
                ..orderBy([(c) => OrderingTerm.asc(c.idx)]))
              .get())
          .map((r) => r.toModel())
          .toList();

  Future<int> addBookmark(int bookId, int positionMs, {String note = ''}) =>
      into(bookmarks).insert(
        BookmarksCompanion.insert(
          bookId: bookId,
          positionMs: positionMs,
          note: Value(note),
          createdAt: _now,
        ),
      );

  /// Bookmarks of [bookId] by position.
  Future<List<Bookmark>> bookmarksOf(int bookId) async =>
      (await (select(bookmarks)
                ..where((b) => b.bookId.equals(bookId))
                ..orderBy([
                  (b) => OrderingTerm.asc(b.positionMs),
                  (b) => OrderingTerm.asc(b.id),
                ]))
              .get())
          .map((r) => r.toModel())
          .toList();

  Future<void> updateBookmarkNote(int id, String note) =>
      (update(bookmarks)..where(
            (b) => b.id.equals(id),
          ))
          .write(BookmarksCompanion(note: Value(note)));

  Future<int> deleteBookmark(int id) =>
      (delete(bookmarks)..where((b) => b.id.equals(id))).go();
}
