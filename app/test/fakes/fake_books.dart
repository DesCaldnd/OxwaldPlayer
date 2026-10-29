import 'dart:async';

import 'package:oxwald_app/domain/books.dart';
import 'package:oxwald_core/oxwald_core.dart';

/// Demo book «Хроники Пятого легиона».
Book fakeBook(
  int id, {
  String? title,
  String author = 'Автор',
  int totalMs = 12 * 3600000,
  int positionMs = 0,
  int chapterIdx = 0,
  double speed = 1.0,
  BookStatus? status,
  int updatedAt = 0,
}) => Book(
  id: id,
  title: title ?? 'Книга $id',
  author: author,
  totalMs: totalMs,
  positionMs: positionMs,
  chapterIdx: chapterIdx,
  speed: speed,
  status: status ?? (positionMs <= 0 ? BookStatus.notStarted : BookStatus.listening),
  updatedAt: updatedAt,
);

/// [count] chapters of [bookId] splitting [totalMs] evenly (one file each), titled «Глава N».
List<BookChapter> fakeChapters(int bookId, {int count = 40, int totalMs = 12 * 3600000}) {
  final each = totalMs ~/ count;
  return [
    for (var i = 0; i < count; i++)
      BookChapter(
        bookId: bookId,
        idx: i,
        title: 'Глава ${i + 1}',
        trackId: bookId * 1000 + i,
        startMs: 0,
        endMs: i == count - 1 ? totalMs - each * (count - 1) : each,
      ),
  ];
}

/// One recorded call on a books fake.
class BooksCall {
  const BooksCall(this.method, [this.args = const {}]);

  final String method;
  final Map<String, Object?> args;

  @override
  String toString() => 'BooksCall($method, $args)';
}

/// In-memory [BooksRepository]: books, chapters and bookmarks that tests seed and the UI changes;
/// every mutating call is recorded in [calls].
class FakeBooksRepository implements BooksRepository {
  FakeBooksRepository({List<BookListItem> books = const [], Map<int, List<BookChapter>> chapters = const {}})
    : _books = [...books],
      _chapters = {...chapters};

  /// Books with [fakeChapters] (chapter count taken from [chapterCount]).
  factory FakeBooksRepository.of(List<Book> books, {int chapterCount = 40}) => FakeBooksRepository(
    books: [for (final b in books) BookListItem(book: b, chapterCount: chapterCount)],
    chapters: {for (final b in books) b.id: fakeChapters(b.id, count: chapterCount, totalMs: b.totalMs)},
  );

  final List<BookListItem> _books;
  final Map<int, List<BookChapter>> _chapters;
  final Map<int, List<Bookmark>> _bookmarks = {};
  final _changes = StreamController<void>.broadcast();
  var _nextBookmarkId = 1;

  final List<BooksCall> calls = [];
  List<String> get methods => [for (final c in calls) c.method];
  BooksCall? lastOf(String method) => calls.lastWhere((c) => c.method == method, orElse: () => const BooksCall(''));

  List<BookListItem> get books => List.unmodifiable(_books);
  List<Bookmark> bookmarksOf(int bookId) => List.unmodifiable(_bookmarks[bookId] ?? const <Bookmark>[]);

  /// Replaces a book (e.g. new position) and notifies watchers.
  void put(BookListItem item) {
    final i = _books.indexWhere((b) => b.id == item.id);
    if (i < 0) {
      _books.add(item);
    } else {
      _books[i] = item;
    }
    _changes.add(null);
  }

  void seedBookmarks(int bookId, List<Bookmark> marks) {
    _bookmarks[bookId] = [...marks];
    _changes.add(null);
  }

  Stream<T> _watch<T>(T Function() read) => Stream<T>.multi((c) {
    c.add(read());
    final sub = _changes.stream.listen((_) => c.add(read()));
    c.onCancel = sub.cancel;
  });

  @override
  Stream<List<BookListItem>> watchBooks() => _watch(() => List.of(_books));

  @override
  Stream<BookListItem?> watchBook(int bookId) => _watch(() {
    for (final b in _books) {
      if (b.id == bookId) return b;
    }
    return null;
  });

  @override
  Future<List<BookChapter>> chapters(int bookId) async => List.of(_chapters[bookId] ?? const <BookChapter>[]);

  @override
  Stream<List<Bookmark>> watchBookmarks(int bookId) =>
      _watch(() => [...?_bookmarks[bookId]]..sort((a, b) => a.positionMs.compareTo(b.positionMs)));

  @override
  Future<Bookmark> addBookmark(int bookId, int positionMs, {String note = ''}) async {
    calls.add(BooksCall('addBookmark', {'bookId': bookId, 'positionMs': positionMs, 'note': note}));
    final mark = Bookmark(id: _nextBookmarkId++, bookId: bookId, positionMs: positionMs, note: note, createdAt: 0);
    (_bookmarks[bookId] ??= []).add(mark);
    _changes.add(null);
    return mark;
  }

  @override
  Future<void> deleteBookmark(int bookmarkId) async {
    calls.add(BooksCall('deleteBookmark', {'id': bookmarkId}));
    for (final list in _bookmarks.values) {
      list.removeWhere((m) => m.id == bookmarkId);
    }
    _changes.add(null);
  }

  @override
  Future<void> setStatus(int bookId, BookStatus status) async {
    calls.add(BooksCall('setStatus', {'bookId': bookId, 'status': status}));
    final i = _books.indexWhere((b) => b.id == bookId);
    if (i < 0) return;
    final b = _books[i].book;
    final pos = switch (status) {
      BookStatus.notStarted => 0,
      BookStatus.finished => b.totalMs,
      BookStatus.listening => b.positionMs,
    };
    put(
      BookListItem(
        book: b.copyWith(status: status, positionMs: pos),
        chapterCount: _books[i].chapterCount,
      ),
    );
  }

  @override
  Future<void> markAsMusic(int bookId) async {
    calls.add(BooksCall('markAsMusic', {'bookId': bookId}));
    _books.removeWhere((b) => b.id == bookId);
    _changes.add(null);
  }

  @override
  Future<void> deleteBook(int bookId) async {
    calls.add(BooksCall('deleteBook', {'bookId': bookId}));
    _books.removeWhere((b) => b.id == bookId);
    _changes.add(null);
  }

  Future<void> dispose() => _changes.close();
}

/// [BookPlayback] that records calls and keeps a [BookPlaybackState] tests drive via [emit].
class FakeBookPlayback implements BookPlayback {
  FakeBookPlayback({BookPlaybackState? initial}) : _state = initial;

  BookPlaybackState? _state;
  final _controller = StreamController<BookPlaybackState?>.broadcast();

  final List<BooksCall> calls = [];
  List<String> get methods => [for (final c in calls) c.method];
  BooksCall? lastOf(String method) => calls.lastWhere((c) => c.method == method, orElse: () => const BooksCall(''));

  void emit(BookPlaybackState? state) {
    _state = state;
    _controller.add(state);
  }

  @override
  Stream<BookPlaybackState?> get states => _controller.stream;

  @override
  BookPlaybackState? get state => _state;

  @override
  Future<void> playBook(int bookId, {int? fromChapter, int? positionMs}) async =>
      calls.add(BooksCall('playBook', {'bookId': bookId, 'fromChapter': fromChapter, 'positionMs': positionMs}));

  @override
  Future<void> seekBook(int positionMs) async => calls.add(BooksCall('seekBook', {'positionMs': positionMs}));

  @override
  Future<void> skipBack() async => calls.add(const BooksCall('skipBack'));

  @override
  Future<void> skipForward() async => calls.add(const BooksCall('skipForward'));

  Future<void> dispose() => _controller.close();
}
