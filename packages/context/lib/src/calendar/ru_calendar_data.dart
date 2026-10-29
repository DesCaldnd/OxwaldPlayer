import 'year_calendar.dart';

// Embedded production calendars of the Russian Federation (производственный календарь РФ).
//
// Keys are month*100+day. `daysOff` lists weekdays that are non-working because of a transfer (перенос выходного) or
// because a holiday fell on a Saturday/Sunday; `workingWeekends` lists Saturdays made working by a transfer;
// `shortened` lists pre-holiday days shortened by one hour (ст. 95 ТК РФ). Totals in comments are the resulting
// norms (working days / hours at a 40-hour week) and are asserted in tests.

/// 2024 — постановление Правительства РФ от 10.08.2023 № 1306. 248 working days, 1979 h.
/// Transfers: 6 Jan → 10 May, 7 Jan → 31 Dec, 27 Apr (Sat) → 29 Apr, 2 Nov (Sat) → 30 Apr, 28 Dec (Sat) → 30 Dec.
const YearCalendar ru2024 = YearCalendar(
  year: 2024,
  source: CalendarSource.official,
  daysOff: {429, 430, 510, 1230, 1231},
  workingWeekends: {427, 1102, 1228},
  shortened: {222, 307, 508, 611, 1102},
  note: 'Постановление Правительства РФ от 10.08.2023 № 1306',
);

/// 2025 — постановление Правительства РФ от 04.10.2024 № 1335. 247 working days, 1972 h.
/// Transfers: 4 Jan → 2 May, 5 Jan → 31 Dec, 23 Feb → 8 May, 8 Mar → 13 Jun, 1 Nov (Sat) → 3 Nov.
const YearCalendar ru2025 = YearCalendar(
  year: 2025,
  source: CalendarSource.official,
  daysOff: {502, 508, 613, 1103, 1231},
  workingWeekends: {1101},
  shortened: {307, 430, 611, 1101},
  note: 'Постановление Правительства РФ от 04.10.2024 № 1335',
);

/// 2026 — постановление Правительства РФ (2025, ConsultantPlus LAW_515170). 247 working days, 1972 h.
/// Transfers: 3 Jan → 9 Jan, 4 Jan → 31 Dec; 8 Mar (Sun) → 9 Mar and 9 May (Sat) → 11 May per ст. 112 ТК.
/// No working Saturdays.
const YearCalendar ru2026 = YearCalendar(
  year: 2026,
  source: CalendarSource.official,
  daysOff: {109, 309, 511, 1231},
  shortened: {430, 508, 611, 1103},
  note: 'Постановление Правительства РФ о переносе выходных дней в 2026 году (consultant.ru LAW_515170)',
);

/// 2027 — PROVISIONAL. Transcribed from the 2026 decree as reported by consultant.ru (LAW_544706) via secondary
/// sources; not independently verified. 247 working days, 1972 h.
/// Transfers: 2 Jan → 5 Nov, 3 Jan → 31 Dec, 20 Feb (Sat) → 22 Feb; 1 May (Sat) → 3 May, 9 May (Sun) → 10 May,
/// 12 Jun (Sat) → 14 Jun per ст. 112 ТК. Replace with a downloaded override once confirmed.
const YearCalendar ru2027 = YearCalendar(
  year: 2027,
  source: CalendarSource.provisional,
  daysOff: {222, 503, 510, 614, 1105, 1231},
  workingWeekends: {220},
  shortened: {220, 430, 611, 1103},
  note: 'provisional: decree data from secondary sources (consultant.ru LAW_544706), unverified',
);

/// All embedded years.
const Map<int, YearCalendar> embeddedRuCalendars = {2024: ru2024, 2025: ru2025, 2026: ru2026, 2027: ru2027};
