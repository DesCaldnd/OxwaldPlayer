import 'dart:math' as math;

import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_player/oxwald_player.dart';

import '../novelty.dart';
import '../recommender.dart';
import '../vectors.dart';

/// Why the dynamic queue asks for recommendations.
enum GenerateReason {
  /// A track was started in Recommendations mode (§8.1.1).
  start,

  /// Seeds changed: the unseen generated tail is rebuilt (§8.1.2–3).
  rebuild,

  /// Fewer than `refillThreshold` generated items remain (§8.1.5).
  extend,
}

/// One call of the generator. Map it onto `Recommender.generate`
/// (`seeds`, `count`, `exclude`, `sessionVector`, `recentArtists`, plus the
/// current listening context).
class GenerateRequest {
  GenerateRequest({
    required this.reason,
    required List<int> seeds,
    required this.count,
    required Set<int> exclude,
    this.sessionVector,
    List<String> recentArtists = const [],
  }) : seeds = List.unmodifiable(seeds),
       exclude = Set.unmodifiable(exclude),
       recentArtists = List.unmodifiable(recentArtists);

  final GenerateReason reason;
  final List<int> seeds;
  final int count;

  /// Track ids already in the queue (except the items being replaced) and
  /// recently played in this session.
  final Set<int> exclude;

  /// Session vector; only for [GenerateReason.extend] (§8.1.5).
  final TrackVectors? sessionVector;

  /// Artist keys right before the insertion point (oldest first).
  final List<String> recentArtists;

  @override
  String toString() => 'GenerateRequest(${reason.name}, seeds=$seeds, count=$count, exclude=${exclude.length})';
}

typedef RecommendationGenerator = List<Recommendation> Function(GenerateRequest request);

/// Dynamic queue of the Recommendations source (§8.1): binds a
/// [QueueController] to a recommendation generator.
///
/// It listens to the controller and reacts synchronously to its changes:
/// 1. A track started in Recommendations mode (switching the source on, or
///    `setQueue` while it is on) becomes the only seed; [batchSize] tracks are
///    generated ahead.
/// 2. Every track the user adds ("Play next" / "Add to end") becomes a seed
///    and the generated part is rebuilt considering all seeds.
/// 3. Once the user has seen generated items ([markSeen]; the controller's
///    `seenUntil` also counts, e.g. "show once" in hidden mode) they are
///    fixed; only the tail below the last seen one is rebuilt.
/// 4. The current item and the next one are always fixed (gapless preload);
///    so is the item that was next right before the change (an insert may
///    have pushed it down).
/// 5. When fewer than [refillThreshold] generated items remain ahead,
///    [batchSize] more are generated from the same seeds plus the
///    [sessionVector].
/// 6. Manual items are never removed or displaced (generated items are only
///    replaced or appended at the end).
/// 7. Shuffle shuffles only the already generated items (done by the
///    controller); later items are appended in generation order.
///
/// Generation excludes every track already in the queue and everything
/// [recentlyPlayed] returns. Wiring `QueueController.onNeedMore` is not
/// required: refills are driven by state changes.
class DynamicQueue {
  DynamicQueue({
    required this.queue,
    required this.generate,
    this.trackOf = _plainTrack,
    this.sessionVector,
    this.recentlyPlayed,
    this.bandit,
    this.batchSize = 20,
    this.refillThreshold = 5,
    this.recentArtistWindow = 10,
    this.quickSkipMs = 30000,
    Map<int, RecoHint> hints = const {},
  }) : _hints = {...hints} {
    queue.listen(_onState);
    _onState(queue.state);
  }

  final QueueController queue;
  final RecommendationGenerator generate;

  /// Builds the queue entry (artist key for shuffle spacing) of a track id.
  final QueueTrack Function(int trackId) trackOf;

  /// Current session vector (§8.1.5), e.g. [sessionVectorOf] over this
  /// session's events.
  final TrackVectors? Function()? sessionVector;

  /// Track ids played recently in this session (excluded from generation).
  final Set<int> Function()? recentlyPlayed;

  /// Receives reactions to tracks shown as [RecoHint.newForYou] only.
  final NoveltyBandit? bandit;

  final int batchSize;
  final int refillThreshold;
  final int recentArtistWindow;
  final int quickSkipMs;

  final Map<int, RecoHint> _hints;
  final _recs = <int, Recommendation>{};
  final _seen = <int>{};
  List<int> _seeds = const [];
  Set<int> _known = const {};
  final _everKnown = <int>{};
  bool _wasRecommendations = false;
  int _lastSeenUntil = -1;
  int? _lastNextUid;
  bool _busy = false;
  bool _disposed = false;

  static QueueTrack _plainTrack(int id) => QueueTrack(id);

  // ---------------------------------------------------------------- reading

  /// Current seeds (track ids), oldest first. Mirrored into `QueueState.seeds`.
  List<int> get seeds => List.unmodifiable(_seeds);

  /// Hint of a generated queue item («Новое для вас» / «Давно не слушали»);
  /// null for items that were not generated by this queue.
  RecoHint? hintFor(int uid) => _hints[uid];

  /// The recommendation behind a generated queue item (score, components);
  /// null for unknown items and items restored from [hints].
  Recommendation? recommendationFor(int uid) => _recs[uid];

  /// Hint per generated item uid, for persistence alongside the queue state
  /// (pass it back as `hints` after a restore).
  Map<int, RecoHint> get hints => Map.unmodifiable(_hints);

  /// Generated items the user has seen (fixed).
  Set<int> get seenUids => Set.unmodifiable(_seen);

  // ---------------------------------------------------------------- actions

  /// Starts [track] in Recommendations mode: it becomes the only seed and
  /// [batchSize] tracks are generated ahead.
  void start(QueueTrack track, {String? sourceLabel}) {
    queue.setQueue([track], sourceLabel: sourceLabel);
    queue.setSourceMode(QueueSourceMode.recommendations);
  }

  /// The queue screen showed generated items down to [activeIndex] (index in
  /// `QueueState.active`) for at least a second (§8.1.3). Generated items up to
  /// it become fixed.
  void markSeen(int activeIndex) {
    final list = queue.state.active;
    for (var i = 0; i <= math.min(activeIndex, list.length - 1); i++) {
      if (list[i].isRecommendation) _seen.add(list[i].uid);
    }
  }

  /// [markSeen] by the uid of the last visible generated item. Returns false
  /// if it is not in the queue.
  bool markSeenUid(int uid) {
    final i = queue.state.active.indexWhere((e) => e.uid == uid);
    if (i >= 0) markSeen(i);
    return i >= 0;
  }

  /// Feeds the novelty bandit (§8.3) with the play [event] of queue item
  /// [uid], only when the item was shown as [RecoHint.newForYou]. Returns
  /// whether the reaction was recorded.
  bool recordPlay(int uid, PlayEvent event) {
    final b = bandit;
    if (b == null || hintFor(uid) != RecoHint.newForYou || event.context == null) return false;
    b.recordEvent(event, quickSkipMs: quickSkipMs);
    return true;
  }

  /// Stops listening to the controller.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    queue.unlisten(_onState);
  }

  // -------------------------------------------------------------- internals

  void _onState(QueueState s) {
    if (_busy || _disposed) return;
    _busy = true;
    try {
      _sync(s);
    } finally {
      _busy = false;
      final now = queue.state;
      _known = {for (final i in now.items) i.uid};
      _everKnown.addAll(_known);
      _wasRecommendations = now.source == QueueSourceMode.recommendations;
      _lastSeenUntil = now.seenUntil;
      _lastNextUid = now.upcoming.isEmpty ? null : now.upcoming.first.uid;
    }
  }

  void _sync(QueueState s) {
    if (s.source != QueueSourceMode.recommendations || s.isEmpty) return;
    final uids = {for (final i in s.items) i.uid};
    final newSession = !_wasRecommendations || !_known.any(uids.contains);
    if (newSession) {
      final cur = s.currentIndex;
      // Upcoming generated items exist only in a restored snapshot (turning
      // the source off drops them; `setQueue` adds none).
      final restoring = s.upcoming.any((i) => i.isRecommendation);
      _seen.clear();
      if (restoring) {
        _setSeeds(s.seeds.isNotEmpty ? s.seeds : [s.current!.trackId]);
        _markSeenUntil(s, s.seenUntil);
      } else {
        _recs.removeWhere((uid, _) => !uids.contains(uid));
        _hints.removeWhere((uid, _) => !uids.contains(uid));
        _setSeeds([s.active[cur].trackId]);
        _regenerate(GenerateReason.start);
      }
    } else {
      // Seeds replaced from outside (a restored snapshot, the app).
      if (!_listEquals(s.seeds, _seeds) && s.seeds.isNotEmpty) _seeds = List.of(s.seeds);
      if (s.seenUntil > _lastSeenUntil) _markSeenUntil(s, s.seenUntil);
      final added = [
        for (final i in s.active)
          if (i.isManual && !_everKnown.contains(i.uid)) i.trackId,
      ];
      if (added.isNotEmpty) {
        _setSeeds([..._seeds, ...added.where((id) => !_seeds.contains(id))]);
        _regenerate(GenerateReason.rebuild);
      }
    }
    _refillIfNeeded();
  }

  void _markSeenUntil(QueueState s, int index) {
    for (var i = 0; i <= math.min(index, s.active.length - 1); i++) {
      if (s.active[i].isRecommendation) _seen.add(s.active[i].uid);
    }
  }

  void _setSeeds(List<int> seeds) {
    _seeds = List.of(seeds);
    if (!_listEquals(queue.state.seeds, _seeds)) queue.setSeeds(_seeds);
  }

  /// Replaces the generated items of the trailing run below every fixed item
  /// (current, next, seen) and tops the generated part up to [batchSize].
  void _regenerate(GenerateReason reason) {
    final s = queue.state;
    final list = s.active;
    final cur = s.currentIndex;
    // Fixed: current, next, the item that was next before this change (it
    // may already be preloaded or shown as "next"), and every seen item.
    var lastFixed = cur + 1;
    for (var i = lastFixed + 1; i < list.length; i++) {
      if (_seen.contains(list[i].uid) || list[i].uid == _lastNextUid) lastFixed = i;
    }
    var start = list.length;
    while (start > lastFixed + 1 && list[start - 1].isRecommendation) {
      start--;
    }
    final removable = list.sublist(start);
    final keptAhead = s.upcoming.where((i) => i.isRecommendation).length - removable.length;
    final count = math.max(removable.length, batchSize - keptAhead);
    _produce(reason, count, kept: list.sublist(0, start), replace: removable);
  }

  void _refillIfNeeded() {
    final s = queue.state;
    if (s.source != QueueSourceMode.recommendations || s.isEmpty) return;
    final ahead = s.upcoming.where((i) => i.isRecommendation).length;
    if (ahead >= refillThreshold && s.status != QueueStatus.awaitingMore) return;
    _produce(GenerateReason.extend, batchSize, kept: s.active, replace: const [], session: sessionVector?.call());
  }

  void _produce(
    GenerateReason reason,
    int count, {
    required List<QueueItem> kept,
    required List<QueueItem> replace,
    TrackVectors? session,
  }) {
    if (count <= 0) return;
    final replacing = {for (final i in replace) i.uid};
    final exclude = <int>{
      for (final i in queue.state.items)
        if (!replacing.contains(i.uid)) i.trackId,
      ...?recentlyPlayed?.call(),
    };
    final artists = [
      for (final i in kept)
        if (i.artistKey != null) i.artistKey!,
    ];
    final request = GenerateRequest(
      reason: reason,
      seeds: _seeds,
      count: count,
      exclude: exclude,
      sessionVector: session,
      recentArtists: artists.sublist(math.max(0, artists.length - recentArtistWindow)),
    );
    final picked = <Recommendation>[];
    final ids = <int>{};
    for (final r in generate(request)) {
      if (picked.length == count) break;
      if (exclude.contains(r.trackId) || _seeds.contains(r.trackId) || !ids.add(r.trackId)) continue;
      picked.add(r);
    }
    // Nothing new: keep the current tail rather than dropping it.
    if (picked.isEmpty) return;
    final added = queue.replaceRecommendations(replacing, [for (final r in picked) trackOf(r.trackId)]);
    for (final uid in replacing) {
      _recs.remove(uid);
      _hints.remove(uid);
    }
    for (var i = 0; i < added.length; i++) {
      _recs[added[i].uid] = picked[i];
      _hints[added[i].uid] = picked[i].hint;
    }
  }
}

bool _listEquals(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
