import 'package:oxwald_core/oxwald_core.dart';

/// A book with the numbers the Books tab needs (§4.2).
class BookListItem {
  const BookListItem({required this.book, this.chapterCount = 0, this.coverAudioPath});

  /// Title, author, cover, total, speed, status, absolute position, chapter index.
  final Book book;

  /// Number of chapters (files or M4B chapters); 0 when unknown.
  final int chapterCount;

  /// Audio file of the book's first chapter: where an `embedded` [Book.cover] is extracted from.
  final String? coverAudioPath;

  int get id => book.id;
  BookStatus get status => book.status;
}

/// Read/write access to audiobooks for UI (implemented in app/lib/integration over the DB).
abstract interface class BooksRepository {
  /// All books with progress and status; re-emits on every change.
  Stream<List<BookListItem>> watchBooks();

  /// One book (null when it is gone, e.g. after «Это музыка» or delete).
  Stream<BookListItem?> watchBook(int bookId);

  /// Chapters ordered by `idx`.
  Future<List<BookChapter>> chapters(int bookId);

  /// Bookmarks of [bookId], ordered by position.
  Stream<List<Bookmark>> watchBookmarks(int bookId);

  /// Adds a bookmark at absolute [positionMs] with an optional [note].
  Future<Bookmark> addBookmark(int bookId, int positionMs, {String note = ''});
  Future<void> deleteBookmark(int bookmarkId);

  /// notStarted resets the position to 0; finished moves it to the end; listening keeps it.
  Future<void> setStatus(int bookId, BookStatus status);

  /// Manual «Это музыка»: the book's tracks become music (`kindManual`) and the book disappears.
  Future<void> markAsMusic(int bookId);

  /// Deletes the book's files (platform confirmation may be shown) and its DB rows.
  Future<void> deleteBook(int bookId);
}

/// Where the playing book is (absolute axis from the start of the book).
class BookPlaybackState {
  const BookPlaybackState({
    required this.bookId,
    required this.chapterIdx,
    required this.positionMs,
    required this.totalMs,
    this.speed = 1.0,
    this.playing = false,
    this.skipBackSec = 15,
    this.skipForwardSec = 30,
  });

  final int bookId;

  /// Index into [BooksRepository.chapters] of the loaded chapter.
  final int chapterIdx;

  /// Absolute position in the book.
  final int positionMs;
  final int totalMs;

  /// The book's own speed.
  final double speed;
  final bool playing;

  /// Settings `books.skip_back_sec` / `books.skip_forward_sec` (button labels).
  final int skipBackSec;
  final int skipForwardSec;
}

/// Book-specific playback commands (implemented over PlaybackService). Play/pause, speed and the
/// sleep timer go through [PlaybackFacade] as for music.
abstract interface class BookPlayback {
  /// Null while no book is loaded (music playing or nothing).
  Stream<BookPlaybackState?> get states;
  BookPlaybackState? get state;

  /// Plays [bookId] from its saved position (with the resume rewind), or [positionMs] into
  /// chapter [fromChapter].
  Future<void> playBook(int bookId, {int? fromChapter, int? positionMs});

  /// Moves to absolute [positionMs] of the playing book (may load another chapter).
  Future<void> seekBook(int positionMs);

  /// Back / forward by the settings values, across chapter boundaries.
  Future<void> skipBack();
  Future<void> skipForward();
}
