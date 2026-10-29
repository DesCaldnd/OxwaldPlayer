import 'dart:math' as math;

import 'package:oxwald_reco/oxwald_reco.dart';
import 'package:test/test.dart';

/// Checks the artist constraints on [out] (with [prefix] before it).
void expectArtistConstraints(List<String> artists, {int window = 10, int max = 2}) {
  for (var i = 1; i < artists.length; i++) {
    if (artists[i].isNotEmpty) expect(artists[i], isNot(artists[i - 1]), reason: 'adjacent at $i: $artists');
  }
  for (var i = 0; i + window <= artists.length; i++) {
    final counts = <String, int>{};
    for (final a in artists.sublist(i, i + window)) {
      if (a.isNotEmpty) counts[a] = (counts[a] ?? 0) + 1;
    }
    for (final e in counts.entries) {
      expect(e.value, lessThanOrEqualTo(max), reason: 'window $i: $artists');
    }
  }
}

double noSim(int a, int b) => 0;

void main() {
  test('wantsNew distributes the share evenly', () {
    var n = 0;
    final picks = <bool>[];
    for (var i = 0; i < 20; i++) {
      final w = wantsNew(i, n, 0.2);
      if (w) n++;
      picks.add(w);
    }
    expect(n, 4);
    expect(picks.indexOf(true), 2);
    expect(wantsNew(0, 0, 0), isFalse);
    expect(wantsNew(0, 0, 1), isTrue);
  });

  test('pure relevance order without similarity or artists (λ = 1)', () {
    final c = [for (var i = 0; i < 10; i++) RankedCandidate(id: i, score: i.toDouble())];
    final out = diversify(candidates: c, count: 5, similarity: noSim, lambda: 1);
    expect(out.map((x) => x.id), [9, 8, 7, 6, 5]);
  });

  test('MMR prefers a less similar candidate over a near-duplicate', () {
    final c = [
      const RankedCandidate(id: 1, score: 1.0),
      const RankedCandidate(id: 2, score: 0.95),
      const RankedCandidate(id: 3, score: 0.6),
      const RankedCandidate(id: 4, score: 0.0),
    ];
    double sim(int a, int b) => (a <= 2 && b <= 2) ? 0.99 : 0.0;
    final out = diversify(candidates: c, count: 3, similarity: sim);
    expect(out.map((x) => x.id), [1, 3, 2]);
  });

  test('never the same artist twice in a row, at most 2 per 10', () {
    // Highest scores all by one artist.
    final c = [
      for (var i = 0; i < 10; i++) RankedCandidate(id: i, score: 10.0 - i * 0.01, artist: 'a'),
      for (var i = 10; i < 40; i++) RankedCandidate(id: i, score: 1.0 - i * 0.01, artist: 'x${i % 6}'),
    ];
    final out = diversify(candidates: c, count: 25, similarity: noSim);
    expectArtistConstraints(out.map((x) => x.artist).toList());
    expect(out.first.artist, 'a');
    expect(out.where((x) => x.artist == 'a').length, lessThanOrEqualTo(6));
  });

  test('relaxes the window, then adjacency, only when unavoidable', () {
    final single = [for (var i = 0; i < 5; i++) RankedCandidate(id: i, score: 5.0 - i, artist: 'a')];
    expect(diversify(candidates: single, count: 5, similarity: noSim), hasLength(5));
    final two = [
      for (var i = 0; i < 4; i++) RankedCandidate(id: i, score: 5.0 - i, artist: 'a'),
      for (var i = 4; i < 8; i++) RankedCandidate(id: i, score: 5.0 - i, artist: 'b'),
    ];
    final out = diversify(candidates: two, count: 8, similarity: noSim).map((x) => x.artist).toList();
    // Window relaxed (4 of each), but alternation kept.
    for (var i = 1; i < out.length; i++) {
      expect(out[i], isNot(out[i - 1]));
    }
  });

  test('unknown artist is unconstrained; recentArtists continue the window', () {
    final c = [for (var i = 0; i < 4; i++) RankedCandidate(id: i, score: 4.0 - i)];
    expect(diversify(candidates: c, count: 4, similarity: noSim).map((x) => x.id), [0, 1, 2, 3]);
    final d = [
      const RankedCandidate(id: 1, score: 2, artist: 'a'),
      const RankedCandidate(id: 2, score: 1, artist: 'b'),
    ];
    expect(diversify(candidates: d, count: 1, similarity: noSim, recentArtists: ['a']).single.id, 2);
    expect(diversify(candidates: d, count: 1, similarity: noSim, recentArtists: ['a', 'c', 'a', 'd']).single.id, 2);
  });

  test('new share and pool fallback', () {
    final c = [
      for (var i = 0; i < 30; i++) RankedCandidate(id: i, score: 1.0, artist: 'f$i'),
      for (var i = 30; i < 33; i++) RankedCandidate(id: i, score: 0.1, artist: 'n$i', isNew: true),
    ];
    final out = diversify(candidates: c, count: 20, similarity: noSim, newShare: 0.25);
    expect(out.where((x) => x.isNew).length, 3); // only 3 available → rest familiar
    final allNew = diversify(candidates: c, count: 10, similarity: noSim, newShare: 0.5);
    expect(allNew.where((x) => x.isNew).length, 3);
    final few = diversify(candidates: c.sublist(30), count: 10, similarity: noSim);
    expect(few, hasLength(3));
    expect(diversify(candidates: const [], count: 3, similarity: noSim), isEmpty);
    expect(c.first.toString(), contains('RankedCandidate(0'));
    expect(c.last.toString(), contains('new'));
  });

  test('property: random inputs satisfy constraints when avoidable', () {
    final r = math.Random(17);
    for (var trial = 0; trial < 200; trial++) {
      final nArtists = 6 + r.nextInt(10);
      final c = [
        for (var i = 0; i < 40 + r.nextInt(80); i++)
          RankedCandidate(id: i, score: r.nextDouble(), artist: 'a${r.nextInt(nArtists)}', isNew: r.nextBool()),
      ];
      final out = diversify(
        candidates: c,
        count: 20,
        similarity: (a, b) => ((a * 31 + b * 17) % 100) / 100,
        newShare: 0.05 + r.nextDouble() * 0.45,
      );
      expect(out, hasLength(20));
      expect(out.map((x) => x.id).toSet(), hasLength(20));
      expectArtistConstraints(out.map((x) => x.artist).toList());
    }
  });

  test('normalizeArtist', () => expect(normalizeArtist('  ABBA '), 'abba'));
}
