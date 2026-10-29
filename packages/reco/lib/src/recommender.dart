import 'dart:math' as math;
import 'dart:typed_data';

import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_stats/oxwald_stats.dart';

import 'config.dart';
import 'context_scorer.dart';
import 'diversify.dart';
import 'novelty.dart';
import 'signals.dart';
import 'vector_index.dart';
import 'vectors.dart';

/// Why a recommendation is shown (§8.3).
enum RecoHint {
  /// Fewer than 3 counted listens: «новое для вас».
  newForYou,

  /// Familiar, but no counted listen for more than 30 days: «давно не слушали».
  longNotHeard,
  none,
}

/// Raw (unweighted) components of the §8.2 score, for debugging / «почему».
class ScoreComponents {
  const ScoreComponents({
    required this.sim,
    required this.taste,
    required this.ctx,
    required this.like,
    required this.recent,
    required this.skip,
    required this.fresh,
    required this.contextWeight,
  });

  /// §8.1 multi-seed similarity, [-1, 1] (0 without seeds or vectors).
  final double sim;

  /// Similarity to the taste vector, [-1, 1].
  final double taste;

  /// Context finish probability, [0, 1].
  final double ctx;

  /// 1 liked, 0 otherwise.
  final double like;

  /// [recentPenalty], [0, 1].
  final double recent;

  /// Quick-skip share in the last 30 days, [0, 1].
  final double skip;

  /// Fresh-download factor, [0, 1] (1 = added just now, 0 = older than 14 days).
  final double fresh;

  /// `w3` used for this generation ([RecoWeights.contextWeight]).
  final double contextWeight;

  /// The §8.2 score with weights [w].
  double score(RecoWeights w) =>
      w.sim * sim +
      w.taste * taste +
      contextWeight * ctx +
      w.like * like -
      w.recent * recent -
      w.skip * skip +
      w.fresh * fresh;

  @override
  String toString() =>
      'sim=${sim.toStringAsFixed(3)} taste=${taste.toStringAsFixed(3)} ctx=${ctx.toStringAsFixed(3)} '
      'like=$like recent=${recent.toStringAsFixed(3)} skip=${skip.toStringAsFixed(3)} fresh=${fresh.toStringAsFixed(3)}';
}

class Recommendation {
  const Recommendation({required this.trackId, required this.score, required this.hint, required this.components});

  final int trackId;
  final double score;
  final RecoHint hint;
  final ScoreComponents components;

  @override
  String toString() => 'Recommendation($trackId, ${score.toStringAsFixed(3)}, ${hint.name})';
}

/// Recommendation engine (§8.1 target, §8.2 ranking, §8.3 familiar/new).
///
/// A snapshot of the library: build a new instance when tracks, vectors,
/// events or ratings change (construction indexes vectors and builds context
/// profiles; [generate] recomputes time-dependent signals from [clock]).
///
/// Candidates are music tracks only (books are dropped even if passed), not
/// hidden, not disliked, not in `exclude` and not seeds. Tracks without
/// vectors stay candidates with `sim = taste = 0`.
class Recommender {
  Recommender({
    required Iterable<Track> tracks,
    required Map<int, TrackVectors> vectors,
    required this.clock,
    required this.random,
    Iterable<PlayEvent> events = const [],
    Map<int, Rating> ratings = const {},
    this.likedAt = const {},
    this.config = const RecoConfig(),
    ContextScorer? contextScorer,
    NoveltyBandit? bandit,
  }) : tracks = {
         for (final t in tracks)
           if (!t.isBook) t.id: t,
       },
       events = List.unmodifiable(events),
       ratings = Map.unmodifiable(ratings),
       vectors = Map.unmodifiable(vectors),
       bandit = bandit ?? NoveltyBandit() {
    checkMoodWeight(config.moodWeight);
    index = VectorIndex({
      for (final e in vectors.entries)
        if (this.tracks.containsKey(e.key)) e.key: e.value,
    }, alpha: config.moodWeight);
    this.contextScorer =
        contextScorer ??
        LiftContextScorer(
          buildContextProfiles(this.events),
          vectors: index.length == 0 ? const {} : {for (final id in index.ids) id: vectors[id]!},
          moodWeight: config.moodWeight,
          neighbours: config.contextNeighbours,
        );
  }

  final Map<int, Track> tracks;
  final Map<int, TrackVectors> vectors;
  final List<PlayEvent> events;
  final Map<int, Rating> ratings;
  final Map<int, int> likedAt;
  final RecoConfig config;
  final Clock clock;
  final math.Random random;

  /// Shared with the caller: record reactions to new tracks into it.
  final NoveltyBandit bandit;
  late final VectorIndex index;
  late final ContextScorer contextScorer;

  /// The `q` drawn by the last [generate].
  double? lastNewShare;

  /// Generates up to [count] recommendations.
  ///
  /// [seeds] are track ids (§8.1); [sessionVector], when given, acts as one
  /// more seed (e.g. the mean of the current session). [recentArtists]
  /// (oldest first) are the artists just played, so the artist constraints
  /// continue across a queue refill.
  List<Recommendation> generate({
    List<int> seeds = const [],
    int count = 20,
    Set<int> exclude = const {},
    TrackVectors? sessionVector,
    required ListeningContext context,
    List<String> recentArtists = const [],
  }) {
    if (count <= 0) return const [];
    final now = clock.nowMs();
    final w = config.weights;
    final hist = buildHistories(events, nowMs: now, skipWindow: config.skipWindow, quickSkipMs: config.quickSkipMs);
    final liked = [
      for (final e in ratings.entries)
        if (e.value == Rating.like && tracks.containsKey(e.key)) e.key,
    ]..sort();
    final taste = buildTasteVector(
      events: events,
      vectors: vectors,
      nowMs: now,
      likes: liked,
      likedAt: likedAt,
      halfLife: config.tasteHalfLife,
      likeWeight: config.likeWeight,
    );
    final seedVecs = <TrackVectors>[for (final s in seeds) ?vectors[s], ?sessionVector];
    final simAll = index.multiSeedSimilarities(seedVecs);
    final tasteAll = taste == null ? Float64List(index.length) : index.similarities(taste);
    final w3 = w.contextWeight(events.length);
    final excluded = {...exclude, ...seeds};
    final freshMs = config.freshDays * Duration.millisecondsPerDay;

    final base = <_Cand>[];
    for (final t in tracks.values) {
      if (t.hidden || excluded.contains(t.id)) continue;
      final rating = ratings[t.id] ?? Rating.none;
      if (rating == Rating.dislike) continue;
      final r = index.rowOf(t.id);
      final h = hist[t.id];
      final age = h?.lastPlayedAny == null ? null : now - h!.lastPlayedAny!;
      final addedAge = now - t.addedAt;
      final c = _Cand(
        track: t,
        sim: r < 0 ? 0 : simAll[r],
        taste: r < 0 ? 0 : tasteAll[r],
        like: rating == Rating.like ? 1 : 0,
        recent: recentPenalty(age, full: config.recentFull, zero: config.recentZero),
        skip: h?.skipShare ?? 0,
        fresh: freshMs <= 0 || addedAge > freshMs ? 0 : 1 - math.max(0, addedAge) / freshMs,
        isNew: (h?.countedListens ?? 0) < config.familiarListens,
        lastCounted: h?.lastCounted,
      );
      c.base =
          w.sim * c.sim +
          w.taste * c.taste +
          w.like * c.like -
          w.recent * c.recent -
          w.skip * c.skip +
          w.fresh * c.fresh;
      base.add(c);
    }
    base.sort((a, b) {
      final x = b.base.compareTo(a.base);
      return x != 0 ? x : a.track.id.compareTo(b.track.id);
    });

    // Shortlist each pool by the full score. ctx ∈ [0, 1], so once
    // `base + w3` cannot beat the worst kept score the rest is skipped
    // (exact top-N without scoring ctx for the whole library).
    final short = <_Cand>[];
    for (final isNew in const [false, true]) {
      final top = TopK(math.max(config.shortlist, count));
      final byId = <int, _Cand>{};
      for (final c in base) {
        if (c.isNew != isNew) continue;
        if (c.base + w3 < top.threshold) break;
        c.ctx = w3 > 0 ? contextScorer.finishProbability(c.track.id, context) : null;
        byId[c.track.id] = c;
        top.offer(c.track.id, c.base + w3 * (c.ctx ?? 0));
      }
      for (final n in top.toSortedList()) {
        short.add(byId[n.id]!);
      }
    }

    final q = bandit.sample(noveltyContextKey(context), random);
    lastNewShare = q;
    final byId = {for (final c in short) c.track.id: c};
    final picked = diversify(
      candidates: [
        for (final c in short)
          RankedCandidate(
            id: c.track.id,
            score: c.base + w3 * (c.ctx ?? 0),
            artist: normalizeArtist(c.track.displayArtist),
            isNew: c.isNew,
          ),
      ],
      count: count,
      similarity: index.similarityBetween,
      newShare: q,
      lambda: config.mmrLambda,
      maxPerArtist: config.maxPerArtistInWindow,
      window: config.artistWindow,
      recentArtists: [for (final a in recentArtists) normalizeArtist(a)],
    );
    final longMs = config.longNotHeard.inMilliseconds;
    return [
      for (final p in picked)
        if (byId[p.id] case final c?)
          Recommendation(
            trackId: c.track.id,
            score: p.score,
            hint: c.isNew
                ? RecoHint.newForYou
                : (c.lastCounted == null || now - c.lastCounted! > longMs ? RecoHint.longNotHeard : RecoHint.none),
            components: ScoreComponents(
              sim: c.sim,
              taste: c.taste,
              ctx: c.ctx ?? contextScorer.finishProbability(c.track.id, context),
              like: c.like,
              recent: c.recent,
              skip: c.skip,
              fresh: c.fresh,
              contextWeight: w3,
            ),
          ),
    ];
  }
}

class _Cand {
  _Cand({
    required this.track,
    required this.sim,
    required this.taste,
    required this.like,
    required this.recent,
    required this.skip,
    required this.fresh,
    required this.isNew,
    required this.lastCounted,
  });

  final Track track;
  final double sim, taste, like, recent, skip, fresh;
  final bool isNew;
  final int? lastCounted;
  double base = 0;
  double? ctx;
}
