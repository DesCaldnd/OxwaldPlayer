import 'dart:math' as math;

import 'package:oxwald_context/oxwald_context.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:test/test.dart';

void main() {
  group('DayPartBoundaries', () {
    test('defaults: night 0–5, morning 6–11, day 12–17, evening 18–23', () {
      const b = DayPartBoundaries();
      expect(
        [for (var h = 0; h < 24; h++) b.of(h)],
        [
          ...List.filled(6, DayPart.night),
          ...List.filled(6, DayPart.morning),
          ...List.filled(6, DayPart.day),
          ...List.filled(6, DayPart.evening),
        ],
      );
      expect(b.of(24), DayPart.night);
    });
    test('configurable, incl. late night start', () {
      const b = DayPartBoundaries(morningStart: 5, dayStart: 11, eveningStart: 17, nightStart: 23);
      expect(b.of(4), DayPart.night);
      expect(b.of(5), DayPart.morning);
      expect(b.of(11), DayPart.day);
      expect(b.of(17), DayPart.evening);
      expect(b.of(22), DayPart.evening);
      expect(b.of(23), DayPart.night);
    });
  });

  test('hourCyclic', () {
    final h0 = hourCyclic(0);
    expect(h0.sin, closeTo(0, 1e-12));
    expect(h0.cos, closeTo(1, 1e-12));
    final h6 = hourCyclic(6);
    expect(h6.sin, closeTo(1, 1e-12));
    final h1830 = hourCyclic(18, 30);
    expect(h1830.sin, closeTo(math.sin(2 * math.pi * 18.5 / 24), 1e-12));
    expect(hourCyclic(24).cos, closeTo(1, 1e-12));
  });

  test('seasonOf (meteorological, northern)', () {
    final s = [for (var m = 1; m <= 12; m++) seasonOf(DateTime(2025, m, 15))];
    expect(s, [
      Season.winter,
      Season.winter,
      Season.spring,
      Season.spring,
      Season.spring,
      Season.summer,
      Season.summer,
      Season.summer,
      Season.autumn,
      Season.autumn,
      Season.autumn,
      Season.winter,
    ]);
  });

  test('dayOfYear and leap years', () {
    expect(dayOfYear(DateTime(2025)), 1);
    expect(dayOfYear(DateTime(2025, 12, 31, 23, 59)), 365);
    expect(dayOfYear(DateTime(2024, 12, 31)), 366);
    expect(dayOfYear(DateTime(2024, 3, 1)), 61);
    expect(isLeapYear(2000), isTrue);
    expect(isLeapYear(1900), isFalse);
    expect(daysInYear(2024), 366);
    expect(daysInYear(2026), 365);
  });

  test('dayOfYearCyclic wraps', () {
    final first = dayOfYearCyclic(1);
    final last = dayOfYearCyclic(365);
    expect(first.sin, closeTo(0, 1e-12));
    expect(first.cos, closeTo(1, 1e-12));
    expect(last.cos, greaterThan(0.99));
    expect(dayOfYearCyclic(184, yearLength: 366).cos, closeTo(-1, 1e-3));
  });
}
