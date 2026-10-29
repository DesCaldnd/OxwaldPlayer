import 'dart:math' as math;

import 'package:oxwald_core/oxwald_core.dart';

/// Beta(a, b) posterior of the «new track is accepted» probability.
class BetaPosterior {
  const BetaPosterior(this.a, this.b);

  final double a, b;

  double get mean => a / (a + b);

  BetaPosterior success([double w = 1]) => BetaPosterior(a + w, b);
  BetaPosterior failure([double w = 1]) => BetaPosterior(a, b + w);

  /// Draws a sample using [random] (two Gamma draws, Marsaglia–Tsang).
  double sample(math.Random random) {
    final x = sampleGamma(a, random), y = sampleGamma(b, random);
    final s = x + y;
    return s == 0 ? mean : x / s;
  }

  @override
  bool operator ==(Object other) => other is BetaPosterior && other.a == a && other.b == b;

  @override
  int get hashCode => Object.hash(a, b);

  @override
  String toString() => 'Beta($a, $b)';
}

/// Gamma(shape, 1) sample (Marsaglia & Tsang 2000; shape < 1 via boosting).
double sampleGamma(double shape, math.Random random) {
  if (!(shape > 0)) throw RangeError.value(shape, 'shape', 'must be > 0');
  if (shape < 1) {
    final u = random.nextDouble();
    return sampleGamma(shape + 1, random) * math.pow(u == 0 ? 1e-300 : u, 1 / shape);
  }
  final d = shape - 1 / 3, c = 1 / math.sqrt(9 * d);
  while (true) {
    double x, v;
    do {
      x = _normal(random);
      v = 1 + c * x;
    } while (v <= 0);
    v = v * v * v;
    final u = random.nextDouble();
    if (u < 1 - 0.0331 * x * x * x * x) return d * v;
    if (u > 0 && math.log(u) < 0.5 * x * x + d * (1 - v + math.log(v))) return d * v;
  }
}

double _normal(math.Random r) {
  // Box–Muller.
  var u = r.nextDouble();
  while (u == 0) {
    u = r.nextDouble();
  }
  return math.sqrt(-2 * math.log(u)) * math.cos(2 * math.pi * r.nextDouble());
}

/// Reaction to a recommended *new* track (§8.3).
enum NoveltyReaction { finished, quickSkip, neutral }

/// Classifies [e]: completed → finished; «next» before [quickSkipMs] → quick
/// skip; anything else (paused, stopped, skipped late) → neutral.
NoveltyReaction reactionOf(PlayEvent e, {int quickSkipMs = 30000}) {
  if (e.endReason == EndReason.completed) return NoveltyReaction.finished;
  if (e.endReason == EndReason.next && e.playedMs < quickSkipMs) return NoveltyReaction.quickSkip;
  return NoveltyReaction.neutral;
}

/// Context key of the bandit: `dayPart×place` (e.g. `evening|home`).
String noveltyContextKey(ListeningContext c) => '${c.dayPart.name}|${c.place.name}';

/// Thompson sampling of the share of new tracks `q` per context key (§8.3).
///
/// Each key has a Beta posterior starting at the prior `Beta(prior·s, (1−prior)·s)`
/// (mean 20%, strength `s` = [priorStrength] pseudo-observations). A finished
/// new track is a success, a quick skip a failure. [sample] draws `q` and
/// clamps it to [[minShare], [maxShare]] = [5%, 50%].
class NoveltyBandit {
  NoveltyBandit({
    this.prior = 0.2,
    this.priorStrength = 10,
    this.minShare = 0.05,
    this.maxShare = 0.5,
    Map<String, BetaPosterior>? posteriors,
  }) : _post = {...?posteriors};

  final double prior, priorStrength, minShare, maxShare;
  final Map<String, BetaPosterior> _post;

  BetaPosterior get priorPosterior => BetaPosterior(prior * priorStrength, (1 - prior) * priorStrength);

  /// Current posterior of [key].
  BetaPosterior posterior(String key) => _post[key] ?? priorPosterior;

  /// Known keys with their posteriors (for persistence).
  Map<String, BetaPosterior> get posteriors => Map.unmodifiable(_post);

  /// Records a reaction to a new track in [key].
  void record(String key, NoveltyReaction r) {
    switch (r) {
      case NoveltyReaction.finished:
        _post[key] = posterior(key).success();
      case NoveltyReaction.quickSkip:
        _post[key] = posterior(key).failure();
      case NoveltyReaction.neutral:
        break;
    }
  }

  /// Records [e] (a play of a track that was new for the user) in the key of
  /// its context; events without context are ignored.
  void recordEvent(PlayEvent e, {int quickSkipMs = 30000}) {
    final c = e.context;
    if (c != null) record(noveltyContextKey(c), reactionOf(e, quickSkipMs: quickSkipMs));
  }

  /// Thompson draw of `q` for [key], clamped to [minShare]..[maxShare].
  double sample(String key, math.Random random) => posterior(key).sample(random).clamp(minShare, maxShare);

  /// Posterior mean, clamped (the expected `q`).
  double expectedShare(String key) => posterior(key).mean.clamp(minShare, maxShare);

  Map<String, List<double>> toJson() => {
    for (final e in _post.entries) e.key: [e.value.a, e.value.b],
  };

  factory NoveltyBandit.fromJson(Map<String, Object?> json) => NoveltyBandit(
    posteriors: {
      for (final e in json.entries)
        if (e.value case [final num a, final num b]) e.key: BetaPosterior(a.toDouble(), b.toDouble()),
    },
  );
}
