import 'package:oxwald_core/oxwald_core.dart';

import 'book_progress.dart';

/// Languages supported by [formatBookProgress].
enum ProgressLocale { ru, en }

/// "6 ч 12 мин" / "6 h 12 min", rounded to whole minutes; "<1 мин" for a
/// non-zero amount under 30 s.
String formatRemaining(int ms, {ProgressLocale locale = ProgressLocale.ru}) {
  final ru = locale == ProgressLocale.ru;
  final h = ru ? 'ч' : 'h', min = ru ? 'мин' : 'min';
  if (ms <= 0) return '0 $min';
  final total = (ms / 60000).round();
  if (total == 0) return '<1 $min';
  final hours = total ~/ 60, minutes = total % 60;
  if (hours == 0) return '$minutes $min';
  if (minutes == 0) return '$hours $h';
  return '$hours $h $minutes $min';
}

/// One-line progress label (§4.2):
/// * ru: `47% · осталось 6 ч 12 мин (при 1,25× — 4 ч 58 мин)`
/// * en: `47% · 6 h 12 min left (at 1.25× — 4 h 58 min)`
///
/// The speed part is omitted at 1×; a finished book reads «Прослушано» / "Finished".
String formatBookProgress(BookProgress p, {ProgressLocale locale = ProgressLocale.ru}) {
  final ru = locale == ProgressLocale.ru;
  if (p.status == BookStatus.finished) return ru ? 'Прослушано' : 'Finished';
  final left = formatRemaining(p.remainingMs, locale: locale);
  final head = ru ? '${p.percent}% · осталось $left' : '${p.percent}% · $left left';
  if (p.isNormalSpeed) return head;
  final speed = formatSpeed(p.speed, decimalSeparator: ru ? ',' : '.');
  final atSpeed = formatRemaining(p.remainingAtSpeedMs, locale: locale);
  return ru ? '$head (при $speed — $atSpeed)' : '$head (at $speed — $atSpeed)';
}
