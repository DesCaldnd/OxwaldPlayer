import 'package:oxwald_core/oxwald_core.dart';

/// Where the data of a [YearCalendar] comes from.
enum CalendarSource {
  /// Embedded constants transcribed from the Government decree (постановление Правительства РФ) for the year.
  official,

  /// Embedded constants that are not (fully) confirmed; replace with a downloaded override when one is available.
  provisional,

  /// Parsed from a downloaded/stored JSON override (e.g. xmlcalendar.ru).
  downloaded,

  /// No data for the year: Sat/Sun weekends plus the fixed holidays of Labour Code art. 112.
  fallback,
}

/// Month/day key: `month * 100 + day` (e.g. 0508 → 508 for 8 May).
int mdKey(int month, int day) => month * 100 + day;

/// Non-working public holidays of the Labour Code of the RF, art. 112 (нерабочие праздничные дни):
/// 1–6 and 8 Jan (New Year holidays), 7 Jan, 23 Feb, 8 Mar, 1 May, 9 May, 12 Jun, 4 Nov.
const Set<int> ruFixedHolidays = {101, 102, 103, 104, 105, 106, 107, 108, 223, 308, 501, 509, 612, 1104};

/// Production calendar (производственный календарь) of one year.
///
/// All sets hold [mdKey]s. Day classification (see [dayType]):
/// * [shortened] — pre-holiday working day shortened by one hour (ст. 95 ТК) → [DayType.shortened];
/// * [holidays] — non-working public holidays, also when they fall on Sat/Sun → [DayType.holiday];
/// * [daysOff] — weekdays made non-working by a transfer (перенос) or because a holiday fell on a weekend
///   → [DayType.holiday] (they belong to holiday blocks such as the May holidays);
/// * [workingWeekends] — Saturdays/Sundays made working by a transfer → [DayType.workday];
/// * any other Sat/Sun → [DayType.weekend], any other day → [DayType.workday].
class YearCalendar {
  const YearCalendar({
    required this.year,
    required this.source,
    this.holidays = ruFixedHolidays,
    this.daysOff = const {},
    this.workingWeekends = const {},
    this.shortened = const {},
    this.note = '',
  });

  /// Sat/Sun weekends plus the art. 112 holidays (no transfers known).
  const YearCalendar.fallback(this.year)
    : source = CalendarSource.fallback,
      holidays = ruFixedHolidays,
      daysOff = const {},
      workingWeekends = const {},
      shortened = const {},
      note = 'fallback: weekends + Labour Code art. 112 holidays';

  final int year;
  final CalendarSource source;
  final Set<int> holidays;
  final Set<int> daysOff;
  final Set<int> workingWeekends;
  final Set<int> shortened;

  /// Human readable provenance (decree number, URL, …).
  final String note;

  /// Classifies [date] (calendar date only; must be in [year]).
  DayType dayType(DateTime date) {
    assert(date.year == year, 'date ${date.year} outside calendar $year');
    final k = mdKey(date.month, date.day);
    if (shortened.contains(k)) return DayType.shortened;
    if (holidays.contains(k) || daysOff.contains(k)) return DayType.holiday;
    if (workingWeekends.contains(k)) return DayType.workday;
    if (date.weekday == DateTime.saturday || date.weekday == DateTime.sunday) return DayType.weekend;
    return DayType.workday;
  }

  bool isWorkingDay(DateTime date) {
    final t = dayType(date);
    return t == DayType.workday || t == DayType.shortened;
  }

  /// Number of working days (shortened ones included) in the year.
  int get workingDays {
    var n = 0;
    for (var d = DateTime.utc(year); d.year == year; d = d.add(const Duration(days: 1))) {
      if (isWorkingDay(d)) n++;
    }
    return n;
  }

  /// Norm of working hours for a 40-hour week (8 h per working day minus 1 h per shortened day).
  int get hours40 => workingDays * 8 - shortened.length;
}
