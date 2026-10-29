import 'dart:convert';

import 'year_calendar.dart';

/// URL of the xmlcalendar.ru JSON production calendar for [year].
Uri xmlCalendarUri(int year, {String country = 'ru'}) =>
    Uri.parse('https://xmlcalendar.ru/data/$country/$year/calendar.json');

/// URL of the isdayoff.ru year dump (one digit per day, `pre=1` marks shortened days with `2`).
Uri isDayOffUri(int year) => Uri.parse('https://isdayoff.ru/api/getdata?year=$year&pre=1');

int _daysInMonth(int year, int month) => DateTime.utc(year, month + 1, 0).day;

YearCalendar _build(int year, Set<int> nonWorking, Set<int> shortened, String note) {
  final holidays = <int>{};
  final daysOff = <int>{};
  final workingWeekends = <int>{};
  for (var d = DateTime.utc(year); d.year == year; d = d.add(const Duration(days: 1))) {
    final k = mdKey(d.month, d.day);
    final weekend = d.weekday == DateTime.saturday || d.weekday == DateTime.sunday;
    if (nonWorking.contains(k)) {
      if (ruFixedHolidays.contains(k)) {
        holidays.add(k);
      } else if (!weekend) {
        daysOff.add(k);
      }
    } else if (weekend) {
      workingWeekends.add(k);
    }
  }
  return YearCalendar(
    year: year,
    source: CalendarSource.downloaded,
    holidays: holidays,
    daysOff: daysOff,
    workingWeekends: workingWeekends,
    shortened: shortened,
    note: note,
  );
}

/// Parses the xmlcalendar.ru JSON format (`https://xmlcalendar.ru/data/ru/<year>/calendar.json`):
///
/// ```json
/// {"year": 2025,
///  "months": [{"month": 1, "days": "1,2,3,4,5,6,7,8,11,12,18,19,25,26"}, …],
///  "transitions": [{"from": "01.04", "to": "05.02"}, …],
///  "statistic": {"workdays": 247, "holidays": 118, "hours40": 1972, …}}
/// ```
///
/// `days` lists the non-working days of the month; a `*` suffix marks a shortened (pre-holiday) *working* day and
/// a `+` suffix a transferred day off. Unlisted Saturdays/Sundays are working. All 12 months are required.
/// Throws [FormatException] on malformed input; when [expectedYear] is given the `year` field must match.
YearCalendar parseXmlCalendarJson(String body, {int? expectedYear}) {
  final Object? root;
  try {
    root = jsonDecode(body);
  } on FormatException catch (e) {
    throw FormatException('xmlcalendar: invalid JSON: ${e.message}');
  }
  if (root is! Map<String, Object?>) throw const FormatException('xmlcalendar: root is not an object');
  final year = _asInt(root['year']);
  if (year == null || year < 1990 || year > 2200) throw FormatException('xmlcalendar: bad year ${root['year']}');
  if (expectedYear != null && year != expectedYear) {
    throw FormatException('xmlcalendar: year $year, expected $expectedYear');
  }
  final months = root['months'];
  if (months is! List<Object?>) throw const FormatException('xmlcalendar: "months" is not a list');
  final nonWorking = <int>{};
  final shortened = <int>{};
  final seen = <int>{};
  for (final m in months) {
    if (m is! Map<String, Object?>) throw const FormatException('xmlcalendar: month entry is not an object');
    final month = _asInt(m['month']);
    if (month == null || month < 1 || month > 12) throw FormatException('xmlcalendar: bad month ${m['month']}');
    seen.add(month);
    final days = m['days'];
    if (days is! String) throw FormatException('xmlcalendar: month $month has no "days" string');
    for (final raw in days.split(',')) {
      final token = raw.trim();
      if (token.isEmpty) continue;
      final match = RegExp(r'^(\d{1,2})([*+]?)$').firstMatch(token);
      final day = match == null ? null : int.parse(match.group(1)!);
      if (day == null || day < 1 || day > _daysInMonth(year, month)) {
        throw FormatException('xmlcalendar: bad day "$token" in month $month');
      }
      final k = mdKey(month, day);
      if (match!.group(2) == '*') {
        shortened.add(k);
      } else {
        nonWorking.add(k);
      }
    }
  }
  if (seen.length != 12) throw FormatException('xmlcalendar: expected 12 months, got ${seen.length}');
  return _build(year, nonWorking, shortened, 'xmlcalendar.ru');
}

/// Parses an isdayoff.ru year dump: one character per day of [year], `0` working, `1` non-working, `2` shortened
/// working, `4` working (other codes are rejected). Throws [FormatException] on a length or code mismatch.
YearCalendar parseIsDayOff(int year, String body) {
  final s = body.trim();
  final length = DateTime.utc(year + 1).difference(DateTime.utc(year)).inDays;
  if (s.length != length) throw FormatException('isdayoff: expected $length days, got ${s.length}');
  final nonWorking = <int>{};
  final shortened = <int>{};
  var d = DateTime.utc(year);
  for (var i = 0; i < s.length; i++, d = d.add(const Duration(days: 1))) {
    final k = mdKey(d.month, d.day);
    switch (s[i]) {
      case '0' || '4':
        break;
      case '1':
        nonWorking.add(k);
      case '2':
        shortened.add(k);
      default:
        throw FormatException('isdayoff: bad code "${s[i]}" at index $i');
    }
  }
  return _build(year, nonWorking, shortened, 'isdayoff.ru');
}

int? _asInt(Object? v) => switch (v) {
  final int i => i,
  final String s => int.tryParse(s.trim()),
  _ => null,
};
