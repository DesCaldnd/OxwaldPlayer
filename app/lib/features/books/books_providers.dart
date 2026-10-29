import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_library/oxwald_library.dart';

import '../../domain/providers.dart';

/// All books with progress (Books tab).
final booksListProvider = StreamProvider<List<BookListItem>>((ref) => ref.watch(booksRepositoryProvider).watchBooks());

/// One book, null when it is gone.
final bookItemProvider = StreamProvider.family<BookListItem?, int>(
  (ref, id) => ref.watch(booksRepositoryProvider).watchBook(id),
);

/// Chapters of a book (ordered by idx).
final bookChaptersProvider = FutureProvider.family<List<BookChapter>, int>(
  (ref, id) => ref.watch(booksRepositoryProvider).chapters(id),
);

/// Bookmarks of a book (ordered by position).
final bookmarksProvider = StreamProvider.family<List<Bookmark>, int>(
  (ref, id) => ref.watch(booksRepositoryProvider).watchBookmarks(id),
);

/// Live state of the playing book: the current value right away, then every update.
final bookPlaybackStateProvider = StreamProvider<BookPlaybackState?>((ref) {
  final playback = ref.watch(bookPlaybackProvider);
  return Stream<BookPlaybackState?>.multi((c) {
    c.add(playback.state);
    final sub = playback.states.listen(c.addSync, onError: c.addErrorSync, onDone: c.closeSync);
    c.onCancel = sub.cancel;
  });
});

/// Status filter chip of the Books tab.
final booksFilterProvider = NotifierProvider<BooksFilterNotifier, BookStatus>(BooksFilterNotifier.new);

class BooksFilterNotifier extends Notifier<BookStatus> {
  @override
  BookStatus build() => BookStatus.listening;

  // ignore: use_setters_to_change_properties
  void select(BookStatus status) => state = status;
}

/// The «Продолжить» book: the most recently listened book that is in progress.
BookListItem? continueBook(List<BookListItem> books) {
  final byId = {for (final b in books) b.id: b};
  final sorted = sortForContinue([for (final b in books) b.book]);
  if (sorted.isEmpty || sorted.first.status != BookStatus.listening) return null;
  return byId[sorted.first.id];
}

/// Everything the book player shows, merged from the saved book and the live playback state.
class BookView {
  BookView({required this.item, required List<BookChapter> chapters, BookPlaybackState? live})
    : chapters = List.unmodifiable([...chapters]..sort((a, b) => a.idx.compareTo(b.idx))),
      live = live != null && live.bookId == item.id ? live : null {
    timeline = this.chapters.isEmpty ? BookTimeline([item.book.totalMs]) : BookTimeline.fromChapters(this.chapters);
  }

  final BookListItem item;
  final List<BookChapter> chapters;

  /// Live state when this book is the one loaded in the player.
  final BookPlaybackState? live;
  late final BookTimeline timeline;

  Book get book => item.book;
  int get bookId => item.id;
  bool get active => live != null;
  bool get playing => live?.playing ?? false;

  int get totalMs {
    final t = live?.totalMs ?? 0;
    if (t > 0) return t;
    return timeline.totalMs > 0 ? timeline.totalMs : book.totalMs;
  }

  int get positionMs => (live?.positionMs ?? book.positionMs).clamp(0, totalMs);
  double get speed => live?.speed ?? book.speed;
  int get skipBackSec => live?.skipBackSec ?? 15;
  int get skipForwardSec => live?.skipForwardSec ?? 30;

  ChapterPosition get chapterPosition => timeline.fromAbsolute(positionMs);
  int get chapterIdx => chapterPosition.chapterIdx;
  int get chapterCount => timeline.chapterCount;
  int get chapterStartMs => timeline.chapterStartMs(chapterIdx);
  int get chapterDurationMs => timeline.chapterDurationMs(chapterIdx);
  BookChapter? get chapter => chapterIdx < chapters.length ? chapters[chapterIdx] : null;

  BookProgress get progress => BookProgress(positionMs: positionMs, totalMs: totalMs, speed: speed);

  /// Chapter of an absolute position.
  int chapterOf(int absMs) => timeline.fromAbsolute(absMs).chapterIdx;
}

/// [BookView] of a book: null while it loads or when it is gone.
final bookViewProvider = Provider.family<BookView?, int>((ref, id) {
  final item = ref.watch(bookItemProvider(id)).value;
  if (item == null) return null;
  final chapters = ref.watch(bookChaptersProvider(id)).value ?? const <BookChapter>[];
  final live = ref.watch(bookPlaybackStateProvider).value;
  return BookView(item: item, chapters: chapters, live: live);
});
