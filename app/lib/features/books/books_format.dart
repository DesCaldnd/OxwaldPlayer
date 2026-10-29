import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_library/oxwald_library.dart';

import '../../domain/books.dart';
import '../../l10n/l10n.dart';
import '../player/player_format.dart';

/// Book progress texts (§4.2) in the current locale.
extension BooksFormat on AppLocalizations {
  ProgressLocale get progressLocale => localeName.startsWith('ru') ? ProgressLocale.ru : ProgressLocale.en;

  /// «6 ч 12 мин».
  String bookTime(int ms) => formatRemaining(ms, locale: progressLocale);

  /// Speed for «при {speed}×»: «1,25».
  String bookSpeed(double speed) => decimalCompact(speed);

  /// Whole sentence for TalkBack / one-line display: «47% · осталось 6 ч 12 мин (при 1,25× — 4 ч 58 мин)».
  String bookProgressLine(BookProgress p) => formatBookProgress(p, locale: progressLocale);

  /// Continue card caption: «осталось 6 ч 12 мин · при 1,25× — 4 ч 58 мин» (speed part only off 1×).
  String bookRemainingCaption(BookProgress p) => p.isNormalSpeed
      ? booksRemaining(bookTime(p.remainingMs))
      : booksRemainingAtSpeed(bookTime(p.remainingMs), bookSpeed(p.speed), bookTime(p.remainingAtSpeedMs));

  /// Player card: «осталось 6 ч 12 мин (4 ч 58 мин при 1,25×)».
  String bookPlayerRemaining(BookProgress p) => p.isNormalSpeed
      ? booksRemaining(bookTime(p.remainingMs))
      : bookPlayerRemainingAtSpeed(bookTime(p.remainingMs), bookTime(p.remainingAtSpeedMs), bookSpeed(p.speed));

  /// Book tile subtitle: «9 ч 40 мин · осталось 1 ч 10 мин» / «6 ч 20 мин · не начата».
  String bookTileSubtitle(BookListItem item) {
    final b = item.book;
    final p = BookProgress.of(b);
    final duration = bookTime(b.totalMs);
    return switch (b.status) {
      BookStatus.notStarted => booksDurationNotStarted(duration),
      BookStatus.finished => booksDurationFinished(duration),
      BookStatus.listening => booksDurationRemaining(duration, bookTime(p.remainingAtSpeedMs)),
    };
  }
}
