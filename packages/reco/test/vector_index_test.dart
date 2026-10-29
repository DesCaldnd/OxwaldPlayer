import 'dart:math' as math;

import 'package:oxwald_reco/oxwald_reco.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  test('knn equals brute force with exclusion, best first', () {
    final lib = randomLibrary(500, mood: 12, style: 8);
    final idx = VectorIndex(lib, alpha: 0.6);
    final q = randomVectors(math.Random(9), mood: 12, style: 8);
    final exclude = {1, 2, 3, 50};
    final res = idx.knn(q, 10, exclude: exclude);
    final brute = [
      for (final e in lib.entries)
        if (!exclude.contains(e.key)) Neighbor(e.key, similarity(q, e.value, alpha: 0.6)),
    ]..sort((a, b) => b.similarity.compareTo(a.similarity));
    expect(res.map((n) => n.id), brute.take(10).map((n) => n.id));
    for (var i = 0; i < 10; i++) {
      expect(res[i].similarity, closeTo(brute[i].similarity, 1e-5));
    }
    expect(res.any((n) => exclude.contains(n.id)), isFalse);
  });

  test('k larger than the library returns everything; k <= 0 nothing', () {
    final idx = VectorIndex(randomLibrary(5, mood: 3, style: 2));
    expect(idx.knn(TrackVectors.of([1, 0, 0], [1, 0]), 100), hasLength(5));
    expect(idx.knn(TrackVectors.of([1, 0, 0], [1, 0]), 0), isEmpty);
    expect(VectorIndex({}).knn(TrackVectors.of([1], [1]), 3), isEmpty);
    expect(VectorIndex({}).length, 0);
  });

  test('ties resolve to the smaller id, deterministically', () {
    final v = TrackVectors.of([1, 0], [1, 0]);
    final idx = VectorIndex({
      5: v,
      3: v,
      9: v,
      1: TrackVectors.of([0, 1], [0, 1]),
    });
    expect(idx.knn(v, 2).map((n) => n.id), [3, 5]);
    expect(idx.ids, [1, 3, 5, 9]);
  });

  test('rowOf / contains / similarityBetween / knnOf', () {
    final lib = randomLibrary(50, mood: 4, style: 3);
    final idx = VectorIndex(lib);
    expect(idx.rowOf(1), 0);
    expect(idx.rowOf(50), 49);
    expect(idx.rowOf(51), -1);
    expect(idx.rowOf(0), -1);
    expect(idx.contains(7), isTrue);
    expect(idx.similarityBetween(3, 4), closeTo(similarity(lib[3]!, lib[4]!), 1e-5));
    expect(idx.similarityBetween(3, 99), 0);
    final nn = idx.knnOf(3, 5);
    expect(nn.map((n) => n.id), isNot(contains(3)));
    expect(nn.first.id, idx.knn(lib[3]!, 2, exclude: {3}).first.id);
    expect(idx.knnOf(999, 5), isEmpty);
  });

  test('similarities and multiSeedSimilarities match the scalar formulas', () {
    final lib = randomLibrary(40, mood: 6, style: 5);
    final idx = VectorIndex(lib);
    final r = math.Random(3);
    final seeds = [for (var i = 0; i < 3; i++) randomVectors(r, mood: 6, style: 5)];
    final ms = idx.multiSeedSimilarities(seeds);
    final s0 = idx.similarities(seeds[0]);
    for (var row = 0; row < idx.length; row++) {
      final v = lib[idx.ids[row]]!;
      expect(ms[row], closeTo(multiSeedScore(v, seeds), 1e-5));
      expect(s0[row], closeTo(similarity(v, seeds[0]), 1e-5));
    }
    expect(idx.multiSeedSimilarities([]).every((x) => x == 0), isTrue);
  });

  test('zero vectors have similarity 0; mismatched dims throw', () {
    final idx = VectorIndex({
      1: TrackVectors.of([0, 0], [0, 0]),
      2: TrackVectors.of([1, 0], [1, 0]),
    });
    expect(idx.similarities(TrackVectors.of([1, 0], [1, 0]))[0], 0);
    expect(idx.similarities(TrackVectors.of([0, 0], [0, 0]))[1], 0);
    expect(
      () => VectorIndex({
        1: TrackVectors.of([1, 0], [1]),
        2: TrackVectors.of([1], [1]),
      }),
      throwsArgumentError,
    );
    expect(() => VectorIndex({}, alpha: 2), throwsRangeError);
  });

  group('TopK', () {
    test('keeps the k best', () {
      final t = TopK(3);
      expect(t.threshold, double.negativeInfinity);
      for (final (id, s) in [(1, 0.1), (2, 0.9), (3, 0.5), (4, 0.7), (5, 0.2), (6, double.nan), (7, 0.7)]) {
        t.offer(id, s);
      }
      expect(t.length, 3);
      expect(t.toSortedList(), [const Neighbor(2, 0.9), const Neighbor(4, 0.7), const Neighbor(7, 0.7)]);
      expect(t.threshold, 0.7);
      t.offer(3, 0.7); // ties with the worst but smaller id → replaces 7
      expect(t.toSortedList().map((n) => n.id), [2, 3, 4]);
    });
    test('random stream property', () {
      final r = math.Random(5);
      for (var trial = 0; trial < 50; trial++) {
        final k = 1 + r.nextInt(10);
        final t = TopK(k);
        final all = <Neighbor>[];
        for (var i = 0; i < 1 + r.nextInt(60); i++) {
          final s = (r.nextInt(20)) / 20.0;
          t.offer(i, s);
          all.add(Neighbor(i, s));
        }
        all.sort((a, b) {
          final c = b.similarity.compareTo(a.similarity);
          return c != 0 ? c : a.id.compareTo(b.id);
        });
        expect(t.toSortedList(), all.take(k).toList());
      }
    });
    test('k = 0 ignores everything', () {
      final t = TopK(0)..offer(1, 1);
      expect(t.length, 0);
    });
    test('Neighbor value semantics', () {
      expect(const Neighbor(1, 0.5), const Neighbor(1, 0.5));
      expect(const Neighbor(1, 0.5).hashCode, const Neighbor(1, 0.5).hashCode);
      expect(const Neighbor(1, 0.5).toString(), 'Neighbor(1, 0.5000)');
    });
  });

  group('non-finite vectors', () {
    test('NaN / Inf tracks are left out of the index and never poison rankings', () {
      final index = VectorIndex({
        1: TrackVectors.of([1, 0], [1, 0]),
        2: TrackVectors.of([double.nan, 0], [1, 0]),
        3: TrackVectors.of([0.9, 0.1], [1, 0]),
        4: TrackVectors.of([1, 0], [1, 0], valence: double.nan),
        5: TrackVectors.of([1, 0], [double.infinity, 0]),
      });
      expect(index.ids.toList(), [1, 3]);
      final sims = index.similarities(TrackVectors.of([1, 0], [1, 0]));
      expect(sims.every((v) => v.isFinite), isTrue);
      expect(index.knn(TrackVectors.of([1, 0], [1, 0]), 5).map((n) => n.id), [1, 3]);
    });

    test('a non-finite query scores 0 instead of NaN', () {
      final index = VectorIndex({
        1: TrackVectors.of([1, 0], [1, 0]),
        2: TrackVectors.of([0, 1], [0, 1]),
      });
      final q = TrackVectors.of([double.nan, 1], [1, 0]);
      expect(index.similarities(q).every((v) => v.isFinite), isTrue);
      expect(index.multiSeedSimilarities([q]).every((v) => v.isFinite), isTrue);
    });
  });
}
