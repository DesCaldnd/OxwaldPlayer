import 'dart:math';

import 'package:oxwald_core/oxwald_core.dart';
import 'package:test/test.dart';

void main() {
  test('between open bounds', () {
    final k = LexoRank.between(null, null);
    expect(k, isNotEmpty);
  });

  test('between keeps strict order', () {
    expect(LexoRank.between('a', 'b').compareTo('a'), greaterThan(0));
    expect(LexoRank.between('a', 'b').compareTo('b'), lessThan(0));
    expect(LexoRank.between('a', 'c'), 'b');
    expect(LexoRank.between(null, 'b').compareTo('b'), lessThan(0));
    expect(LexoRank.between('zz', null).compareTo('zz'), greaterThan(0));
  });

  test('throws when a >= b', () {
    expect(() => LexoRank.between('b', 'a'), throwsArgumentError);
    expect(() => LexoRank.between('a', 'a'), throwsArgumentError);
  });

  test('initial keys are sorted and distinct', () {
    final keys = LexoRank.initial(50);
    expect(keys.toSet().length, 50);
    expect([...keys]..sort(), keys);
  });

  test('random insertions keep order (fuzz)', () {
    final rnd = Random(42);
    final keys = <String>[LexoRank.between(null, null)];
    for (var n = 0; n < 2000; n++) {
      final i = rnd.nextInt(keys.length + 1);
      final a = i == 0 ? null : keys[i - 1];
      final b = i == keys.length ? null : keys[i];
      final k = LexoRank.between(a, b);
      if (a != null) expect(k.compareTo(a), greaterThan(0));
      if (b != null) expect(k.compareTo(b), lessThan(0));
      expect(k.endsWith('0'), isFalse);
      keys.insert(i, k);
    }
    expect([...keys]..sort(), keys);
  });

  test('repeated insert at the front and back', () {
    String? first;
    for (var i = 0; i < 200; i++) {
      final k = LexoRank.between(null, first);
      if (first != null) expect(k.compareTo(first), lessThan(0));
      first = k;
    }
    String? last;
    for (var i = 0; i < 200; i++) {
      final k = LexoRank.between(last, null);
      if (last != null) expect(k.compareTo(last), greaterThan(0));
      last = k;
    }
  });
}
