import 'dart:math' as math;

import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_stats/oxwald_stats.dart';

import 'vector_index.dart';
import 'vectors.dart';

/// `ctx(c)` (§8.2): probability of finishing track [trackId] in [context],
/// in [0, 1]; 0.5 = no information. The FM model (§8.4) will implement this
/// interface later.
abstract interface class ContextScorer {
  double finishProbability(int trackId, ListeningContext context);
}

/// Neutral scorer: always 0.5.
class NeutralContextScorer implements ContextScorer {
  const NeutralContextScorer();

  @override
  double finishProbability(int trackId, ListeningContext context) => 0.5;
}

/// Default [ContextScorer] built on [ContextProfile.lift] (§7.5).
///
/// For each context feature known in the current context and observed in the
/// track's profile, takes `ln lift(feature, bin)` (Laplace-smoothed, so
/// finite); averages them (`m`), shrinks by the profile size
/// `conf = total / (total + priorListens)` and maps through a logistic:
///
/// `p = 1 / (1 + exp(−gain · conf · m))`.
///
/// A track with fewer than [minListens] contextual listens borrows a profile
/// blended ([ContextProfile.blend]) from its [neighbours] nearest tracks (by
/// [index]) that do have one, weighted by `max(sim, 0)`. No profile at all →
/// 0.5. Blended profiles are cached; build a new scorer when profiles change.
class LiftContextScorer implements ContextScorer {
  LiftContextScorer(
    this.profiles, {
    Map<int, TrackVectors> vectors = const {},
    double moodWeight = defaultMoodWeight,
    this.neighbours = 10,
    this.minListens = 3,
    this.priorListens = 5,
    this.gain = 1.5,
    this.alpha = 1,
  }) : _vectors = vectors,
       _index = VectorIndex({
         for (final e in vectors.entries)
           if ((profiles[e.key]?.total ?? 0) >= minListens) e.key: e.value,
       }, alpha: moodWeight);

  final Map<int, ContextProfile> profiles;
  final Map<int, TrackVectors> _vectors;
  final VectorIndex _index;
  final int neighbours;
  final double minListens, priorListens, gain, alpha;
  final Map<int, ContextProfile> _cache = {};

  /// Own profile when it has [minListens], else the neighbour blend.
  ContextProfile profileOf(int trackId) {
    final own = profiles[trackId];
    if (own != null && own.total >= minListens) return own;
    return _cache.putIfAbsent(trackId, () {
      final v = _vectors[trackId];
      if (v == null) return own ?? ContextProfile.empty;
      final nn = _index.knn(v, neighbours, exclude: {trackId});
      final blended = ContextProfile.blend(
        [for (final n in nn) profiles[n.id]!],
        [for (final n in nn) math.max(0.0, n.similarity)],
      );
      return blended.total > 0 ? blended : own ?? ContextProfile.empty;
    });
  }

  @override
  double finishProbability(int trackId, ListeningContext context) =>
      probabilityFor(profileOf(trackId), context, priorListens: priorListens, gain: gain, alpha: alpha);

  /// The formula above for a given [profile].
  static double probabilityFor(
    ContextProfile profile,
    ListeningContext context, {
    double priorListens = 5,
    double gain = 1.5,
    double alpha = 1,
  }) {
    if (profile.total <= 0) return 0.5;
    var sum = 0.0, n = 0;
    for (final f in ContextFeature.values) {
      final bin = f.binOf(context);
      if (bin == null || profile.observed(f) <= 0) continue;
      sum += math.log(profile.lift(f, bin, alpha: alpha));
      n++;
    }
    if (n == 0) return 0.5;
    final conf = profile.total / (profile.total + priorListens);
    return 1 / (1 + math.exp(-gain * conf * sum / n));
  }
}
