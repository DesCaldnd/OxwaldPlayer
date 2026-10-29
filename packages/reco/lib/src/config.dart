import 'dart:math' as math;

import 'vectors.dart';

/// Weights of the ranking formula (§8.2):
///
/// `score(c) = w1·sim + w2·taste + w3·ctx + w4·like − w5·recent − w6·skip (+ fresh)`.
///
/// Defaults (all components are on comparable scales: sim/taste ∈ [-1, 1],
/// ctx/like/recent/skip ∈ [0, 1]):
/// * [sim] 1.0 — closeness to the seeds is the main signal;
/// * [taste] 0.35 — long-term taste, a tie-breaker between similar candidates;
/// * [contextMax] 0.3 — the saturated `w3`, see [contextWeight];
/// * [like] 0.15 — a like nudges, it does not dominate similarity;
/// * [recent] 0.6 — a track heard < 2 h ago drops below most fresh candidates;
/// * [skip] 0.5 — a track that is always skipped loses about half a «sim» point;
/// * [fresh] 0.05 — the small bonus of a fresh download (§8.3), linear to 0 at
///   [freshDays].
class RecoWeights {
  const RecoWeights({
    this.sim = 1.0,
    this.taste = 0.35,
    this.contextMax = 0.3,
    this.like = 0.15,
    this.recent = 0.6,
    this.skip = 0.5,
    this.fresh = 0.05,
    this.contextMinEvents = 300,
    this.contextTau = 700,
  });

  final double sim, taste, contextMax, like, recent, skip, fresh;

  /// Below this many play events `w3 = 0` (the context model has nothing to learn from).
  final int contextMinEvents;

  /// Saturation scale of `w3` in events: 63% at `min + τ`, 95% at `min + 3τ`.
  final double contextTau;

  /// `w3(n) = contextMax · (1 − exp(−(n − contextMinEvents) / contextTau))`
  /// for `n > contextMinEvents`, else 0. With defaults: 0 below 300 events,
  /// ≈0.19 at 1000, ≈0.27 at 2000, → 0.3.
  double contextWeight(int playEvents) {
    if (playEvents <= contextMinEvents || contextMax == 0) return 0;
    return contextMax * (1 - math.exp(-(playEvents - contextMinEvents) / contextTau));
  }
}

/// All tunables of the recommender with documented defaults.
class RecoConfig {
  const RecoConfig({
    this.weights = const RecoWeights(),
    this.moodWeight = defaultMoodWeight,
    this.mmrLambda = 0.7,
    this.maxPerArtistInWindow = 2,
    this.artistWindow = 10,
    this.familiarListens = 3,
    this.longNotHeard = const Duration(days: 30),
    this.freshDays = 14,
    this.tasteHalfLife = const Duration(days: 14),
    this.likeWeight = 2,
    this.recentFull = const Duration(hours: 2),
    this.recentZero = const Duration(days: 3),
    this.skipWindow = const Duration(days: 30),
    this.quickSkipMs = 30000,
    this.shortlist = 300,
    this.contextNeighbours = 10,
  });

  final RecoWeights weights;

  /// α of `sim` («Похожесть: по настроению ↔ по звучанию»), 0.75.
  final double moodWeight;

  /// MMR λ: `λ·relevance − (1 − λ)·max sim to already picked`, 0.7.
  final double mmrLambda;

  /// At most this many tracks of one artist in any [artistWindow] consecutive
  /// recommendations (2 per 10).
  final int maxPerArtistInWindow;
  final int artistWindow;

  /// Familiar = at least this many counted listens (§8.3), 3.
  final int familiarListens;

  /// Familiar tracks not played for longer get the `longNotHeard` hint, 30 days.
  final Duration longNotHeard;

  /// Tracks added at most this many days ago get the fresh bonus, 14.
  final int freshDays;

  /// Half-life of the taste vector decay, 14 days.
  final Duration tasteHalfLife;

  /// Weight of a like in the taste vector relative to a counted listen, 2.
  final double likeWeight;

  /// `recent = 1` below [recentFull] (2 h), smoothly 0 at [recentZero] (3 days).
  final Duration recentFull, recentZero;

  /// Window of the quick-skip share, 30 days.
  final Duration skipWindow;

  /// Quick skip threshold, 30 s (§9.2).
  final int quickSkipMs;

  /// Candidates per pool (familiar / new) kept for diversification.
  final int shortlist;

  /// Neighbours blended for the context profile of a track without history.
  final int contextNeighbours;
}
