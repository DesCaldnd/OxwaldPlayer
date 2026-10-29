import 'package:oxwald_core/oxwald_core.dart';

import 'book_draft.dart';

/// A position expressed as (chapter, offset inside the chapter).
class ChapterPosition {
  const ChapterPosition(this.chapterIdx, this.msInChapter);

  /// Index into the timeline's chapter list (0-based).
  final int chapterIdx;
  final int msInChapter;

  @override
  bool operator ==(Object other) =>
      other is ChapterPosition && other.chapterIdx == chapterIdx && other.msInChapter == msInChapter;

  @override
  int get hashCode => Object.hash(chapterIdx, msInChapter);

  @override
  String toString() => 'ChapterPosition($chapterIdx, $msInChapter)';
}

/// Chapter layout of a book on a single absolute time axis (§4.2).
///
/// All conversions clamp to `[0, totalMs]`, so navigation never leaves the book.
class BookTimeline {
  BookTimeline(List<int> chapterDurationsMs)
    : _durations = List.unmodifiable([for (final d in chapterDurationsMs) d < 0 ? 0 : d]),
      _starts = _prefix(chapterDurationsMs);

  /// From core chapters (ordered by `idx`).
  factory BookTimeline.fromChapters(Iterable<BookChapter> chapters) {
    final sorted = [...chapters]..sort((a, b) => a.idx.compareTo(b.idx));
    return BookTimeline([for (final c in sorted) c.durationMs]);
  }

  /// From classifier output.
  factory BookTimeline.fromDraft(BookDraft draft) => BookTimeline([for (final c in draft.chapters) c.durationMs]);

  static const defaultResumeRewindSeconds = 3;
  static const skipBackMs = -15000;
  static const skipForwardMs = 30000;

  final List<int> _durations;
  final List<int> _starts;

  static List<int> _prefix(List<int> d) {
    final out = <int>[];
    var acc = 0;
    for (final x in d) {
      out.add(acc);
      acc += x < 0 ? 0 : x;
    }
    return List.unmodifiable(out);
  }

  int get chapterCount => _durations.length;
  int get totalMs => _durations.isEmpty ? 0 : _starts.last + _durations.last;
  int chapterStartMs(int idx) => _starts[idx];
  int chapterDurationMs(int idx) => _durations[idx];

  int clamp(int absMs) => absMs.clamp(0, totalMs);

  /// (chapter, ms in chapter) → absolute ms. Out-of-range chapter indices and
  /// offsets are clamped.
  int toAbsolute(int chapterIdx, int msInChapter) {
    if (_durations.isEmpty) return 0;
    final i = chapterIdx.clamp(0, chapterCount - 1);
    return _starts[i] + msInChapter.clamp(0, _durations[i]);
  }

  int positionToAbsolute(ChapterPosition p) => toAbsolute(p.chapterIdx, p.msInChapter);

  /// Absolute ms → (chapter, ms in chapter). A chapter boundary belongs to the
  /// next non-empty chapter; the very end maps to the end of the last chapter.
  ChapterPosition fromAbsolute(int absMs) {
    if (_durations.isEmpty) return const ChapterPosition(0, 0);
    final abs = clamp(absMs);
    if (abs >= totalMs) return ChapterPosition(chapterCount - 1, _durations.last);
    // Largest i with start <= abs; skips zero-length chapters at the boundary.
    var lo = 0, hi = chapterCount - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (_starts[mid] <= abs) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return ChapterPosition(lo, abs - _starts[lo]);
  }

  /// Moves by [deltaMs] on the absolute axis, crossing chapter boundaries.
  int skipAbsolute(int absMs, int deltaMs) => clamp(clamp(absMs) + deltaMs);

  ChapterPosition skip(ChapterPosition from, int deltaMs) =>
      fromAbsolute(skipAbsolute(positionToAbsolute(from), deltaMs));

  ChapterPosition skipBack(ChapterPosition from) => skip(from, skipBackMs);
  ChapterPosition skipForward(ChapterPosition from) => skip(from, skipForwardMs);

  /// Where to resume after a pause: [rewindSeconds] earlier, clamped at 0
  /// (may land in the previous chapter).
  int resumeAbsolute(int absMs, {int rewindSeconds = defaultResumeRewindSeconds}) =>
      skipAbsolute(absMs, -rewindSeconds * 1000);

  ChapterPosition resumePosition(ChapterPosition from, {int rewindSeconds = defaultResumeRewindSeconds}) =>
      fromAbsolute(resumeAbsolute(positionToAbsolute(from), rewindSeconds: rewindSeconds));
}

/// Progress numbers for display (§4.2): percent and remaining time at speed.
class BookProgress {
  const BookProgress({required this.positionMs, required this.totalMs, this.speed = 1.0});

  factory BookProgress.of(Book book) =>
      BookProgress(positionMs: book.positionMs, totalMs: book.totalMs, speed: book.speed);

  /// Share of the book from which it counts as finished.
  static const finishedFraction = 0.98;

  final int positionMs;
  final int totalMs;
  final double speed;

  double get fraction => totalMs <= 0 ? 0 : (positionMs / totalMs).clamp(0.0, 1.0);

  /// Whole percent, rounded down (so 99.6% is not shown as 100%).
  int get percent => (fraction * 100 + 1e-9).floor();

  BookStatus get status => statusFor(positionMs, totalMs);

  /// Remaining book time at 1×.
  int get remainingMs => totalMs <= 0 ? 0 : (totalMs - positionMs).clamp(0, totalMs);

  /// Remaining wall-clock time at [speed].
  int get remainingAtSpeedMs => speed <= 0 ? remainingMs : (remainingMs / speed).round();

  bool get isNormalSpeed => (speed - 1.0).abs() < 1e-9;

  /// notStarted at 0, finished at ≥ 98%, listening otherwise.
  static BookStatus statusFor(int positionMs, int totalMs) {
    if (totalMs <= 0 || positionMs <= 0) return BookStatus.notStarted;
    if (positionMs / totalMs >= finishedFraction) return BookStatus.finished;
    return BookStatus.listening;
  }
}

/// Order for the "Continue" shelf: listening (most recently updated first),
/// then not started, then finished; ties by updatedAt desc, title, id.
List<Book> sortForContinue(Iterable<Book> books) {
  int rank(BookStatus s) => switch (s) {
    BookStatus.listening => 0,
    BookStatus.notStarted => 1,
    BookStatus.finished => 2,
  };
  return [...books]..sort((a, b) {
    var c = rank(a.status).compareTo(rank(b.status));
    if (c == 0) c = b.updatedAt.compareTo(a.updatedAt);
    if (c == 0) c = naturalCompare(a.title, b.title);
    if (c == 0) c = a.id.compareTo(b.id);
    return c;
  });
}
