import 'dart:math' as math;

/// A ranked candidate entering diversification.
class RankedCandidate {
  const RankedCandidate({required this.id, required this.score, this.artist = '', this.isNew = false});

  final int id;
  final double score;

  /// Normalized artist key; empty = unknown, not constrained.
  final String artist;

  /// Belongs to the «new» pool (§8.3).
  final bool isNew;

  @override
  String toString() => 'RankedCandidate($id, ${score.toStringAsFixed(3)}, $artist${isNew ? ', new' : ''})';
}

/// Normalized artist key: trimmed, lower-case.
String normalizeArtist(String artist) => artist.trim().toLowerCase();

/// Whether position [i] (0-based) should come from the «new» pool so that
/// after `i + 1` picks the number of new ones is `round(q·(i + 1))`, given
/// [newSoFar] new picks before it (error diffusion: q = 0.2 → every 5th).
bool wantsNew(int i, int newSoFar, double q) => newSoFar < (q * (i + 1) + 0.5).floor();

/// MMR diversification with artist constraints and the familiar/new mix
/// (§8.2, §8.3).
///
/// Each step decides the pool by [wantsNew] for share [newShare], then picks
/// from it the candidate maximizing
/// `λ·rel(c) − (1 − λ)·max_{s ∈ picked} sim(c, s)`, where `rel` is the score
/// min-max normalized inside its pool. Constraints, relaxed only when no
/// candidate satisfies them (first the window, then the adjacency):
/// * at most [maxPerArtist] tracks of one artist in any [window] consecutive
///   positions;
/// * never the same artist twice in a row.
/// When the preferred pool has nothing satisfying the current level, the
/// other pool is tried before relaxing. [recentArtists] (oldest first) are
/// artists already played before the first position and count for the
/// constraints. Ties resolve to the higher score, then the smaller id.
List<RankedCandidate> diversify({
  required List<RankedCandidate> candidates,
  required int count,
  required double Function(int a, int b) similarity,
  double newShare = 0,
  double lambda = 0.7,
  int maxPerArtist = 2,
  int window = 10,
  List<String> recentArtists = const [],
}) {
  final pools = [
    _Pool([
      for (final c in candidates)
        if (!c.isNew) c,
    ]),
    _Pool([
      for (final c in candidates)
        if (c.isNew) c,
    ]),
  ];
  final out = <RankedCandidate>[];
  final artists = [...recentArtists];
  var newCount = 0;
  while (out.length < count && (pools[0].remaining > 0 || pools[1].remaining > 0)) {
    final preferNew = wantsNew(out.length, newCount, newShare);
    final order = preferNew ? [pools[1], pools[0]] : [pools[0], pools[1]];
    _Pick? pick;
    for (var level = 0; level < 3 && pick == null; level++) {
      for (final p in order) {
        pick = p.best(lambda, (a) => _allowed(a, artists, level, maxPerArtist, window));
        if (pick != null) break;
      }
    }
    final chosen = pick!.pool.take(pick.index);
    out.add(chosen);
    if (chosen.isNew) newCount++;
    artists.add(chosen.artist);
    for (final p in pools) {
      p.updateMaxSim(chosen.id, similarity);
    }
  }
  return out;
}

/// Level 0: window + adjacency; 1: adjacency only; 2: anything.
bool _allowed(String a, List<String> artists, int level, int maxPerArtist, int window) {
  if (a.isEmpty || level >= 2 || artists.isEmpty) return true;
  if (artists.last == a) return false;
  if (level == 1) return true;
  var n = 0;
  for (var i = math.max(0, artists.length - (window - 1)); i < artists.length; i++) {
    if (artists[i] == a) n++;
  }
  return n < maxPerArtist;
}

class _Pick {
  const _Pick(this.pool, this.index);
  final _Pool pool;
  final int index;
}

class _Pool {
  _Pool(List<RankedCandidate> items)
    : items = [...items]
        ..sort((a, b) {
          final c = b.score.compareTo(a.score);
          return c != 0 ? c : a.id.compareTo(b.id);
        }),
      taken = List<bool>.filled(items.length, false),
      maxSim = List<double>.filled(items.length, double.negativeInfinity) {
    if (this.items.isNotEmpty) {
      final hi = this.items.first.score, lo = this.items.last.score;
      rel = [for (final c in this.items) hi == lo ? 1.0 : (c.score - lo) / (hi - lo)];
    } else {
      rel = const [];
    }
    remaining = items.length;
  }

  final List<RankedCandidate> items;
  final List<bool> taken;
  final List<double> maxSim;
  late final List<double> rel;
  late int remaining;

  _Pick? best(double lambda, bool Function(String artist) allowed) {
    var bi = -1;
    var bv = double.negativeInfinity;
    for (var i = 0; i < items.length; i++) {
      if (taken[i] || !allowed(items[i].artist)) continue;
      final ms = maxSim[i] == double.negativeInfinity ? 0.0 : maxSim[i];
      final v = lambda * rel[i] - (1 - lambda) * ms;
      // Items are sorted by score desc / id asc, so `>` keeps the tie-break.
      if (v > bv) {
        bv = v;
        bi = i;
      }
    }
    return bi < 0 ? null : _Pick(this, bi);
  }

  RankedCandidate take(int i) {
    taken[i] = true;
    remaining--;
    return items[i];
  }

  void updateMaxSim(int picked, double Function(int a, int b) sim) {
    for (var i = 0; i < items.length; i++) {
      if (taken[i]) continue;
      final s = sim(items[i].id, picked);
      if (s > maxSim[i]) maxSim[i] = s;
    }
  }
}
