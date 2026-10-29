import 'dart:async';

import 'package:oxwald_core/oxwald_core.dart';

/// Saved listening point of a book (§4.2).
class BookProgress {
  const BookProgress({required this.bookId, required this.positionMs, required this.chapterIdx, required this.savedAt});

  final int bookId;

  /// Absolute position from the start of the book.
  final int positionMs;
  final int chapterIdx;

  /// ms since epoch.
  final int savedAt;

  @override
  bool operator ==(Object other) =>
      other is BookProgress &&
      other.bookId == bookId &&
      other.positionMs == positionMs &&
      other.chapterIdx == chapterIdx &&
      other.savedAt == savedAt;

  @override
  int get hashCode => Object.hash(bookId, positionMs, chapterIdx, savedAt);

  @override
  String toString() => 'BookProgress($bookId @ $positionMs ms, ch $chapterIdx)';
}

/// Persistence port (implemented by `data`: `book.position_ms`/`chapter_idx`).
abstract interface class BookProgressStore {
  Future<void> save(BookProgress progress);
}

/// Autosave policy for audiobooks (§4.2): every [interval] while playing,
/// immediately on pause, book switch and exit. Unchanged positions are not
/// rewritten.
///
/// The resume rewind itself is applied by the engine; this class only exposes
/// the configured [rewindSeconds].
class BookAutosave {
  BookAutosave({
    required BookProgressStore store,
    Clock clock = const SystemClock(),
    this.interval = const Duration(seconds: 5),
    this.rewindSeconds = 3,
  }) : _store = store,
       _clock = clock;

  final BookProgressStore _store;
  final Clock _clock;
  final Duration interval;

  /// Seconds to rewind when playback resumes after a pause (§4.2).
  final int rewindSeconds;

  int? _bookId;
  int _positionMs = 0;
  int _chapterIdx = 0;
  ({int bookId, int positionMs, int chapterIdx})? _lastSaved;
  Timer? _timer;
  Future<void> _chain = Future.value();

  bool get isPlaying => _timer != null;
  int? get bookId => _bookId;

  /// [rewindSeconds] as a duration.
  Duration get rewind => Duration(seconds: rewindSeconds);

  /// Book [bookId] starts or resumes playing at the given position.
  void playing(int bookId, {required int positionMs, int chapterIdx = 0}) {
    if (_bookId != null && _bookId != bookId) saveNow().ignore();
    _bookId = bookId;
    _set(positionMs, chapterIdx);
    _timer ??= Timer.periodic(interval, (_) => saveNow().ignore());
  }

  /// Position tick (absolute ms in the book).
  void position(int positionMs, {int? chapterIdx}) {
    if (_bookId == null) return;
    _set(positionMs, chapterIdx ?? _chapterIdx);
  }

  /// Playback paused: stops periodic saving and saves now.
  Future<void> paused({int? positionMs, int? chapterIdx}) {
    _timer?.cancel();
    _timer = null;
    if (positionMs != null) position(positionMs, chapterIdx: chapterIdx);
    return saveNow();
  }

  /// App exit / book closed: saves and forgets the book.
  Future<void> exit({int? positionMs, int? chapterIdx}) async {
    await paused(positionMs: positionMs, chapterIdx: chapterIdx);
    _bookId = null;
  }

  /// Saves the current position unless it equals the last saved one.
  /// Writes are serialized in call order.
  Future<void> saveNow() {
    final bookId = _bookId;
    if (bookId == null) return _chain;
    final snap = (bookId: bookId, positionMs: _positionMs, chapterIdx: _chapterIdx);
    if (snap == _lastSaved) return _chain;
    _lastSaved = snap;
    final progress = BookProgress(
      bookId: bookId,
      positionMs: snap.positionMs,
      chapterIdx: snap.chapterIdx,
      savedAt: _clock.nowMs(),
    );
    final write = _chain.then((_) => _store.save(progress));
    _chain = write.catchError((Object _) {
      // Failed write: allow the same position to be retried.
      if (_lastSaved == snap) _lastSaved = null;
    });
    return write;
  }

  void _set(int positionMs, int chapterIdx) {
    _positionMs = positionMs < 0 ? 0 : positionMs;
    _chapterIdx = chapterIdx;
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
  }
}
