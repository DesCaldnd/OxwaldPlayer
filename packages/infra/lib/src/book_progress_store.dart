import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_library/oxwald_library.dart' as lib show BookProgress;
import 'package:oxwald_player/oxwald_player.dart';

/// [BookProgressStore] over [BooksDao.savePosition].
///
/// Status follows `BookProgress.statusFor` from the library package: ≥ 98%
/// → finished, otherwise listening. Saving position 0 never demotes a book to
/// "not started" (a started book stays listening/finished; a new one becomes
/// listening because playback began).
class DbBookProgressStore implements BookProgressStore {
  DbBookProgressStore(this.db);

  final OxwaldDatabase db;

  @override
  Future<void> save(BookProgress progress) async {
    final book = await db.booksDao.bookById(progress.bookId);
    if (book == null) return;
    final s = lib.BookProgress.statusFor(progress.positionMs, book.totalMs);
    await db.booksDao.savePosition(
      book.id,
      positionMs: progress.positionMs,
      chapterIdx: progress.chapterIdx,
      status: s == BookStatus.notStarted ? null : s,
    );
  }
}
