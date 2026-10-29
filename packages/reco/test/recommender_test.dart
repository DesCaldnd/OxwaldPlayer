import 'dart:math' as math;

import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_reco/oxwald_reco.dart';
import 'package:test/test.dart';

import 'diversify_test.dart' show expectArtistConstraints;
import 'helpers.dart';

class FixedContextScorer implements ContextScorer {
  FixedContextScorer(this.values);
  final Map<int, double> values;
  final calls = <int>[];

  @override
  double finishProbability(int trackId, ListeningContext context) {
    calls.add(trackId);
    return values[trackId] ?? 0;
  }
}

/// [n] music tracks over [artists] artists, random vectors, plus 3 books.
({List<Track> tracks, Map<int, TrackVectors> vectors}) library(int n, {int artists = 20, int seed = 1}) {
  final vectors = randomLibrary(n, seed: seed, mood: 8, style: 6);
  final tracks = [
    for (var i = 1; i <= n; i++) track(i, artist: 'Artist ${i % artists}'),
    for (var i = n + 1; i <= n + 3; i++) track(i, artist: 'Narrator', kind: TrackKind.book),
  ];
  final r = math.Random(seed + 100);
  for (var i = n + 1; i <= n + 3; i++) {
    vectors[i] = randomVectors(r, mood: 8, style: 6);
  }
  return (tracks: tracks, vectors: vectors);
}

/// [k] counted listens of [id] spread over the last [spreadDays] days, ending [endAgo] ago.
List<PlayEvent> listens(int id, int k, {int endAgo = 5 * day, int spacing = day, ListeningContext? context}) => [
  for (var i = 0; i < k; i++) play(id, nowMs - endAgo - i * spacing, context: context),
];

void main() {
  final clock = FakeClock(DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true));

  test('excludes books, hidden, disliked, excluded and seeds', () {
    final lib = library(60);
    final tracks = [for (final t in lib.tracks) t.id == 5 ? t.copyWith(hidden: true) : t];
    final ratings = {for (var i = 10; i < 20; i++) i: Rating.dislike, 3: Rating.like};
    final reco = Recommender(
      tracks: tracks,
      vectors: lib.vectors,
      ratings: ratings,
      clock: clock,
      random: math.Random(1),
    );
    final out = reco.generate(seeds: [1, 2], exclude: {7, 8}, count: 40, context: ctxEveningHome);
    final ids = out.map((r) => r.trackId).toSet();
    expect(ids, hasLength(out.length));
    expect(out.length, 40);
    for (final bad in [1, 2, 5, 7, 8, 61, 62, 63, for (var i = 10; i < 20; i++) i]) {
      expect(ids, isNot(contains(bad)), reason: '$bad');
    }
    expect(reco.tracks.containsKey(61), isFalse);
  });

  test('property: never disliked, artist constraints hold, deterministic', () {
    final r = math.Random(99);
    for (var trial = 0; trial < 25; trial++) {
      final lib = library(150, seed: trial, artists: 8 + r.nextInt(20));
      final ratings = {for (var i = 0; i < 30; i++) 1 + r.nextInt(150): i.isEven ? Rating.dislike : Rating.like};
      final events = [
        for (var i = 0; i < 200; i++)
          r.nextBool()
              ? play(1 + r.nextInt(150), nowMs - r.nextInt(60) * day - r.nextInt(day))
              : skip(1 + r.nextInt(150), nowMs - r.nextInt(60) * day - r.nextInt(day)),
      ];
      Recommender mk() => Recommender(
        tracks: lib.tracks,
        vectors: lib.vectors,
        ratings: ratings,
        events: events,
        clock: clock,
        random: math.Random(trial),
      );
      final seeds = [1 + r.nextInt(150), 1 + r.nextInt(150)];
      final a = mk().generate(seeds: seeds, context: ctxEveningHome);
      final b = mk().generate(seeds: seeds, context: ctxEveningHome);
      expect(a.map((x) => x.trackId), b.map((x) => x.trackId));
      expect(a.map((x) => x.score), b.map((x) => x.score));
      expect(a, hasLength(20));
      for (final x in a) {
        expect(ratings[x.trackId], isNot(Rating.dislike));
      }
      final byId = {for (final t in lib.tracks) t.id: t};
      expectArtistConstraints([for (final x in a) normalizeArtist(byId[x.trackId]!.artist)]);
    }
  });

  test('closest to the seeds ranks first; score = Σ weighted components', () {
    final vectors = {
      1: TrackVectors.of([1, 0, 0], [1, 0]),
      2: TrackVectors.of([0.99, 0.1, 0], [1, 0.05]),
      3: TrackVectors.of([0, 1, 0], [0, 1]),
      4: TrackVectors.of([0, 0, 1], [-1, 0]),
    };
    final reco = Recommender(
      tracks: [for (var i = 1; i <= 4; i++) track(i, artist: 'a$i')],
      vectors: vectors,
      clock: clock,
      random: math.Random(1),
    );
    final out = reco.generate(seeds: [1], context: ctxEveningHome, count: 3);
    expect(out.first.trackId, 2);
    expect(out.first.components.sim, closeTo(similarity(vectors[1]!, vectors[2]!), 1e-5));
    for (final r in out) {
      expect(r.components.score(reco.config.weights), closeTo(r.score, 1e-9));
      expect(r.hint, RecoHint.newForYou);
      expect(r.components.contextWeight, 0);
      expect(r.components.ctx, inInclusiveRange(0, 1));
    }
    expect(out.first.toString(), contains('newForYou'));
    expect(out.first.components.toString(), contains('sim='));
    expect(reco.generate(seeds: [1], context: ctxEveningHome, count: 0), isEmpty);
  });

  test('sessionVector acts as a seed; tracks without vectors stay candidates', () {
    final vectors = {
      1: TrackVectors.of([1, 0], [1, 0]),
      2: TrackVectors.of([0, 1], [0, 1]),
    };
    final reco = Recommender(
      tracks: [
        track(1, artist: 'a'),
        track(2, artist: 'b'),
        track(3, artist: 'c'),
      ],
      vectors: vectors,
      clock: clock,
      random: math.Random(1),
    );
    final out = reco.generate(sessionVector: TrackVectors.of([0, 1], [0, 1]), context: ctxEveningHome);
    expect(out.first.trackId, 2);
    expect(out.map((r) => r.trackId), contains(3));
    expect(out.firstWhere((r) => r.trackId == 3).components.sim, 0);
  });

  group('signals', () {
    // Equal vectors → equal sim; only history differs.
    final same = TrackVectors.of([1, 0], [1, 0]);
    Map<int, TrackVectors> vecs(int n) => {for (var i = 1; i <= n; i++) i: same};
    List<Track> tr(int n) => [for (var i = 1; i <= n; i++) track(i, artist: 'a$i')];

    test('recent play demotes, quick skips demote, like promotes, fresh bonus', () {
      final events = [
        ...listens(2, 5, endAgo: 30 * minute), // familiar, just played
        ...listens(3, 5), // familiar, 5 days ago
        ...listens(4, 5),
        for (var i = 0; i < 4; i++) skip(4, nowMs - (6 + i) * day), // 4 of 9 quick skips
        ...listens(5, 5),
      ];
      final tracks = [for (final t in tr(6)) t.id == 6 ? t.copyWith(addedAt: nowMs - 2 * day) : t];
      final reco = Recommender(
        tracks: tracks,
        vectors: vecs(6),
        events: events,
        ratings: {5: Rating.like},
        clock: clock,
        random: math.Random(1),
      );
      final out = {
        for (final r in reco.generate(seeds: [1], context: ctxEveningHome)) r.trackId: r,
      };
      expect(out[2]!.components.recent, 1);
      expect(out[3]!.components.recent, 0);
      expect(out[4]!.components.skip, closeTo(4 / 9, 1e-12));
      expect(out[5]!.components.like, 1);
      expect(out[6]!.components.fresh, closeTo(1 - 2 / 14, 1e-9));
      expect(out[5]!.score, greaterThan(out[3]!.score));
      expect(out[3]!.score, greaterThan(out[4]!.score));
      expect(out[4]!.score, greaterThan(out[2]!.score));
      expect(out[3]!.components.taste, greaterThan(0.99));
    });

    test('hints: newForYou (< 3 listens), longNotHeard (> 30 days), none', () {
      final events = [
        ...listens(2, 2), // new
        ...listens(3, 3, endAgo: 31 * day), // familiar, long not heard
        ...listens(4, 3, endAgo: 10 * day), // familiar
      ];
      final reco = Recommender(tracks: tr(4), vectors: vecs(4), events: events, clock: clock, random: math.Random(1));
      final out = {
        for (final r in reco.generate(seeds: [1], context: ctxEveningHome)) r.trackId: r.hint,
      };
      expect(out, {2: RecoHint.newForYou, 3: RecoHint.longNotHeard, 4: RecoHint.none});
    });
  });

  test('share of new ≈ q drawn by Thompson sampling, within [5%, 50%]', () {
    final lib = library(400, artists: 50);
    // Tracks 1..200 familiar.
    final events = [for (var i = 1; i <= 200; i++) ...listens(i, 3, endAgo: 4 * day)];
    for (var s = 0; s < 10; s++) {
      final reco = Recommender(
        tracks: lib.tracks,
        vectors: lib.vectors,
        events: events,
        clock: clock,
        random: math.Random(s),
      );
      final out = reco.generate(seeds: [1], context: ctxEveningHome, count: 20);
      final q = reco.lastNewShare!;
      expect(q, inInclusiveRange(0.05, 0.5));
      final nNew = out.where((r) => r.hint == RecoHint.newForYou).length;
      expect(nNew, (q * 20 + 0.5).floor());
      for (final r in out) {
        expect(r.trackId <= 200, r.hint != RecoHint.newForYou);
      }
    }
  });

  test('bandit is shared: reactions in a context raise its q', () {
    final lib = library(300, artists: 50);
    final events = [for (var i = 1; i <= 150; i++) ...listens(i, 3, endAgo: 4 * day)];
    final bandit = NoveltyBandit();
    double meanNew(int seeds) {
      var s = 0;
      for (var i = 0; i < seeds; i++) {
        final reco = Recommender(
          tracks: lib.tracks,
          vectors: lib.vectors,
          events: events,
          bandit: bandit,
          clock: clock,
          random: math.Random(i),
        );
        s += reco.generate(seeds: [1], context: ctxEveningHome).where((r) => r.hint == RecoHint.newForYou).length;
      }
      return s / seeds;
    }

    final before = meanNew(20);
    for (var i = 0; i < 40; i++) {
      bandit.recordEvent(play(200, nowMs, context: ctxEveningHome));
    }
    expect(meanNew(20), greaterThan(before + 2));
  });

  test('context: w3 = 0 below 300 events; above, the scorer reorders and is consulted lazily', () {
    final lib = library(200, artists: 50);
    final few = [for (var i = 1; i <= 50; i++) ...listens(i, 3)];
    final scorer = FixedContextScorer({150: 1});
    var reco = Recommender(
      tracks: lib.tracks,
      vectors: lib.vectors,
      events: few,
      contextScorer: scorer,
      clock: clock,
      random: math.Random(1),
    );
    var out = reco.generate(seeds: [1], context: ctxEveningHome, count: 10);
    expect(out.first.components.contextWeight, 0);
    expect(scorer.calls, hasLength(10)); // only for the emitted ones

    final many = [for (var i = 1; i <= 200; i++) ...listens(i, 5, spacing: h, endAgo: 4 * day)];
    const strong = RecoConfig(weights: RecoWeights(contextMax: 50, contextTau: 1), shortlist: 20);
    scorer.calls.clear();
    reco = Recommender(
      tracks: lib.tracks,
      vectors: lib.vectors,
      events: many,
      contextScorer: scorer,
      config: strong,
      clock: clock,
      random: math.Random(1),
    );
    out = reco.generate(seeds: [1], context: ctxEveningHome, count: 10);
    expect(out.first.components.contextWeight, closeTo(50, 1e-6));
    expect(out.map((r) => r.trackId), contains(150));
    expect(out.firstWhere((r) => r.trackId == 150).components.ctx, 1);
  });

  test('lazy ctx shortlist equals exhaustive scoring', () {
    final lib = library(300, artists: 300);
    final r = math.Random(3);
    final values = {for (var i = 1; i <= 300; i++) i: r.nextDouble()};
    final events = [for (var i = 1; i <= 120; i++) ...listens(i, 3, spacing: h)];
    List<int> run(int shortlist) => Recommender(
      tracks: lib.tracks,
      vectors: lib.vectors,
      events: events,
      contextScorer: FixedContextScorer(values),
      config: RecoConfig(
        weights: const RecoWeights(contextMax: 0.8, contextMinEvents: 0, contextTau: 1),
        shortlist: shortlist,
        mmrLambda: 1,
      ),
      clock: clock,
      random: math.Random(1),
    ).generate(seeds: [1, 2], context: ctxEveningHome).map((x) => x.trackId).toList();
    // λ = 1 and distinct artists: output = per-pool top by full score, so a
    // pruned 20-shortlist must give exactly the exhaustive result.
    final small = run(20), all = run(1000);
    expect(small.length, 20);
    expect(small, all);
  });

  test('default LiftContextScorer is built from events', () {
    final lib = library(50, artists: 25);
    final events = [
      for (var i = 1; i <= 50; i++) ...listens(i, 7, spacing: h, context: i <= 25 ? ctxEveningHome : ctxMorningWork),
    ];
    final reco = Recommender(
      tracks: lib.tracks,
      vectors: lib.vectors,
      events: events,
      clock: clock,
      random: math.Random(1),
    );
    expect(reco.contextScorer, isA<LiftContextScorer>());
    final p1 = reco.contextScorer.finishProbability(1, ctxEveningHome);
    final p40 = reco.contextScorer.finishProbability(40, ctxEveningHome);
    expect(p1, greaterThan(p40));
    final out = reco.generate(seeds: [1], context: ctxEveningHome);
    expect(out.first.components.contextWeight, greaterThan(0));
    final empty = Recommender(tracks: const [], vectors: const {}, clock: clock, random: math.Random(1));
    expect(empty.generate(context: ctxEveningHome), isEmpty);
  });

  test('perf: generate over 20 000 tracks × 134 dims', () {
    final vectors = randomLibrary(20000);
    final tracks = [for (var i = 1; i <= 20000; i++) track(i, artist: 'A${i % 900}')];
    final r = math.Random(4);
    final events = [
      for (var i = 0; i < 5000; i++)
        play(
          1 + r.nextInt(20000),
          nowMs - r.nextInt(200) * day - r.nextInt(day),
          context: i.isEven ? ctxEveningHome : ctxMorningWork,
        ),
    ];
    final sw = Stopwatch()..start();
    final reco = Recommender(tracks: tracks, vectors: vectors, events: events, clock: clock, random: math.Random(1));
    final build = sw.elapsedMilliseconds;
    final times = <int>[];
    for (var i = 0; i < 5; i++) {
      sw.reset();
      final out = reco.generate(seeds: [1, 2, 3], context: ctxEveningHome);
      times.add(sw.elapsedMilliseconds);
      expect(out, hasLength(20));
    }
    times.sort();
    // ignore: avoid_print
    print('generate 20k: build $build ms, median ${times[2]} ms, max ${times.last} ms');
    expect(times[2], lessThan(1500));
  });
}
