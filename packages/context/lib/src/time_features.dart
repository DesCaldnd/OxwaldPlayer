import 'dart:math' as math;

import 'package:oxwald_core/oxwald_core.dart';

/// Hour boundaries of the [DayPart]s (local time, §8.4).
///
/// Defaults: night 0–5, morning 6–11, day 12–17, evening 18–23. Each value is the first hour of the part; night
/// covers `[nightStart, 24) ∪ [0, morningStart)`, so `nightStart = 23` moves 23:00 into the night.
class DayPartBoundaries {
  const DayPartBoundaries({this.morningStart = 6, this.dayStart = 12, this.eveningStart = 18, this.nightStart = 24})
    : assert(0 < morningStart && morningStart < dayStart && dayStart < eveningStart && eveningStart < nightStart),
      assert(nightStart <= 24);

  final int morningStart;
  final int dayStart;
  final int eveningStart;

  /// First night hour in the evening; 24 means "midnight".
  final int nightStart;

  DayPart of(int hour) {
    final h = hour % 24;
    if (h < morningStart || h >= nightStart) return DayPart.night;
    if (h < dayStart) return DayPart.morning;
    if (h < eveningStart) return DayPart.day;
    return DayPart.evening;
  }
}

/// A (sin, cos) pair of a cyclic feature.
typedef Cyclic = ({double sin, double cos});

Cyclic _cyclic(double fraction) {
  final a = 2 * math.pi * fraction;
  return (sin: math.sin(a), cos: math.cos(a));
}

/// Hour of day on the unit circle: `2π·(hour + minute/60)/24`. 23:00 and 00:00 end up close together.
Cyclic hourCyclic(int hour, [int minute = 0]) => _cyclic(((hour % 24) + minute / 60) / 24);

/// Meteorological season, Northern hemisphere: Dec–Feb winter, Mar–May spring, Jun–Aug summer, Sep–Nov autumn.
Season seasonOf(DateTime date) => switch (date.month) {
  12 || 1 || 2 => Season.winter,
  3 || 4 || 5 => Season.spring,
  6 || 7 || 8 => Season.summer,
  _ => Season.autumn,
};

bool isLeapYear(int year) => year % 4 == 0 && (year % 100 != 0 || year % 400 == 0);

int daysInYear(int year) => isLeapYear(year) ? 366 : 365;

/// 1-based day of year (1..366) of the calendar date of [date] (time and zone ignored).
int dayOfYear(DateTime date) {
  final d = DateTime.utc(date.year, date.month, date.day);
  return d.difference(DateTime.utc(date.year)).inDays + 1;
}

/// Day of year on the unit circle: `2π·(doy − 1)/daysInYear`, so 31 Dec and 1 Jan are neighbours.
Cyclic dayOfYearCyclic(int dayOfYear, {int yearLength = 365}) => _cyclic((dayOfYear - 1) / yearLength);
