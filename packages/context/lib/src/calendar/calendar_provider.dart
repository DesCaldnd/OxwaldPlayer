import 'package:oxwald_core/oxwald_core.dart';

import '../ports.dart';
import 'calendar_parsers.dart';
import 'ru_calendar_data.dart';
import 'year_calendar.dart';

/// Persistence for downloaded calendar overrides. Stores the raw xmlcalendar.ru JSON per year (it is public data,
/// nothing personal).
abstract interface class CalendarStorePort {
  /// Year → raw JSON of every stored override.
  Future<Map<int, String>> loadAll();
  Future<void> save(int year, String json);
}

/// Russian production calendar with updatable data.
///
/// Lookup order per year: downloaded override → embedded constants ([embeddedRuCalendars]) → fallback
/// ([YearCalendar.fallback]: Sat/Sun weekends + art. 112 holidays, or plain Sat/Sun when
/// `fallbackIncludesFixedHolidays` is false). Lookups are synchronous; loading/downloading overrides is async and
/// never throws.
class CalendarProvider {
  CalendarProvider({
    Map<int, YearCalendar> embedded = embeddedRuCalendars,
    this.store,
    this.http,
    this.fallbackIncludesFixedHolidays = true,
  }) : _embedded = Map.of(embedded);

  final Map<int, YearCalendar> _embedded;
  final Map<int, YearCalendar> _overrides = {};
  final CalendarStorePort? store;
  final HttpGetPort? http;
  final bool fallbackIncludesFixedHolidays;

  /// Calendar used for [year] (never null; synthesised fallback when no data is known).
  YearCalendar yearCalendar(int year) =>
      _overrides[year] ??
      _embedded[year] ??
      (fallbackIncludesFixedHolidays
          ? YearCalendar.fallback(year)
          : YearCalendar(year: year, source: CalendarSource.fallback, holidays: const {}, note: 'Sat/Sun only'));

  CalendarSource sourceOf(int year) => yearCalendar(year).source;

  DayType dayType(DateTime date) => yearCalendar(date.year).dayType(date);

  bool isWorkingDay(DateTime date) => yearCalendar(date.year).isWorkingDay(date);

  /// Installs an override in memory (takes precedence over embedded data).
  void applyOverride(YearCalendar calendar) => _overrides[calendar.year] = calendar;

  /// Loads stored overrides; malformed entries are skipped. Returns the number of years applied.
  Future<int> loadStoredOverrides() async {
    final s = store;
    if (s == null) return 0;
    try {
      final all = await s.loadAll();
      var n = 0;
      for (final e in all.entries) {
        try {
          applyOverride(parseXmlCalendarJson(e.value, expectedYear: e.key));
          n++;
        } on FormatException {
          // Skip broken entry; embedded data stays in effect.
        }
      }
      return n;
    } catch (_) {
      return 0;
    }
  }

  /// Applies a JSON override (xmlcalendar.ru format) and persists it. Returns false when the JSON is invalid or
  /// fails the plausibility check.
  Future<bool> applyJson(int year, String json) async {
    final YearCalendar cal;
    try {
      cal = parseXmlCalendarJson(json, expectedYear: year);
    } on FormatException {
      return false;
    }
    if (!isPlausible(cal)) return false;
    applyOverride(cal);
    try {
      await store?.save(year, json);
    } catch (_) {
      // In-memory override still applies; it will be re-downloaded next time.
    }
    return true;
  }

  /// Downloads [year] from xmlcalendar.ru through [http], validates, applies and stores it. Never throws.
  Future<bool> updateFromNetwork(int year) async {
    final h = http;
    if (h == null) return false;
    try {
      return await applyJson(year, await h.get(xmlCalendarUri(year)));
    } catch (_) {
      return false;
    }
  }

  /// Sanity check against corrupted downloads: Russian years have 240–252 working days.
  static bool isPlausible(YearCalendar c) {
    final w = c.workingDays;
    return w >= 240 && w <= 252;
  }
}
