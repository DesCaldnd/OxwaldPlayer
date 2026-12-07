import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_infra/oxwald_infra.dart' show AppSettings;
import 'package:oxwald_ml/oxwald_ml.dart' show TrackEmbedding;
import 'package:oxwald_reco/oxwald_reco.dart' show RecoHint, Recommendation, Recommender;

import '../../domain/providers.dart';
import '../../integration/reco/mood_labels.dart';
import '../../integration/reco/reco_snapshot.dart';
import 'music_providers.dart';

Duration? _noRetry(int _, Object _) => null;

/// Default mood chips shown when embeddings are not analyzed yet so the mood bar remains interactive.
const List<String> _fallbackMoodIds = ['calm', 'energetic', 'happy', 'melancholic'];

/// Maximum number of mood filter chips derived from library embeddings.
const int _maxMoodChips = 8;

/// Target number of Quick Picks starter tracks (up to 4 columns × 4 rows).
const int recommendedQuickPicksTarget = 16;

/// Target number of tracks per curated mix.
const int _mixTargetSize = 20;

/// Target number of tracks in the bottom rediscover list.
const int _rediscoverTargetSize = 5;

/// A mood filter chip derived from the library's embeddings (or fallback presets).
class RecommendedMoodChip {
  const RecommendedMoodChip({
    required this.id,
    required this.tagIndex,
    required this.trackCount,
  });

  final String id;
  final int tagIndex;
  final int trackCount;

  /// Localized display label with capitalized first letter (e.g. «Спокойное» / «Calm»).
  String label(String language) => _capitalize(jamendoTags[tagIndex].label(language));
}

/// A starter track shown in Quick Picks, with optional recommendation hint and mood tag.
class RecommendedTrack {
  const RecommendedTrack({
    required this.item,
    this.hint = RecoHint.none,
    this.moodTagIndex,
  });

  final TrackListItem item;
  final RecoHint hint;
  final int? moodTagIndex;

  /// Localized mood tag label (lowercase, e.g. «спокойное» / «calm»), or null if unanalyzed.
  String? moodLabel(String language) =>
      moodTagIndex == null ? null : jamendoTags[moodTagIndex!].label(language);
}

/// Kinds of curated mini-mixes shown in «Миксы под обстановку».
enum RecommendedMixKind { moment, longNotHeard, fresh, mood }

/// A curated mini-mix card.
class RecommendedMix {
  const RecommendedMix({
    required this.kind,
    required this.tracks,
    required this.accentIndex,
    this.moodTagIndex,
  });

  final RecommendedMixKind kind;
  final List<TrackListItem> tracks;

  /// Index into `OxwaldTokens.moodAccents`.
  final int accentIndex;

  /// Only set for [RecommendedMixKind.mood].
  final int? moodTagIndex;

  List<int> get trackIds => [for (final t in tracks) t.track.id];

  String? moodLabel(String language) =>
      moodTagIndex == null ? null : _capitalize(jamendoTags[moodTagIndex!].label(language));
}

/// Complete computed state for the «Рекомендованное» tab.
class RecommendedFeed {
  const RecommendedFeed({
    required this.context,
    required this.moods,
    required this.selectedMood,
    required this.quickPicks,
    required this.mixes,
    required this.rediscoverTracks,
    required this.rediscoverIsLongNotHeard,
    required this.totalTracks,
  });

  final ListeningContext context;
  final List<RecommendedMoodChip> moods;
  final String? selectedMood;
  final List<RecommendedTrack> quickPicks;
  final List<RecommendedMix> mixes;
  final List<TrackListItem> rediscoverTracks;
  final bool rediscoverIsLongNotHeard;
  final int totalTracks;

  bool get isEmpty => totalTracks == 0;

  List<int> get quickPickIds => [for (final t in quickPicks) t.item.track.id];
}

/// Pull-to-refresh rotation state: increments [nonce] and remembers [recentlyShown] track IDs
/// so each refresh surfaces a genuinely different selection.
class RecommendedRefreshState {
  const RecommendedRefreshState({
    this.nonce = 0,
    this.recentlyShown = const <int>{},
  });

  final int nonce;
  final Set<int> recentlyShown;
}

/// Manages pull-to-refresh seed rotation for [recommendedFeedProvider].
final recommendedRefreshProvider =
    NotifierProvider<RecommendedRefreshNotifier, RecommendedRefreshState>(RecommendedRefreshNotifier.new);

class RecommendedRefreshNotifier extends Notifier<RecommendedRefreshState> {
  @override
  RecommendedRefreshState build() => const RecommendedRefreshState();

  /// Advances the refresh seed and records [shownIds] so the next batch rotates away from them.
  void refresh(Iterable<int> shownIds) {
    state = RecommendedRefreshState(
      nonce: state.nonce + 1,
      recentlyShown: shownIds.toSet(),
    );
  }

  void reset() => state = const RecommendedRefreshState();
}

/// Selected mood filter tag ID (`null` = «Для вас» / context-based).
final recommendedMoodProvider = NotifierProvider<RecommendedMoodNotifier, String?>(RecommendedMoodNotifier.new);

class RecommendedMoodNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  /// Selects [moodId], or resets to `null` («Для вас») when tapping the already active mood.
  void toggle(String? moodId) {
    state = state == moodId ? null : moodId;
  }

  void clear() => state = null;
}

/// Unfiltered music library stream for recommendations (independent of the «Все» tab's search/filter/sort).
final recommendedAllTracksProvider = StreamProvider<List<TrackListItem>>(
  (ref) => ref.watch(libraryRepositoryProvider).watchTracks(const TrackQuery()).distinct(sameRows),
  retry: _noRetry,
);

/// Current [ListeningContext] used for greeting & context scoring. Overridable in tests or app shell.
final recommendedContextProvider = Provider<ListeningContext>((ref) => defaultListeningContext(DateTime.now()));

/// Optional [RecoSnapshot] providing the trained [Recommender]. Null when unavailable.
final recommendedSnapshotProvider = Provider<RecoSnapshot?>((ref) => null);

/// Decoded per-track [TrackEmbedding]s loaded from the database when available (empty map in tests/unready DB).
final recommendedEmbeddingsProvider = FutureProvider<Map<int, TrackEmbedding>>((ref) async {
  final AppSettings settings;
  try {
    settings = ref.watch(appSettingsProvider);
  } on Object {
    return const <int, TrackEmbedding>{};
  }
  try {
    final rows = await settings.db.embeddingsDao.all();
    final out = <int, TrackEmbedding>{};
    for (final r in rows) {
      try {
        out[r.trackId] = TrackEmbedding.fromBlobs(
          backbone: r.backbone,
          mood: r.mood,
          style: r.style,
          valence: r.valence,
          arousal: r.arousal,
          modelVer: r.modelVer,
        );
      } on Object {
        continue;
      }
    }
    return out;
  } on Object {
    return const <int, TrackEmbedding>{};
  }
}, retry: _noRetry);

/// Computed recommendation feed for the «Рекомендованное» tab.
final recommendedFeedProvider = Provider<AsyncValue<RecommendedFeed>>((ref) {
  final tracksAsync = ref.watch(recommendedAllTracksProvider);
  final context = ref.watch(recommendedContextProvider);
  final snapshot = ref.watch(recommendedSnapshotProvider);
  final embeddings = ref.watch(recommendedEmbeddingsProvider).value ?? const <int, TrackEmbedding>{};
  final refresh = ref.watch(recommendedRefreshProvider);
  final selectedMood = ref.watch(recommendedMoodProvider);

  return tracksAsync.whenData(
    (allTracks) => buildRecommendedFeed(
      allTracks: allTracks,
      context: context,
      embeddings: embeddings,
      snapshot: snapshot,
      selectedMood: selectedMood,
      refreshNonce: refresh.nonce,
      recentlyShown: refresh.recentlyShown,
    ),
  );
});

/// Builds a [ListeningContext] from wall-clock [now] when a full `ContextService` snapshot is not wired.
ListeningContext defaultListeningContext(DateTime now) {
  final hour = now.hour;
  final dayPart = switch (hour) {
    >= 5 && < 12 => DayPart.morning,
    >= 12 && < 18 => DayPart.day,
    >= 18 && < 23 => DayPart.evening,
    _ => DayPart.night,
  };
  final dayType = now.weekday == DateTime.saturday || now.weekday == DateTime.sunday
      ? DayType.weekend
      : DayType.workday;
  final season = switch (now.month) {
    12 || 1 || 2 => Season.winter,
    3 || 4 || 5 => Season.spring,
    6 || 7 || 8 => Season.summer,
    _ => Season.autumn,
  };
  final dayOfYear = now.difference(DateTime(now.year, 1, 1)).inDays + 1;
  return ListeningContext(
    dayPart: dayPart,
    hour: hour,
    dayType: dayType,
    season: season,
    dayOfYear: dayOfYear,
  );
}

/// Pure recommendation feed builder (unit-tested directly and invoked by [recommendedFeedProvider]).
RecommendedFeed buildRecommendedFeed({
  required List<TrackListItem> allTracks,
  required ListeningContext context,
  Map<int, TrackEmbedding> embeddings = const <int, TrackEmbedding>{},
  RecoSnapshot? snapshot,
  String? selectedMood,
  int refreshNonce = 0,
  Set<int> recentlyShown = const <int>{},
}) {
  if (allTracks.isEmpty) {
    return RecommendedFeed(
      context: context,
      moods: const [],
      selectedMood: null,
      quickPicks: const [],
      mixes: const [],
      rediscoverTracks: const [],
      rediscoverIsLongNotHeard: false,
      totalTracks: 0,
    );
  }

  // Exclude disliked tracks unless every single track is disliked.
  final nonDisliked = [
    for (final item in allTracks)
      if (item.rating != Rating.dislike) item,
  ];
  final candidates = nonDisliked.isNotEmpty ? nonDisliked : allTracks;
  final byId = <int, TrackListItem>{for (final item in candidates) item.track.id: item};

  // Precompute top mood tag per track from embeddings.
  final trackTopMood = <int, int>{};
  for (final item in candidates) {
    final emb = embeddings[item.track.id];
    if (emb == null) continue;
    final tags = topMoodTags(emb, count: 1, minProbability: 0.08, moodsOnly: true);
    if (tags.isNotEmpty) {
      trackTopMood[item.track.id] = tags.first.index;
    }
  }

  // 1. Available mood chips (derived from embeddings, or clean fallback presets).
  final moods = _deriveMoodChips(candidates, embeddings);
  final effectiveMood = selectedMood != null && _tagIndexOf(selectedMood) != null ? selectedMood : null;

  // 2. Quick Picks (12–16 starter tracks).
  final quickPicks = _buildQuickPicks(
    candidates: candidates,
    byId: byId,
    context: context,
    embeddings: embeddings,
    trackTopMood: trackTopMood,
    snapshot: snapshot,
    selectedMood: effectiveMood,
    refreshNonce: refreshNonce,
    recentlyShown: recentlyShown,
  );

  // 3. Context Mixes (3–4 curated mini-mixes).
  final mixes = _buildMixes(
    candidates: candidates,
    byId: byId,
    context: context,
    embeddings: embeddings,
    moods: moods,
    snapshot: snapshot,
    refreshNonce: refreshNonce,
  );

  // 4. Bottom Rediscover section (up to 5 tracks: prefer long-not-heard, else fresh).
  final longNotHeardMix = mixes.where((m) => m.kind == RecommendedMixKind.longNotHeard).firstOrNull;
  final freshMix = mixes.where((m) => m.kind == RecommendedMixKind.fresh).firstOrNull;
  final topQuickIds = {for (final t in quickPicks.take(4)) t.item.track.id};

  final bool useLongNotHeard;
  final List<TrackListItem> sourceRediscover;
  if (longNotHeardMix != null && longNotHeardMix.tracks.isNotEmpty) {
    useLongNotHeard = true;
    sourceRediscover = longNotHeardMix.tracks;
  } else if (freshMix != null && freshMix.tracks.isNotEmpty) {
    useLongNotHeard = false;
    sourceRediscover = freshMix.tracks;
  } else {
    useLongNotHeard = false;
    sourceRediscover = candidates;
  }

  final preferredRediscover = [
    for (final item in sourceRediscover)
      if (!topQuickIds.contains(item.track.id)) item,
  ];
  final rediscoverTracks = (preferredRediscover.length >= _rediscoverTargetSize
          ? preferredRediscover
          : sourceRediscover)
      .take(_rediscoverTargetSize)
      .toList();

  return RecommendedFeed(
    context: context,
    moods: moods,
    selectedMood: effectiveMood,
    quickPicks: quickPicks,
    mixes: mixes,
    rediscoverTracks: rediscoverTracks,
    rediscoverIsLongNotHeard: useLongNotHeard,
    totalTracks: allTracks.length,
  );
}

List<RecommendedMoodChip> _deriveMoodChips(
  List<TrackListItem> candidates,
  Map<int, TrackEmbedding> embeddings,
) {
  final counts = <int, int>{};
  for (final item in candidates) {
    final emb = embeddings[item.track.id];
    if (emb == null) continue;
    final tags = topMoodTags(emb, count: 2, minProbability: 0.08, moodsOnly: true);
    for (final tag in tags) {
      counts[tag.index] = (counts[tag.index] ?? 0) + 1;
    }
  }

  if (counts.isNotEmpty) {
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value != a.value ? b.value.compareTo(a.value) : a.key.compareTo(b.key));
    return [
      for (final e in sorted.take(_maxMoodChips))
        RecommendedMoodChip(id: jamendoTags[e.key].id, tagIndex: e.key, trackCount: e.value),
    ];
  }

  // Fallback when embeddings are not yet analyzed.
  return [
    for (final id in _fallbackMoodIds)
      if (_tagIndexOf(id) case final idx?)
        RecommendedMoodChip(id: id, tagIndex: idx, trackCount: candidates.length),
  ];
}

List<RecommendedTrack> _buildQuickPicks({
  required List<TrackListItem> candidates,
  required Map<int, TrackListItem> byId,
  required ListeningContext context,
  required Map<int, TrackEmbedding> embeddings,
  required Map<int, int> trackTopMood,
  required RecoSnapshot? snapshot,
  required String? selectedMood,
  required int refreshNonce,
  required Set<int> recentlyShown,
}) {
  final target = math.min(recommendedQuickPicksTarget, candidates.length);
  if (target == 0) return const [];

  final rng = math.Random(_seedFor(refreshNonce, context, selectedMood));

  // Mood-filtered Quick Picks.
  if (selectedMood != null) {
    final tagIdx = _tagIndexOf(selectedMood)!;
    return _rankFallback(
      candidates: candidates,
      target: target,
      context: context,
      embeddings: embeddings,
      trackTopMood: trackTopMood,
      recentlyShown: recentlyShown,
      rng: rng,
      moodTagIndex: tagIdx,
    );
  }

  // Context-based Quick Picks via Recommender when snapshot is available.
  if (snapshot != null) {
    final recTracks = _generateFromRecommender(
      recommender: snapshot.recommender,
      candidates: candidates,
      byId: byId,
      context: context,
      trackTopMood: trackTopMood,
      target: target,
      refreshNonce: refreshNonce,
      recentlyShown: recentlyShown,
    );
    if (recTracks.length >= target) {
      return recTracks.take(target).toList();
    }
    // Top up remaining slots if recommender returned fewer than target.
    final takenIds = {for (final r in recTracks) r.item.track.id};
    final remaining = [
      for (final c in candidates)
        if (!takenIds.contains(c.track.id)) c,
    ];
    final extra = _rankFallback(
      candidates: remaining,
      target: target - recTracks.length,
      context: context,
      embeddings: embeddings,
      trackTopMood: trackTopMood,
      recentlyShown: recentlyShown,
      rng: rng,
    );
    return [...recTracks, ...extra];
  }

  // Fallback ranking when RecoSnapshot is not available yet.
  return _rankFallback(
    candidates: candidates,
    target: target,
    context: context,
    embeddings: embeddings,
    trackTopMood: trackTopMood,
    recentlyShown: recentlyShown,
    rng: rng,
  );
}

List<RecommendedTrack> _generateFromRecommender({
  required Recommender recommender,
  required List<TrackListItem> candidates,
  required Map<int, TrackListItem> byId,
  required ListeningContext context,
  required Map<int, int> trackTopMood,
  required int target,
  required int refreshNonce,
  required Set<int> recentlyShown,
}) {
  // Pick up to 3 seed tracks rotated by refreshNonce (prefer liked, then played).
  final seedPool = [
    for (final c in candidates)
      if (c.rating == Rating.like || c.plays > 0) c,
  ]..sort((a, b) {
      final likeCmp = (b.rating == Rating.like ? 1 : 0).compareTo(a.rating == Rating.like ? 1 : 0);
      if (likeCmp != 0) return likeCmp;
      final playCmp = b.plays.compareTo(a.plays);
      return playCmp != 0 ? playCmp : a.track.id.compareTo(b.track.id);
    });

  final seeds = <int>[];
  if (seedPool.isNotEmpty) {
    final start = (refreshNonce * 3) % seedPool.length;
    final count = math.min(3, seedPool.length);
    for (var i = 0; i < count; i++) {
      seeds.add(seedPool[(start + i) % seedPool.length].track.id);
    }
  }

  // Exclude recently shown tracks only when enough other candidates exist.
  final canExclude = candidates.length - recentlyShown.length >= target;
  final exclude = canExclude ? recentlyShown : const <int>{};

  final recs = recommender.generate(
    seeds: seeds,
    count: target + 4,
    exclude: exclude,
    context: context,
  );

  final out = <RecommendedTrack>[];
  final seen = <int>{};
  for (final Recommendation rec in recs) {
    final item = byId[rec.trackId];
    if (item == null || !seen.add(rec.trackId)) continue;
    out.add(
      RecommendedTrack(
        item: item,
        hint: rec.hint,
        moodTagIndex: trackTopMood[item.track.id],
      ),
    );
    if (out.length >= target) break;
  }
  return out;
}

List<RecommendedTrack> _rankFallback({
  required List<TrackListItem> candidates,
  required int target,
  required ListeningContext context,
  required Map<int, TrackEmbedding> embeddings,
  required Map<int, int> trackTopMood,
  required Set<int> recentlyShown,
  required math.Random rng,
  int? moodTagIndex,
}) {
  if (candidates.isEmpty || target <= 0) return const [];

  var newestAdded = 0;
  var oldestAdded = candidates.first.track.addedAt;
  for (final c in candidates) {
    if (c.track.addedAt > newestAdded) newestAdded = c.track.addedAt;
    if (c.track.addedAt < oldestAdded) oldestAdded = c.track.addedAt;
  }
  final addedSpan = math.max(1, newestAdded - oldestAdded);
  final applyRotationPenalty = candidates.length > target;

  final scored = <(TrackListItem, double)>[];
  for (final item in candidates) {
    final id = item.track.id;
    final emb = embeddings[id];
    var score = 0.0;

    if (moodTagIndex != null) {
      if (emb != null) {
        score += emb.themeProbability(moodTagIndex) * 3.0;
        score += _moodValenceArousalAffinity(jamendoTags[moodTagIndex].id, emb) * 0.4;
      } else {
        // Deterministic heuristic per mood when embeddings are not yet ready.
        score += _metadataMoodHeuristic(jamendoTags[moodTagIndex].id, item);
      }
    } else if (emb != null) {
      score += _dayPartAffinity(context.dayPart, emb) * 1.1;
    }

    if (item.rating == Rating.like) score += 0.55;
    if (item.plays == 0) {
      score += 0.25;
    } else if (item.plays <= 5) {
      score += 0.2;
    }

    final freshness = (item.track.addedAt - oldestAdded) / addedSpan;
    score += freshness * 0.25;

    if (applyRotationPenalty && recentlyShown.contains(id)) {
      score -= 1.8;
    }

    // Jitter guarantees pull-to-refresh visibly rotates picks even on small libraries.
    score += rng.nextDouble() * 0.9;

    scored.add((item, score));
  }

  scored.sort((a, b) => b.$2.compareTo(a.$2));

  // Enforce gentle artist diversity (prefer at most 2 tracks per artist in first pass).
  final picked = <TrackListItem>[];
  final artistCounts = <String, int>{};
  final deferred = <TrackListItem>[];

  for (final (item, _) in scored) {
    final artist = item.track.displayArtist.trim().toLowerCase();
    final count = artist.isEmpty ? 0 : (artistCounts[artist] ?? 0);
    if (count < 2) {
      picked.add(item);
      if (artist.isNotEmpty) artistCounts[artist] = count + 1;
      if (picked.length >= target) break;
    } else {
      deferred.add(item);
    }
  }
  for (final item in deferred) {
    if (picked.length >= target) break;
    picked.add(item);
  }

  return [
    for (final item in picked)
      RecommendedTrack(
        item: item,
        hint: item.plays == 0 ? RecoHint.newForYou : RecoHint.none,
        moodTagIndex: trackTopMood[item.track.id],
      ),
  ];
}

List<RecommendedMix> _buildMixes({
  required List<TrackListItem> candidates,
  required Map<int, TrackListItem> byId,
  required ListeningContext context,
  required Map<int, TrackEmbedding> embeddings,
  required List<RecommendedMoodChip> moods,
  required RecoSnapshot? snapshot,
  required int refreshNonce,
}) {
  final mixes = <RecommendedMix>[];
  final rng = math.Random(_seedFor(refreshNonce + 101, context, null));

  // 1. «Микс под момент» (context-matched radio).
  final momentTracks = <TrackListItem>[];
  if (snapshot != null) {
    final recs = snapshot.recommender.generate(count: _mixTargetSize, context: context);
    for (final rec in recs) {
      final item = byId[rec.trackId];
      if (item != null) momentTracks.add(item);
    }
  }
  if (momentTracks.isEmpty) {
    final ranked = _rankFallback(
      candidates: candidates,
      target: math.min(_mixTargetSize, candidates.length),
      context: context,
      embeddings: embeddings,
      trackTopMood: const <int, int>{},
      recentlyShown: const <int>{},
      rng: rng,
    );
    momentTracks.addAll(ranked.map((r) => r.item));
  }
  if (momentTracks.isNotEmpty) {
    mixes.add(
      RecommendedMix(
        kind: RecommendedMixKind.moment,
        tracks: momentTracks,
        accentIndex: 0,
      ),
    );
  }

  // 2. «Давно не слушали» (RecoHint.longNotHeard or familiar tracks).
  final longNotHeard = <TrackListItem>[];
  if (snapshot != null) {
    final recs = snapshot.recommender.generate(count: 60, context: context);
    for (final rec in recs) {
      if (rec.hint == RecoHint.longNotHeard) {
        final item = byId[rec.trackId];
        if (item != null) longNotHeard.add(item);
      }
    }
  }
  if (longNotHeard.length < 2) {
    final familiar = [
      for (final c in candidates)
        if (c.plays >= 2) c,
    ]..sort((a, b) {
        final addedCmp = a.track.addedAt.compareTo(b.track.addedAt);
        return addedCmp != 0 ? addedCmp : a.plays.compareTo(b.plays);
      });
    final seen = {for (final t in longNotHeard) t.track.id};
    for (final item in familiar) {
      if (seen.add(item.track.id)) longNotHeard.add(item);
      if (longNotHeard.length >= _mixTargetSize) break;
    }
  }
  if (longNotHeard.length >= 2) {
    mixes.add(
      RecommendedMix(
        kind: RecommendedMixKind.longNotHeard,
        tracks: longNotHeard.take(_mixTargetSize).toList(),
        accentIndex: 1,
      ),
    );
  }

  // 3. «Свежее в библиотеке» (recently added).
  if (candidates.length >= 2) {
    final fresh = List<TrackListItem>.of(candidates)
      ..sort((a, b) {
        final cmp = b.track.addedAt.compareTo(a.track.addedAt);
        return cmp != 0 ? cmp : b.track.id.compareTo(a.track.id);
      });
    mixes.add(
      RecommendedMix(
        kind: RecommendedMixKind.fresh,
        tracks: fresh.take(_mixTargetSize).toList(),
        accentIndex: 2,
      ),
    );
  }

  // 4. Top mood mix from the user's library (rotates among top 3 moods on refresh).
  if (moods.isNotEmpty && candidates.length >= 2) {
    final moodChoice = moods[refreshNonce % math.min(3, moods.length)];
    final moodTracks = _rankFallback(
      candidates: candidates,
      target: math.min(_mixTargetSize, candidates.length),
      context: context,
      embeddings: embeddings,
      trackTopMood: const <int, int>{},
      recentlyShown: const <int>{},
      rng: rng,
      moodTagIndex: moodChoice.tagIndex,
    ).map((r) => r.item).toList();
    if (moodTracks.isNotEmpty) {
      mixes.add(
        RecommendedMix(
          kind: RecommendedMixKind.mood,
          tracks: moodTracks,
          accentIndex: 3,
          moodTagIndex: moodChoice.tagIndex,
        ),
      );
    }
  }

  return mixes;
}

int _seedFor(int refreshNonce, ListeningContext context, String? mood) {
  var hash = 17;
  hash = hash * 31 + refreshNonce * 7919;
  hash = hash * 31 + context.dayPart.index * 97;
  hash = hash * 31 + context.dayOfYear;
  if (mood != null) hash = hash * 31 + mood.hashCode;
  return hash & 0x7fffffff;
}

int? _tagIndexOf(String id) {
  for (var i = 0; i < jamendoTags.length; i++) {
    if (jamendoTags[i].id == id) return i;
  }
  return null;
}

/// Normalizes DEAM valence/arousal (1..9) to 0..1 and measures affinity for the time of day.
double _dayPartAffinity(DayPart dayPart, TrackEmbedding e) {
  final v = ((e.valence - 1.0) / 8.0).clamp(0.0, 1.0);
  final a = ((e.arousal - 1.0) / 8.0).clamp(0.0, 1.0);
  final (targetV, targetA) = switch (dayPart) {
    DayPart.morning => (0.65, 0.55),
    DayPart.day => (0.6, 0.72),
    DayPart.evening => (0.52, 0.42),
    DayPart.night => (0.4, 0.25),
  };
  final dist = math.sqrt(math.pow(v - targetV, 2) + math.pow(a - targetA, 2));
  return (1.0 - dist).clamp(0.0, 1.0);
}

double _moodValenceArousalAffinity(String moodId, TrackEmbedding e) {
  final v = ((e.valence - 1.0) / 8.0).clamp(0.0, 1.0);
  final a = ((e.arousal - 1.0) / 8.0).clamp(0.0, 1.0);
  return switch (moodId) {
    'calm' || 'relaxing' || 'meditative' || 'soft' || 'slow' => 1.0 - a,
    'energetic' || 'fast' || 'powerful' || 'upbeat' || 'epic' => a,
    'happy' || 'positive' || 'fun' || 'uplifting' => (v + a) / 2,
    'melancholic' || 'sad' || 'dark' => (1.0 - v + (1.0 - a)) / 2,
    _ => 0.5,
  };
}

double _metadataMoodHeuristic(String moodId, TrackListItem item) {
  final h = (item.track.id * 2654435761 ^ moodId.hashCode) & 0xffff;
  final pseudo = (h % 1000) / 1000.0;
  final durationSec = item.track.durationMs / 1000.0;
  final durationHint = switch (moodId) {
    'calm' || 'melancholic' => durationSec > 240 ? 0.35 : 0.0,
    'energetic' || 'happy' => durationSec > 0 && durationSec <= 240 ? 0.35 : 0.0,
    _ => 0.0,
  };
  return pseudo * 1.4 + durationHint;
}

String _capitalize(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
