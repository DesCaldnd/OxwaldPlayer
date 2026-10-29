import 'dart:math' as math;
import 'dart:typed_data';

import 'vectors.dart';

/// A kNN result.
class Neighbor {
  const Neighbor(this.id, this.similarity);

  final int id;
  final double similarity;

  @override
  bool operator ==(Object other) => other is Neighbor && other.id == id && other.similarity == similarity;

  @override
  int get hashCode => Object.hash(id, similarity);

  @override
  String toString() => 'Neighbor($id, ${similarity.toStringAsFixed(4)})';
}

/// Brute-force similarity index over all tracks (§7.1 step 6).
///
/// Vectors are L2-normalized once and stored in two flat [Float32List]s, so a
/// query is one pass of `N × (dMood + dStyle)` multiply-adds. All tracks must
/// share the mood and style dimensionality of the first one. Ids are kept in
/// ascending order; ties in similarity resolve to the smaller id, so results
/// are deterministic.
class VectorIndex {
  VectorIndex._(this.ids, this._mood, this._style, this.moodDims, this.styleDims, this.alpha);

  /// Builds the index from [vectors] (track id → vectors).
  factory VectorIndex(Map<int, TrackVectors> vectors, {double alpha = defaultMoodWeight}) {
    checkMoodWeight(alpha);
    // Tracks whose stored vectors contain NaN / Inf (a bad analysis result) are left out: one such row would turn
    // every cosine it takes part in into NaN.
    final ids = Int32List.fromList(
      [
        for (final e in vectors.entries)
          if (e.value.isFinite) e.key,
      ]..sort(),
    );
    final first = ids.isEmpty ? null : vectors[ids.first]!;
    final dm = first?.mood.length ?? 0, ds = first?.style.length ?? 0;
    final mood = Float32List(ids.length * dm), style = Float32List(ids.length * ds);
    for (var r = 0; r < ids.length; r++) {
      final v = vectors[ids[r]]!;
      if (v.mood.length != dm || v.style.length != ds) {
        throw ArgumentError('track ${ids[r]}: dims ${v.mood.length}+${v.style.length}, expected $dm+$ds');
      }
      _putNormalized(mood, r * dm, v.mood);
      _putNormalized(style, r * ds, v.style);
    }
    return VectorIndex._(ids, mood, style, dm, ds, alpha);
  }

  /// Track ids, ascending; row `r` of the index is `ids[r]`.
  final Int32List ids;
  final Float32List _mood, _style;
  final int moodDims, styleDims;

  /// Mood weight α of [similarity].
  final double alpha;

  int get length => ids.length;

  /// Row of [id], or -1.
  int rowOf(int id) {
    var lo = 0, hi = ids.length - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      final v = ids[mid];
      if (v == id) return mid;
      if (v < id) {
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return -1;
  }

  bool contains(int id) => rowOf(id) >= 0;

  /// Similarity of every row to [query], `sim = α·cos(mood) + (1 − α)·cos(style)`.
  Float64List similarities(TrackVectors query) {
    final q = _Query(query, moodDims, styleDims, alpha);
    final out = Float64List(ids.length);
    for (var r = 0; r < ids.length; r++) {
      out[r] = q.score(_mood, _style, r);
    }
    return out;
  }

  /// §8.1 multi-seed target for every row: `0.5·max_s + 0.5·mean_s` of
  /// [similarities]; all zeros without seeds.
  Float64List multiSeedSimilarities(List<TrackVectors> seeds) {
    final out = Float64List(ids.length);
    if (seeds.isEmpty) return out;
    final mx = Float64List(ids.length)..fillRange(0, ids.length, double.negativeInfinity);
    for (final s in seeds) {
      final q = _Query(s, moodDims, styleDims, alpha);
      for (var r = 0; r < ids.length; r++) {
        final v = q.score(_mood, _style, r);
        out[r] += v;
        if (v > mx[r]) mx[r] = v;
      }
    }
    final inv = 1 / seeds.length;
    for (var r = 0; r < ids.length; r++) {
      out[r] = 0.5 * mx[r] + 0.5 * out[r] * inv;
    }
    return out;
  }

  /// Similarity between two indexed tracks; 0 when either is missing.
  double similarityBetween(int a, int b) {
    final ra = rowOf(a), rb = rowOf(b);
    if (ra < 0 || rb < 0) return 0;
    var m = 0.0, s = 0.0;
    for (var i = 0; i < moodDims; i++) {
      m += _mood[ra * moodDims + i] * _mood[rb * moodDims + i];
    }
    for (var i = 0; i < styleDims; i++) {
      s += _style[ra * styleDims + i] * _style[rb * styleDims + i];
    }
    return alpha * m + (1 - alpha) * s;
  }

  /// Top [k] most similar tracks to [query], most similar first, skipping
  /// [exclude]. Uses a bounded min-heap (O(N log k)).
  List<Neighbor> knn(TrackVectors query, int k, {Set<int> exclude = const {}}) {
    if (k <= 0 || ids.isEmpty) return const [];
    final q = _Query(query, moodDims, styleDims, alpha);
    final heap = TopK(k);
    for (var r = 0; r < ids.length; r++) {
      final id = ids[r];
      if (exclude.contains(id)) continue;
      heap.offer(id, q.score(_mood, _style, r));
    }
    return heap.toSortedList();
  }

  /// Neighbours of an indexed track (the track itself is excluded).
  List<Neighbor> knnOf(int id, int k, {Set<int> exclude = const {}}) {
    final r = rowOf(id);
    if (r < 0) return const [];
    final v = TrackVectors(
      mood: Float32List.sublistView(_mood, r * moodDims, (r + 1) * moodDims),
      style: Float32List.sublistView(_style, r * styleDims, (r + 1) * styleDims),
    );
    return knn(v, k, exclude: {...exclude, id});
  }

  static void _putNormalized(Float32List dst, int off, Float32List v) {
    final n = norm(v);
    if (n == 0 || !n.isFinite) return;
    for (var i = 0; i < v.length; i++) {
      dst[off + i] = v[i] / n;
    }
  }
}

class _Query {
  _Query(TrackVectors v, this.dm, this.ds, double alpha)
    : mood = _scaled(v.mood, dm, alpha),
      style = _scaled(v.style, ds, 1 - alpha);

  final int dm, ds;
  final Float64List mood, style;

  /// Normalized, pre-multiplied by the weight; missing/extra dims are dropped
  /// or zero-filled.
  static Float64List _scaled(Float32List v, int dims, double w) {
    final out = Float64List(dims);
    final n = norm(v);
    if (n == 0 || !n.isFinite) return out;
    for (var i = 0; i < math.min(dims, v.length); i++) {
      out[i] = v[i] * w / n;
    }
    return out;
  }

  double score(Float32List m, Float32List s, int r) {
    var acc = 0.0;
    var o = r * dm;
    for (var i = 0; i < dm; i++) {
      acc += mood[i] * m[o + i];
    }
    o = r * ds;
    for (var i = 0; i < ds; i++) {
      acc += style[i] * s[o + i];
    }
    return acc;
  }
}

/// Bounded min-heap keeping the [k] best `(id, score)` pairs. Among equal
/// scores the smaller id ranks higher.
class TopK {
  TopK(this.k) : _ids = Int64List(k), _scores = Float64List(k);

  final int k;
  final Int64List _ids;
  final Float64List _scores;
  int _n = 0;

  int get length => _n;

  /// Worst kept score (heap root); `-∞` while not full.
  double get threshold => _n < k ? double.negativeInfinity : _scores[0];

  /// `true` when (a) ranks below (b).
  static bool _worse(double sa, int ia, double sb, int ib) => sa < sb || (sa == sb && ia > ib);

  void offer(int id, double score) {
    if (k <= 0 || score.isNaN) return;
    if (_n < k) {
      var i = _n++;
      while (i > 0) {
        final p = (i - 1) >> 1;
        if (!_worse(score, id, _scores[p], _ids[p])) break;
        _scores[i] = _scores[p];
        _ids[i] = _ids[p];
        i = p;
      }
      _scores[i] = score;
      _ids[i] = id;
      return;
    }
    if (!_worse(_scores[0], _ids[0], score, id)) return;
    var i = 0;
    while (true) {
      final l = 2 * i + 1;
      if (l >= _n) break;
      var c = l;
      final rr = l + 1;
      if (rr < _n && _worse(_scores[rr], _ids[rr], _scores[l], _ids[l])) c = rr;
      if (!_worse(_scores[c], _ids[c], score, id)) break;
      _scores[i] = _scores[c];
      _ids[i] = _ids[c];
      i = c;
    }
    _scores[i] = score;
    _ids[i] = id;
  }

  /// Best first.
  List<Neighbor> toSortedList() {
    final out = [for (var i = 0; i < _n; i++) Neighbor(_ids[i], _scores[i])];
    out.sort((a, b) {
      final c = b.similarity.compareTo(a.similarity);
      return c != 0 ? c : a.id.compareTo(b.id);
    });
    return out;
  }
}
