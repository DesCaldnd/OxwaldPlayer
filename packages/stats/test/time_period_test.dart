import 'package:oxwald_stats/oxwald_stats.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  group('LocalTimeZone', () {
    test('system zone matches DateTime.toLocal', () {
      final ms = utc(2026, 7, 1, 12);
      expect(
        const SystemTimeZone().offsetMs(ms),
        DateTime.fromMillisecondsSinceEpoch(ms).timeZoneOffset.inMilliseconds,
      );
    });

    test('fixed offset', () {
      expect(FixedOffsetTimeZone.utc.offsetMs(123), 0);
      expect(const FixedOffsetTimeZone(Duration(hours: -5)).offsetMs(0), -5 * h);
    });
  });

  group('CachingTimeZone', () {
    test('matches the wrapped zone, including on transition days', () {
      final c = CachingTimeZone(berlin2026);
      for (var t = utc(2026, 3, 27); t < utc(2026, 3, 31); t += 15 * 60000) {
        expect(c.offsetMs(t), berlin2026.offsetMs(t));
      }
      for (var t = utc(2026, 10, 24); t < utc(2026, 10, 27); t += 7 * 60000) {
        expect(c.offsetMs(t), berlin2026.offsetMs(t));
      }
      expect(c.offsetMs(utc(1960)), h);
      expect(c.offsetMs(utc(1960)), h);
    });

    test('wrap skips fixed and already-cached zones', () {
      const f = FixedOffsetTimeZone(Duration(hours: 2));
      expect(identical(CachingTimeZone.wrap(f), f), isTrue);
      final c = CachingTimeZone(berlin2026);
      expect(identical(CachingTimeZone.wrap(c), c), isTrue);
      expect(CachingTimeZone.wrap(const SystemTimeZone()), isA<CachingTimeZone>());
    });
  });

  group('LocalCalendar', () {
    test('wall and weekdayHour with positive and negative offsets', () {
      const plus14 = LocalCalendar(FixedOffsetTimeZone(Duration(hours: 14)));
      const minus12 = LocalCalendar(FixedOffsetTimeZone(Duration(hours: -12)));
      final t = utc(2026, 10, 26, 11); // Monday 11:00 UTC
      expect(plus14.wall(t), DateTime.utc(2026, 10, 27, 1));
      expect(plus14.weekdayHour(t), (1, 1)); // Tuesday 01:00
      expect(minus12.weekdayHour(t), (6, 23)); // Sunday 23:00
      expect(const LocalCalendar(FixedOffsetTimeZone.utc).weekdayHour(t), (0, 11));
    });

    test('weekdayHour before 1970', () {
      const cal = LocalCalendar(FixedOffsetTimeZone.utc);
      // 1969-12-31 was a Wednesday.
      expect(cal.weekdayHour(utc(1969, 12, 31, 22, 30)), (2, 22));
      expect(cal.weekdayHour(utc(1969, 12, 29)), (0, 0));
    });

    test('toUtc in a fixed zone and startOfDay', () {
      const cal = LocalCalendar(FixedOffsetTimeZone(Duration(hours: 3)));
      expect(cal.toUtc(DateTime.utc(2026, 10, 29)), utc(2026, 10, 28, 21));
      expect(cal.startOfDay(utc(2026, 10, 28, 20, 59)), utc(2026, 10, 27, 21));
      expect(cal.startOfDay(utc(2026, 10, 28, 21)), utc(2026, 10, 28, 21));
    });

    test('DST: spring-forward gap shifts forward, fall-back overlap takes earlier', () {
      final cal = LocalCalendar(berlin2026);
      // 29 Mar 02:30 local does not exist → 03:30 CEST = 01:30 UTC.
      expect(cal.toUtc(DateTime.utc(2026, 3, 29, 2, 30)), utc(2026, 3, 29, 1, 30));
      // 25 Oct 02:30 local happens twice → first (CEST) = 00:30 UTC.
      expect(cal.toUtc(DateTime.utc(2026, 10, 25, 2, 30)), utc(2026, 10, 25, 0, 30));
      expect(cal.toUtc(DateTime.utc(2026, 10, 25, 4)), utc(2026, 10, 25, 3));
      expect(cal.wall(utc(2026, 10, 25, 0, 59)), DateTime.utc(2026, 10, 25, 2, 59));
      expect(cal.wall(utc(2026, 10, 25, 1)), DateTime.utc(2026, 10, 25, 2));
    });

    test('DST at midnight: day starts at the transition; repeated hour belongs to the earlier day', () {
      final cal = LocalCalendar(midnightDst);
      expect(cal.toUtc(DateTime.utc(2026, 11, 1)), utc(2026, 11, 1, 3));
      expect(cal.startOfDay(utc(2026, 11, 1, 12)), utc(2026, 11, 1, 3));
      expect(cal.wall(utc(2026, 11, 1, 3)), DateTime.utc(2026, 11, 1, 1));
      // 20 Feb 23:30 local twice: 01:30 UTC (−2) and 02:30 UTC (−3); 21 Feb starts at 03:00 UTC.
      expect(cal.toUtc(DateTime.utc(2027, 2, 20, 23, 30)), utc(2027, 2, 21, 1, 30));
      expect(cal.startOfDay(utc(2027, 2, 21, 2, 30)), utc(2027, 2, 20, 2));
      expect(cal.toUtc(DateTime.utc(2027, 2, 21)), utc(2027, 2, 21, 3));
    });
  });

  group('periodRange', () {
    const utcZone = FixedOffsetTimeZone.utc;
    test('week starts Monday 00:00 local', () {
      // Thursday 29 Oct 2026.
      expect(
        periodRange(StatsPeriod.week, nowMs: utc(2026, 10, 29, 15), zone: utcZone),
        PeriodRange(utc(2026, 10, 26), utc(2026, 11, 2)),
      );
      // Monday 00:00 exactly is in its own week; Sunday 23:59 in the previous one.
      expect(periodRange(StatsPeriod.week, nowMs: utc(2026, 10, 26), zone: utcZone).startMs, utc(2026, 10, 26));
      expect(periodRange(StatsPeriod.week, nowMs: utc(2026, 10, 25, 23, 59), zone: utcZone).startMs, utc(2026, 10, 19));
    });

    test('local offset moves the boundary', () {
      // Sunday 22:00 UTC = Monday 01:00 at +3.
      const msk = FixedOffsetTimeZone(Duration(hours: 3));
      final r = periodRange(StatsPeriod.week, nowMs: utc(2026, 10, 25, 22), zone: msk);
      expect(r, PeriodRange(utc(2026, 10, 25, 21), utc(2026, 11, 1, 21)));
      expect(periodRange(StatsPeriod.month, nowMs: utc(2026, 10, 31, 22), zone: msk).startMs, utc(2026, 10, 31, 21));
    });

    test('DST week is 167 h / 169 h long', () {
      final spring = periodRange(StatsPeriod.week, nowMs: utc(2026, 3, 26), zone: berlin2026);
      expect(spring.endMs! - spring.startMs!, 167 * h);
      final fall = periodRange(StatsPeriod.week, nowMs: utc(2026, 10, 22), zone: berlin2026);
      expect(fall.endMs! - fall.startMs!, 169 * h);
      expect(fall.startMs, utc(2026, 10, 18, 22));
    });

    test('month, year, shift and wrap-around', () {
      final now = utc(2026, 1, 15);
      expect(periodRange(StatsPeriod.month, nowMs: now, zone: utcZone), PeriodRange(utc(2026), utc(2026, 2)));
      expect(
        periodRange(StatsPeriod.month, nowMs: now, zone: utcZone, shift: -1),
        PeriodRange(utc(2025, 12), utc(2026)),
      );
      expect(periodRange(StatsPeriod.year, nowMs: now, zone: utcZone), PeriodRange(utc(2026), utc(2027)));
      expect(periodRange(StatsPeriod.year, nowMs: now, zone: utcZone, shift: -2), PeriodRange(utc(2024), utc(2025)));
      expect(
        periodRange(StatsPeriod.week, nowMs: utc(2026, 1, 1), zone: utcZone, shift: -1).startMs,
        utc(2025, 12, 22),
      );
      expect(periodRange(StatsPeriod.allTime, nowMs: now, zone: utcZone, shift: -1), PeriodRange.unbounded);
    });

    test('PeriodRange basics', () {
      const r = PeriodRange(10, 20);
      expect(r.contains(9), isFalse);
      expect(r.contains(10), isTrue);
      expect(r.contains(19), isTrue);
      expect(r.contains(20), isFalse);
      expect(PeriodRange.unbounded.contains(-1 << 60), isTrue);
      expect(const PeriodRange(null, 5).contains(5), isFalse);
      expect(const PeriodRange(5, null).contains(1 << 60), isTrue);
      expect(r.hashCode, const PeriodRange(10, 20).hashCode);
      expect(r.toString(), 'PeriodRange(10, 20)');
    });

    test('default granularity', () {
      expect(StatsPeriod.week.defaultGranularity, ChartGranularity.day);
      expect(StatsPeriod.month.defaultGranularity, ChartGranularity.day);
      expect(StatsPeriod.year.defaultGranularity, ChartGranularity.month);
      expect(StatsPeriod.allTime.defaultGranularity, ChartGranularity.month);
    });
  });

  group('buckets', () {
    test('daily buckets across DST have 23 h and 25 h days', () {
      final b = bucketBoundaries(
        firstMs: utc(2026, 3, 28, 12),
        lastMs: utc(2026, 3, 30, 12),
        granularity: ChartGranularity.day,
        zone: berlin2026,
      );
      expect(b, [utc(2026, 3, 27, 23), utc(2026, 3, 28, 23), utc(2026, 3, 29, 22), utc(2026, 3, 30, 22)]);
      final f = bucketBoundaries(
        firstMs: utc(2026, 10, 25, 5),
        lastMs: utc(2026, 10, 25, 5),
        granularity: ChartGranularity.day,
        zone: berlin2026,
      );
      expect(f[1] - f[0], 25 * h);
    });

    test('monthly buckets wrap the year; lastMs on a boundary opens the next bucket', () {
      final b = bucketBoundaries(
        firstMs: utc(2025, 11, 20),
        lastMs: utc(2026, 2),
        granularity: ChartGranularity.month,
        zone: FixedOffsetTimeZone.utc,
      );
      expect(b, [utc(2025, 11), utc(2025, 12), utc(2026), utc(2026, 2), utc(2026, 3)]);
      expect(
        bucketBoundaries(firstMs: 10, lastMs: 9, granularity: ChartGranularity.day, zone: FixedOffsetTimeZone.utc),
        isEmpty,
      );
    });

    test('daily buckets with midnight DST', () {
      final b = bucketBoundaries(
        firstMs: utc(2026, 10, 31, 12),
        lastMs: utc(2026, 11, 1, 12),
        granularity: ChartGranularity.day,
        zone: midnightDst,
      );
      expect(b, [utc(2026, 10, 31, 3), utc(2026, 11, 1, 3), utc(2026, 11, 2, 2)]);
    });

    test('bucketIndex', () {
      final b = [0, 10, 20, 30];
      expect(bucketIndex(b, -1), -1);
      expect(bucketIndex(b, 0), 0);
      expect(bucketIndex(b, 9), 0);
      expect(bucketIndex(b, 10), 1);
      expect(bucketIndex(b, 29), 2);
      expect(bucketIndex(b, 30), -1);
      expect(bucketIndex(const [], 0), -1);
      expect(bucketIndex(const [5], 5), -1);
    });
  });
}
