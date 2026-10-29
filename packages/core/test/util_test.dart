import 'package:oxwald_core/oxwald_core.dart';
import 'package:test/test.dart';

void main() {
  group('naturalCompare', () {
    test('numbers compare numerically', () {
      final l = ['Глава 10', 'Глава 2', 'глава 1', 'Глава 02b'];
      l.sort(naturalCompare);
      expect(l, ['глава 1', 'Глава 2', 'Глава 02b', 'Глава 10']);
    });
    test('prefix is smaller; leading zeros tie-break by length', () {
      expect(naturalCompare('a', 'ab'), lessThan(0));
      expect(naturalCompare('01', '1'), greaterThan(0));
      expect(naturalCompare('x', 'x'), 0);
      expect(naturalCompare('b', 'a'), greaterThan(0));
    });
  });

  group('format', () {
    test('formatDuration', () {
      expect(formatDuration(0), '0:00');
      expect(formatDuration(-5), '0:00');
      expect(formatDuration(221000), '3:41');
      expect(formatDuration(3725000), '1:02:05');
    });
    test('formatSpeed', () {
      expect(formatSpeed(1.25), '1,25×');
      expect(formatSpeed(1.0), '1,0×');
      expect(formatSpeed(0.75), '0,75×');
      expect(formatSpeed(1.5, decimalSeparator: '.'), '1.5×');
    });
  });

  group('clock', () {
    test('fake clock advances', () {
      final c = FakeClock(DateTime.utc(2026));
      c.advance(const Duration(seconds: 5));
      expect(c.nowMs(), DateTime.utc(2026).millisecondsSinceEpoch + 5000);
      c.set(DateTime.utc(2027));
      expect(c.now(), DateTime.utc(2027));
    });
    test('system clock is close to now', () {
      final d = const SystemClock().now().difference(DateTime.now()).inSeconds.abs();
      expect(d, lessThan(2));
    });
  });
}
