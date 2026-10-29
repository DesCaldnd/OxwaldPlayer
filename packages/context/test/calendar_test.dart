import 'dart:convert';

import 'package:oxwald_context/oxwald_context.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:test/test.dart';

/// Hand-written xmlcalendar.ru fixture for 2025 (format of https://xmlcalendar.ru/data/ru/2025/calendar.json).
const xml2025 = '''
{"year":2025,"months":[
 {"month":1,"days":"1,2,3,4,5,6,7,8,11,12,18,19,25,26"},
 {"month":2,"days":"1,2,8,9,15,16,22,23"},
 {"month":3,"days":"1,2,7*,8,9,15,16,22,23,29,30"},
 {"month":4,"days":"5,6,12,13,19,20,26,27,30*"},
 {"month":5,"days":"1,2+,3,4,8+,9,10,11,17,18,24,25,31"},
 {"month":6,"days":"1,7,8,11*,12,13+,14,15,21,22,28,29"},
 {"month":7,"days":"5,6,12,13,19,20,26,27"},
 {"month":8,"days":"2,3,9,10,16,17,23,24,30,31"},
 {"month":9,"days":"6,7,13,14,20,21,27,28"},
 {"month":10,"days":"4,5,11,12,18,19,25,26"},
 {"month":11,"days":"1*,2,3+,4,8,9,15,16,22,23,29,30"},
 {"month":12,"days":"6,7,13,14,20,21,27,28,31+"}],
"transitions":[{"from":"01.04","to":"05.02"},{"from":"01.05","to":"12.31"},{"from":"02.23","to":"05.08"},
 {"from":"03.08","to":"06.13"},{"from":"11.01","to":"11.03"}],
"statistic":{"workdays":247,"holidays":118,"hours40":1972,"hours36":1774.4,"hours24":1181.6}}
''';

/// Serialises a calendar into the xmlcalendar.ru JSON format (test helper).
String toXmlCalendarJson(YearCalendar c) {
  final months = <Map<String, Object?>>[];
  for (var m = 1; m <= 12; m++) {
    final tokens = <String>[];
    for (var d = DateTime.utc(c.year, m); d.month == m; d = d.add(const Duration(days: 1))) {
      final t = c.dayType(d);
      final k = mdKey(d.month, d.day);
      if (t == DayType.shortened) {
        tokens.add('${d.day}*');
      } else if (t == DayType.holiday || t == DayType.weekend) {
        tokens.add(c.daysOff.contains(k) ? '${d.day}+' : '${d.day}');
      }
    }
    months.add({'month': m, 'days': tokens.join(',')});
  }
  return jsonEncode({'year': c.year, 'months': months, 'transitions': <Object?>[]});
}

String toIsDayOff(YearCalendar c) {
  final b = StringBuffer();
  for (var d = DateTime.utc(c.year); d.year == c.year; d = d.add(const Duration(days: 1))) {
    b.write(switch (c.dayType(d)) {
      DayType.workday => '0',
      DayType.shortened => '2',
      _ => '1',
    });
  }
  return b.toString();
}

class MemStore implements CalendarStorePort {
  final Map<int, String> data = {};
  bool failLoad = false;
  bool failSave = false;
  @override
  Future<Map<int, String>> loadAll() async {
    if (failLoad) throw StateError('io');
    return Map.of(data);
  }

  @override
  Future<void> save(int year, String json) async {
    if (failSave) throw StateError('io');
    data[year] = json;
  }
}

class FakeHttp implements HttpGetPort {
  FakeHttp(this.handler);
  final Future<String> Function(Uri) handler;
  final List<Uri> calls = [];
  @override
  Future<String> get(Uri uri) {
    calls.add(uri);
    return handler(uri);
  }
}

void main() {
  final cal = CalendarProvider();
  DayType t(int y, int m, int d) => cal.dayType(DateTime(y, m, d));

  group('embedded totals (working days / 40h norm)', () {
    test('2024: 248 / 1979', () {
      expect(ru2024.workingDays, 248);
      expect(ru2024.hours40, 1979);
    });
    test('2025: 247 / 1972', () {
      expect(ru2025.workingDays, 247);
      expect(ru2025.hours40, 1972);
    });
    test('2026: 247 / 1972', () {
      expect(ru2026.workingDays, 247);
      expect(ru2026.hours40, 1972);
    });
    test('2027 (provisional): 247 / 1972', () {
      expect(ru2027.workingDays, 247);
      expect(ru2027.hours40, 1972);
      expect(cal.sourceOf(2027), CalendarSource.provisional);
    });
    test('data invariants: daysOff are weekdays, workingWeekends are Sat/Sun, no overlap', () {
      for (final c in embeddedRuCalendars.values) {
        for (final k in c.daysOff) {
          final d = DateTime.utc(c.year, k ~/ 100, k % 100);
          expect(d.weekday, lessThanOrEqualTo(5), reason: '${c.year} $k');
          expect(c.holidays.contains(k), isFalse);
        }
        for (final k in c.workingWeekends) {
          expect(DateTime.utc(c.year, k ~/ 100, k % 100).weekday, greaterThan(5), reason: '${c.year} $k');
        }
        for (final k in c.shortened) {
          expect(c.daysOff.contains(k) || c.holidays.contains(k), isFalse);
        }
        expect(CalendarProvider.isPlausible(c), isTrue);
      }
    });
  });

  group('2025 spot checks', () {
    test('New Year block and first workday', () {
      for (var d = 1; d <= 8; d++) {
        expect(t(2025, 1, d), DayType.holiday, reason: 'Jan $d');
      }
      expect(t(2025, 1, 9), DayType.workday);
    });
    test('May: 1–4 and 8–11 off, 2 and 8 transferred', () {
      expect(t(2025, 5, 1), DayType.holiday);
      expect(t(2025, 5, 2), DayType.holiday);
      expect(t(2025, 5, 3), DayType.weekend);
      expect(t(2025, 5, 5), DayType.workday);
      expect(t(2025, 5, 7), DayType.workday);
      expect(t(2025, 5, 8), DayType.holiday);
      expect(t(2025, 5, 9), DayType.holiday);
      expect(t(2025, 5, 12), DayType.workday);
    });
    test('shortened pre-holiday days', () {
      expect(t(2025, 3, 7), DayType.shortened);
      expect(t(2025, 4, 30), DayType.shortened);
      expect(t(2025, 6, 11), DayType.shortened);
      expect(t(2025, 2, 21), DayType.workday);
    });
    test('June 12–13 off, Nov 1 working shortened Saturday, Nov 3–4 off, Dec 31 off', () {
      expect(t(2025, 6, 12), DayType.holiday);
      expect(t(2025, 6, 13), DayType.holiday);
      expect(t(2025, 11, 1), DayType.shortened);
      expect(cal.isWorkingDay(DateTime(2025, 11, 1)), isTrue);
      expect(t(2025, 11, 3), DayType.holiday);
      expect(t(2025, 11, 4), DayType.holiday);
      expect(t(2025, 12, 31), DayType.holiday);
      expect(t(2025, 12, 30), DayType.workday);
      expect(t(2025, 2, 23), DayType.holiday, reason: 'holiday on Sunday is still a holiday');
      expect(t(2025, 7, 5), DayType.weekend);
    });
  });

  group('2026 spot checks', () {
    test('Jan 1–11 off (9 Jan transferred), 12 Jan workday', () {
      for (var d = 1; d <= 9; d++) {
        expect(cal.isWorkingDay(DateTime(2026, 1, d)), isFalse, reason: 'Jan $d');
      }
      expect(t(2026, 1, 9), DayType.holiday);
      expect(t(2026, 1, 10), DayType.weekend);
      expect(t(2026, 1, 12), DayType.workday);
    });
    test('Feb 23 Monday, Mar 9 observed, May 11 observed, Dec 31 off', () {
      expect(t(2026, 2, 23), DayType.holiday);
      expect(t(2026, 3, 8), DayType.holiday);
      expect(t(2026, 3, 9), DayType.holiday);
      expect(t(2026, 5, 8), DayType.shortened);
      expect(t(2026, 5, 9), DayType.holiday);
      expect(t(2026, 5, 11), DayType.holiday);
      expect(t(2026, 4, 30), DayType.shortened);
      expect(t(2026, 6, 11), DayType.shortened);
      expect(t(2026, 11, 3), DayType.shortened);
      expect(t(2026, 11, 4), DayType.holiday);
      expect(t(2026, 12, 31), DayType.holiday);
      expect(t(2026, 10, 29), DayType.workday);
    });
  });

  group('2024 / 2027 spot checks', () {
    test('2024 transfers', () {
      expect(t(2024, 4, 27), DayType.workday);
      expect(t(2024, 4, 29), DayType.holiday);
      expect(t(2024, 4, 30), DayType.holiday);
      expect(t(2024, 5, 10), DayType.holiday);
      expect(t(2024, 11, 2), DayType.shortened);
      expect(t(2024, 12, 28), DayType.workday);
      expect(t(2024, 12, 30), DayType.holiday);
      expect(t(2024, 12, 31), DayType.holiday);
    });
    test('2027 provisional transfers', () {
      expect(t(2027, 2, 20), DayType.shortened);
      expect(t(2027, 2, 22), DayType.holiday);
      expect(t(2027, 5, 3), DayType.holiday);
      expect(t(2027, 6, 14), DayType.holiday);
      expect(t(2027, 11, 5), DayType.holiday);
      expect(t(2027, 12, 31), DayType.holiday);
    });
  });

  group('fallback years', () {
    test('Sat/Sun + fixed holidays by default', () {
      expect(cal.sourceOf(2031), CalendarSource.fallback);
      expect(t(2031, 1, 7), DayType.holiday);
      expect(t(2031, 6, 14), DayType.weekend);
      expect(t(2031, 6, 16), DayType.workday);
      expect(cal.yearCalendar(2031).note, contains('fallback'));
    });
    test('plain Sat/Sun when fixed holidays are disabled', () {
      final c = CalendarProvider(fallbackIncludesFixedHolidays: false);
      expect(c.dayType(DateTime(2031, 1, 7)), DayType.workday);
      expect(c.dayType(DateTime(2031, 1, 4)), DayType.weekend);
    });
  });

  group('xmlcalendar parser', () {
    test('hand fixture 2025 equals embedded data on every day', () {
      final p = parseXmlCalendarJson(xml2025, expectedYear: 2025);
      expect(p.source, CalendarSource.downloaded);
      expect(p.workingDays, 247);
      expect(p.hours40, 1972);
      for (var d = DateTime.utc(2025); d.year == 2025; d = d.add(const Duration(days: 1))) {
        expect(p.dayType(d), ru2025.dayType(d), reason: '$d');
      }
      expect(p.workingWeekends, {1101});
      expect(p.daysOff, {502, 508, 613, 1103, 1231});
    });
    test('round-trip of every embedded year', () {
      for (final c in embeddedRuCalendars.values) {
        final p = parseXmlCalendarJson(toXmlCalendarJson(c));
        for (var d = DateTime.utc(c.year); d.year == c.year; d = d.add(const Duration(days: 1))) {
          expect(p.dayType(d), c.dayType(d), reason: '$d');
        }
      }
    });
    test('accepts string numbers and blank tokens', () {
      final j = jsonDecode(xml2025) as Map<String, Object?>;
      j['year'] = '2025';
      final months = j['months']! as List<Object?>;
      (months[6]! as Map<String, Object?>)
        ..['month'] = '7'
        ..['days'] = '5, 6,,12,13,19,20,26,27,';
      expect(parseXmlCalendarJson(jsonEncode(j)).dayType(DateTime(2025, 7, 7)), DayType.workday);
    });
    test('rejects malformed input', () {
      Matcher bad = throwsFormatException;
      expect(() => parseXmlCalendarJson('{'), bad);
      expect(() => parseXmlCalendarJson('[]'), bad);
      expect(() => parseXmlCalendarJson('{"year":"x","months":[]}'), bad);
      expect(() => parseXmlCalendarJson('{"year":2025}'), bad);
      expect(() => parseXmlCalendarJson(xml2025, expectedYear: 2026), bad);
      expect(() => parseXmlCalendarJson('{"year":2025,"months":[1]}'), bad);
      expect(() => parseXmlCalendarJson('{"year":2025,"months":[{"month":13,"days":""}]}'), bad);
      expect(() => parseXmlCalendarJson('{"year":2025,"months":[{"month":1}]}'), bad);
      expect(() => parseXmlCalendarJson('{"year":2025,"months":[{"month":2,"days":"30"}]}'), bad);
      expect(() => parseXmlCalendarJson('{"year":2025,"months":[{"month":2,"days":"3x"}]}'), bad);
      expect(() => parseXmlCalendarJson('{"year":2025,"months":[{"month":2,"days":"3"}]}'), bad);
    });
  });

  group('isdayoff parser', () {
    test('round-trip 2026 and code 4', () {
      final s = toIsDayOff(ru2026);
      // Code 4 (working day) in place of the first 0.
      final p = parseIsDayOff(2026, s.replaceFirst('0', '4'));
      for (var d = DateTime.utc(2026); d.year == 2026; d = d.add(const Duration(days: 1))) {
        expect(p.dayType(d), ru2026.dayType(d), reason: '$d');
      }
      expect(isDayOffUri(2026).toString(), 'https://isdayoff.ru/api/getdata?year=2026&pre=1');
    });
    test('rejects bad length or code', () {
      expect(() => parseIsDayOff(2026, '0101'), throwsFormatException);
      expect(() => parseIsDayOff(2026, 'x' * 365), throwsFormatException);
    });
  });

  group('CalendarProvider overrides', () {
    final override2031 = toXmlCalendarJson(ru2026).replaceFirst('"year":2026', '"year":2031');

    test('xmlCalendarUri', () {
      expect(xmlCalendarUri(2027).toString(), 'https://xmlcalendar.ru/data/ru/2027/calendar.json');
    });

    test('updateFromNetwork applies, stores and overrides embedded data', () async {
      final store = MemStore();
      final json = toXmlCalendarJson(ru2027);
      final http = FakeHttp((u) async => json);
      final c = CalendarProvider(store: store, http: http);
      expect(await c.updateFromNetwork(2027), isTrue);
      expect(http.calls.single, xmlCalendarUri(2027));
      expect(c.sourceOf(2027), CalendarSource.downloaded);
      expect(store.data[2027], json);
      expect(c.dayType(DateTime(2027, 2, 22)), DayType.holiday);

      final c2 = CalendarProvider(store: store);
      expect(await c2.loadStoredOverrides(), 1);
      expect(c2.sourceOf(2027), CalendarSource.downloaded);
    });

    test('network failure, bad JSON, implausible data and missing ports → false', () async {
      expect(await CalendarProvider().updateFromNetwork(2027), isFalse);
      expect(
        await CalendarProvider(http: FakeHttp((u) async => throw StateError('offline'))).updateFromNetwork(2027),
        isFalse,
      );
      expect(await CalendarProvider(http: FakeHttp((u) async => 'nope')).updateFromNetwork(2027), isFalse);
      // All days non-working → implausible.
      final allOff = jsonEncode({
        'year': 2027,
        'months': [
          for (var m = 1; m <= 12; m++)
            {
              'month': m,
              'days': [for (var d = 1; d <= DateTime.utc(2027, m + 1, 0).day; d++) '$d'].join(','),
            },
        ],
      });
      final c = CalendarProvider(http: FakeHttp((u) async => allOff));
      expect(await c.updateFromNetwork(2027), isFalse);
      expect(c.sourceOf(2027), CalendarSource.provisional);
    });

    test('applyJson survives a failing store', () async {
      final store = MemStore()..failSave = true;
      final c = CalendarProvider(store: store);
      expect(await c.applyJson(2031, override2031), isTrue);
      expect(c.sourceOf(2031), CalendarSource.downloaded);
    });

    test('loadStoredOverrides skips broken entries and survives failures', () async {
      final store = MemStore()
        ..data[2031] = override2031
        ..data[2032] = '{broken';
      expect(await CalendarProvider(store: store).loadStoredOverrides(), 1);
      expect(await CalendarProvider().loadStoredOverrides(), 0);
      store.failLoad = true;
      expect(await CalendarProvider(store: store).loadStoredOverrides(), 0);
    });

    test('applyOverride in memory', () {
      final c = CalendarProvider(embedded: const {});
      expect(c.sourceOf(2025), CalendarSource.fallback);
      c.applyOverride(ru2025);
      expect(c.dayType(DateTime(2025, 5, 2)), DayType.holiday);
    });
  });
}
