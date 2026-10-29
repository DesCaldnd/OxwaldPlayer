import 'dart:math' as math;

import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_reco/oxwald_reco.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  group('Beta / Gamma sampling', () {
    test('sample means match', () {
      final r = math.Random(1);
      for (final (a, b) in [(2.0, 8.0), (0.5, 0.5), (30.0, 10.0)]) {
        final p = BetaPosterior(a, b);
        var s = 0.0;
        const n = 20000;
        for (var i = 0; i < n; i++) {
          final x = p.sample(r);
          expect(x, inInclusiveRange(0, 1));
          s += x;
        }
        expect(s / n, closeTo(p.mean, 0.01), reason: '$p');
      }
    });
    test('gamma mean = shape', () {
      final r = math.Random(2);
      for (final k in [0.3, 1.0, 4.0]) {
        var s = 0.0;
        for (var i = 0; i < 20000; i++) {
          s += sampleGamma(k, r);
        }
        expect(s / 20000, closeTo(k, 0.05 * k + 0.02));
      }
      expect(() => sampleGamma(0, r), throwsRangeError);
    });
    test('value semantics', () {
      expect(const BetaPosterior(1, 2), const BetaPosterior(1, 2));
      expect(const BetaPosterior(1, 2).hashCode, const BetaPosterior(1, 2).hashCode);
      expect(const BetaPosterior(1, 2).success().failure(2), const BetaPosterior(2, 4));
      expect(const BetaPosterior(1, 2).toString(), 'Beta(1.0, 2.0)');
    });
  });

  group('reactions', () {
    test('classification', () {
      expect(reactionOf(play(1, 0)), NoveltyReaction.finished);
      expect(reactionOf(skip(1, 0)), NoveltyReaction.quickSkip);
      expect(reactionOf(play(1, 0, playedMs: 60000, endReason: EndReason.next)), NoveltyReaction.neutral);
      expect(reactionOf(play(1, 0, playedMs: 5000, endReason: EndReason.stopped)), NoveltyReaction.neutral);
    });
    test('context key', () => expect(noveltyContextKey(ctxEveningHome), 'evening|home'));
  });

  group('NoveltyBandit', () {
    test('starts at 20%, always clamped to [5%, 50%]', () {
      final b = NoveltyBandit();
      expect(b.posterior('x').mean, closeTo(0.2, 1e-12));
      expect(b.expectedShare('x'), closeTo(0.2, 1e-12));
      final r = math.Random(3);
      for (var i = 0; i < 2000; i++) {
        expect(b.sample('x', r), inInclusiveRange(0.05, 0.5));
      }
      for (var i = 0; i < 200; i++) {
        b.record('hi', NoveltyReaction.finished);
        b.record('lo', NoveltyReaction.quickSkip);
      }
      expect(b.expectedShare('hi'), 0.5);
      expect(b.expectedShare('lo'), 0.05);
      for (var i = 0; i < 500; i++) {
        expect(b.sample('hi', r), inInclusiveRange(0.05, 0.5));
        expect(b.sample('lo', r), inInclusiveRange(0.05, 0.5));
      }
    });

    test('q moves up after finished new tracks and down after quick skips (per context)', () {
      final b = NoveltyBandit();
      final r = math.Random(4);
      double avg(String key) {
        var s = 0.0;
        for (var i = 0; i < 3000; i++) {
          s += b.sample(key, r);
        }
        return s / 3000;
      }

      final base = avg('evening|home');
      final sim = math.Random(5);
      // Evening at home: user finishes 60% of new tracks; morning at work: 5%.
      for (var i = 0; i < 60; i++) {
        b.recordEvent(
          sim.nextDouble() < 0.6 ? play(1, 0, context: ctxEveningHome) : skip(1, 0, context: ctxEveningHome),
        );
        b.recordEvent(
          sim.nextDouble() < 0.05 ? play(1, 0, context: ctxMorningWork) : skip(1, 0, context: ctxMorningWork),
        );
      }
      b.recordEvent(play(1, 0)); // no context: ignored
      b.recordEvent(play(1, 0, playedMs: 60000, endReason: EndReason.next, context: ctxMorningWork)); // neutral
      expect(avg('evening|home'), greaterThan(base + 0.1));
      expect(avg('morning|work'), lessThan(base - 0.05));
      expect(b.posteriors.keys, unorderedEquals(['evening|home', 'morning|work']));
    });

    test('json round trip', () {
      final b = NoveltyBandit()
        ..record('a', NoveltyReaction.finished)
        ..record('b', NoveltyReaction.quickSkip)
        ..record('c', NoveltyReaction.neutral);
      final json = b.toJson();
      expect(json.keys, unorderedEquals(['a', 'b']));
      final c = NoveltyBandit.fromJson({...json, 'bad': 'x'});
      expect(c.posterior('a'), b.posterior('a'));
      expect(c.posterior('b'), b.posterior('b'));
      expect(c.posteriors.containsKey('bad'), isFalse);
    });

    test('deterministic with a seeded Random', () {
      final b = NoveltyBandit();
      final s1 = [for (var i = 0; i < 10; i++) b.sample('k', math.Random(i))];
      final s2 = [for (var i = 0; i < 10; i++) b.sample('k', math.Random(i))];
      expect(s1, s2);
    });
  });
}
