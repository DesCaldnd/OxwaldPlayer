import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  late OxwaldDatabase db;
  late BooksDao dao;
  setUp(() => {db = openTestDb(), dao = db.booksDao});
  tearDown(() => db.close());

  Book book({String title = 'B', int updatedAt = 1, int? folderId}) => Book(
    id: 0,
    title: title,
    author: 'Au',
    folderId: folderId,
    cover: 'cv',
    totalMs: 100000,
    speed: 1.5,
    status: BookStatus.notStarted,
    positionMs: 0,
    chapterIdx: 0,
    updatedAt: updatedAt,
  );

  test('insert / byId round-trip / update / delete', () async {
    final id = await dao.insertBook(book());
    final b = (await dao.bookById(id))!;
    expect(b.title, 'B');
    expect(b.author, 'Au');
    expect(b.cover, 'cv');
    expect(b.totalMs, 100000);
    expect(b.speed, 1.5);
    expect(b.status, BookStatus.notStarted);
    expect(b.updatedAt, 1);
    expect(await dao.updateBook(b.copyWith(title: 'C')), isTrue);
    expect((await dao.bookById(id))!.title, 'C');
    expect(await dao.updateBook(const Book(id: 999, title: 'x', totalMs: 1, updatedAt: 1)), isFalse);
    expect(await dao.deleteBook(id), 1);
    expect(await dao.bookById(id), isNull);
  });

  test('bookByFolder', () async {
    final f = await db.foldersDao.ensurePath('/books/x');
    final id = await dao.insertBook(book(folderId: f));
    expect((await dao.bookByFolder(f))!.id, id);
    expect(await dao.bookByFolder(f + 1), isNull);
  });

  test('allBooks ordered by updatedAt desc, filter by status', () async {
    final a = await dao.insertBook(book(title: 'A', updatedAt: 1));
    await dao.insertBook(book(title: 'B', updatedAt: 3));
    await dao.insertBook(book(title: 'C', updatedAt: 2));
    expect((await dao.allBooks()).map((b) => b.title), ['B', 'C', 'A']);
    await dao.setStatus(a, BookStatus.finished);
    expect((await dao.allBooks(status: BookStatus.finished)).map((b) => b.title), ['A']);
  });

  test('watchBooks emits', () async {
    final exp = expectLater(dao.watchBooks().map((l) => l.length), emitsInOrder([0, 1]));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await dao.insertBook(book());
    await exp;
  });

  test('savePosition sets position, status and updatedAt', () async {
    final id = await dao.insertBook(book());
    await dao.savePosition(id, positionMs: 5000, chapterIdx: 2);
    var b = (await dao.bookById(id))!;
    expect(b.positionMs, 5000);
    expect(b.chapterIdx, 2);
    expect(b.status, BookStatus.listening);
    expect(b.updatedAt, testClock.nowMs());
    await dao.setStatus(id, BookStatus.finished);
    await dao.savePosition(id, positionMs: 6000, chapterIdx: 2);
    expect((await dao.bookById(id))!.status, BookStatus.finished);
    await dao.savePosition(id, positionMs: 0, chapterIdx: 0, status: BookStatus.notStarted);
    b = (await dao.bookById(id))!;
    expect(b.status, BookStatus.notStarted);
    expect(b.positionMs, 0);
    // Unknown book: no-op.
    await dao.savePosition(999, positionMs: 1, chapterIdx: 0);
  });

  test('setSpeed', () async {
    final id = await dao.insertBook(book());
    await dao.setSpeed(id, 2.0);
    expect((await dao.bookById(id))!.speed, 2.0);
  });

  test('setChapters replaces and orders chapters', () async {
    final id = await dao.insertBook(book());
    final tid = (await db.tracksDao.upsertAll([track('/b/1.mp3')])).single;
    await dao.setChapters(id, [
      const BookChapter(bookId: 0, idx: 1, title: 'Two', startMs: 10, endMs: 20),
      BookChapter(bookId: 0, idx: 0, title: 'One', trackId: tid, startMs: 0, endMs: 10),
    ]);
    var ch = await dao.chapters(id);
    expect(ch.map((c) => c.title), ['One', 'Two']);
    expect(ch.first.bookId, id);
    expect(ch.first.trackId, tid);
    expect(ch.last.durationMs, 10);
    await dao.setChapters(id, [const BookChapter(bookId: 0, idx: 0, title: 'Only', startMs: 0, endMs: 5)]);
    ch = await dao.chapters(id);
    expect(ch.map((c) => c.title), ['Only']);
    await db.tracksDao.upsertAll([track('/b/2.mp3')]);
    await dao.setChapters(id, [BookChapter(bookId: 0, idx: 0, title: 'T', trackId: tid, startMs: 0, endMs: 1)]);
    await db.tracksDao.deleteByIds([tid]);
    expect((await dao.chapters(id)).single.trackId, isNull);
  });

  test('bookmarks add / list / note / delete; cascade on book delete', () async {
    final id = await dao.insertBook(book());
    final b1 = await dao.addBookmark(id, 3000, note: 'later');
    final b2 = await dao.addBookmark(id, 1000);
    var list = await dao.bookmarksOf(id);
    expect(list.map((b) => b.id), [b2, b1]);
    expect(list.last.note, 'later');
    expect(list.first.note, '');
    expect(list.first.createdAt, testClock.nowMs());
    expect(list.first.bookId, id);
    await dao.updateBookmarkNote(b2, 'n');
    list = await dao.bookmarksOf(id);
    expect(list.first.note, 'n');
    expect(await dao.deleteBookmark(b1), 1);
    expect(await dao.bookmarksOf(id), hasLength(1));
    await dao.deleteBook(id);
    expect(await dao.bookmarksOf(id), isEmpty);
  });
}
