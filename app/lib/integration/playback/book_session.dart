import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_library/oxwald_library.dart' show BookTimeline;
import 'package:oxwald_player/oxwald_player.dart';

/// The book currently in the queue: its chapters (one queue item each) on a single time axis.
///
/// Chapter indices here are positions in [chapters] (sorted by `idx`, chapters without a file
/// dropped), and they are what is saved as the book's `chapter_idx`.
class BookSession {
  BookSession(this.book, Iterable<BookChapter> chapters)
    : chapters = List.unmodifiable([...chapters]..sort((a, b) => a.idx.compareTo(b.idx))),
      timeline = BookTimeline.fromChapters(chapters);

  final Book book;
  final List<BookChapter> chapters;
  final BookTimeline timeline;
  final List<int> _uids = [];
  final Map<int, int> _chapterOfUid = {};

  int get bookId => book.id;

  /// Queue item uids by chapter index.
  List<int> get uids => List.unmodifiable(_uids);

  /// Binds chapter i to `uids[i]`. False (nothing bound) when the counts differ.
  bool bind(List<int> uids) {
    if (uids.length != chapters.length) return false;
    _uids
      ..clear()
      ..addAll(uids);
    _chapterOfUid
      ..clear()
      ..addAll({for (var i = 0; i < uids.length; i++) uids[i]: i});
    return true;
  }

  void bindItems(List<QueueItem> items) => bind([for (final i in items) i.uid]);

  /// Chapter index of queue item [uid], null for items that are not chapters of this book.
  int? chapterOf(int? uid) => uid == null ? null : _chapterOfUid[uid];

  BookChapter? chapterOfItem(int? uid) {
    final i = chapterOf(uid);
    return i == null ? null : chapters[i];
  }

  /// Absolute book position of [msInChapter] inside chapter [idx].
  int absolute(int idx, int msInChapter) => timeline.toAbsolute(idx, msInChapter);

  /// Engine clip of [chapter] in a file of [fileDurationMs]: null end when it runs to the end of the file.
  static int? clipEnd(BookChapter chapter, int fileDurationMs) =>
      chapter.startMs == 0 && chapter.endMs >= fileDurationMs ? null : chapter.endMs;
}
