import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_reco/oxwald_reco.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  group('w3 curve', () {
    const w = RecoWeights();
    test('0 below 300 events, saturating to contextMax', () {
      expect(w.contextWeight(0), 0);
      expect(w.contextWeight(299), 0);
      expect(w.contextWeight(300), 0);
      expect(w.contextWeight(1000), closeTo(0.3 * (1 - 0.36787944), 1e-6));
      expect(w.contextWeight(2000), closeTo(0.27, 0.01));
      expect(w.contextWeight(100000), closeTo(0.3, 1e-6));
      var prev = 0.0;
      for (var n = 300; n < 5000; n += 100) {
        expect(w.contextWeight(n), greaterThanOrEqualTo(prev));
        prev = w.contextWeight(n);
      }
      expect(const RecoWeights(contextMax: 0).contextWeight(5000), 0);
    });
  });

  group('recent(c)', () {
    test('1 below 2 h, 0 from 3 days, smooth and monotone between', () {
      expect(recentPenalty(null), 0);
      expect(recentPenalty(0), 1);
      expect(recentPenalty(-5), 1);
      expect(recentPenalty(2 * h - 1), 1);
      expect(recentPenalty(2 * h), closeTo(1, 1e-12));
      expect(recentPenalty(3 * day), 0);
      expect(recentPenalty(10 * day), 0);
      var prev = 1.0;
      for (var t = 2 * h; t < 3 * day; t += h) {
        final v = recentPenalty(t);
        expect(v, lessThanOrEqualTo(prev));
        expect(v, inInclusiveRange(0, 1));
        prev = v;
      }
      // Geometric midpoint of 2 h and 72 h (12 h) is the inflection: 0.5.
      expect(recentPenalty(12 * h), closeTo(0.5, 1e-9));
      // Continuous at the ends.
      expect(recentPenalty(2 * h + 1000), closeTo(1, 1e-6));
      expect(recentPenalty(3 * day - 1000), closeTo(0, 1e-6));
    });
  });

  test('decayWeight: half-life 14 days', () {
    const hl = Duration(days: 14);
    expect(decayWeight(0, hl), 1);
    expect(decayWeight(-day, hl), 1);
    expect(decayWeight(14 * day, hl), closeTo(0.5, 1e-12));
    expect(decayWeight(28 * day, hl), closeTo(0.25, 1e-12));
  });

  group('histories', () {
    test('counted listens, last plays and 30-day quick-skip share', () {
      final events = [
        play(1, nowMs - 40 * day), // counted, outside window
        play(1, nowMs - 2 * day), // counted
        skip(1, nowMs - day), // quick skip (most recent play)
        play(1, nowMs - h, playedMs: 10000, endReason: EndReason.stopped), // not counted, not a skip
        skip(2, nowMs - 31 * day), // outside
        play(2, nowMs - 3 * day, playedMs: 40000, endReason: EndReason.next), // counted, late skip
      ];
      final hs = buildHistories(events, nowMs: nowMs);
      final h1 = hs[1]!;
      expect(h1.countedListens, 2);
      expect(h1.lastCounted, nowMs - 2 * day);
      expect(h1.lastPlayedAny, nowMs - h);
      expect(h1.windowPlays, 3);
      expect(h1.windowQuickSkips, 1);
      expect(h1.skipShare, closeTo(1 / 3, 1e-12));
      final h2 = hs[2]!;
      expect(h2.skipShare, 0);
      expect(h2.windowPlays, 1);
      expect(TrackHistory().skipShare, 0);
    });
  });

  group('taste vector', () {
    final vectors = {
      1: TrackVectors.of([2, 0], [1, 0], valence: 8, arousal: 2),
      2: TrackVectors.of([0, 1], [0, 3], valence: 2, arousal: 8),
      3: TrackVectors.of([0, 0], [0, 0]),
    };

    test('null without contributions', () {
      expect(buildTasteVector(events: [], vectors: vectors, nowMs: nowMs), isNull);
      expect(buildTasteVector(events: [skip(1, nowMs)], vectors: vectors, nowMs: nowMs), isNull);
      expect(buildTasteVector(events: [play(99, nowMs)], vectors: vectors, nowMs: nowMs), isNull);
    });

    test('decayed average of normalized embeddings; likes weigh double', () {
      final t = buildTasteVector(events: [play(1, nowMs), play(2, nowMs - 14 * day)], vectors: vectors, nowMs: nowMs)!;
      // weights 1 and 0.5 → mood (1, 0.5)/1.5
      expect(t.mood[0], closeTo(1 / 1.5, 1e-6));
      expect(t.mood[1], closeTo(0.5 / 1.5, 1e-6));
      expect(t.valence, closeTo((8 + 0.5 * 2) / 1.5, 1e-6));
      expect(t.arousal, closeTo((2 + 0.5 * 8) / 1.5, 1e-6));

      final liked = buildTasteVector(events: [play(1, nowMs)], vectors: vectors, nowMs: nowMs, likes: [2])!;
      // listen 1 + like 2 → mood (1, 2)/3
      expect(liked.mood[0], closeTo(1 / 3, 1e-6));
      expect(liked.mood[1], closeTo(2 / 3, 1e-6));

      final oldLike = buildTasteVector(
        events: [play(1, nowMs)],
        vectors: vectors,
        nowMs: nowMs,
        likes: [2],
        likedAt: {2: nowMs - 14 * day},
      )!;
      expect(oldLike.mood[1], closeTo(1 / 2, 1e-6));
    });

    test('zero vectors contribute weight but no direction', () {
      final t = buildTasteVector(events: [play(1, nowMs), play(3, nowMs)], vectors: vectors, nowMs: nowMs)!;
      expect(t.mood[0], closeTo(0.5, 1e-6));
      expect(cosine(t.mood, [1, 0]), closeTo(1, 1e-6));
    });
  });
}
