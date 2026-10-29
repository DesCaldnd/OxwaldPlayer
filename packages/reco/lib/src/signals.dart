import 'dart:math' as math;
import 'dart:typed_data';

import 'package:oxwald_core/oxwald_core.dart';

import 'vectors.dart';

/// `recent(c)` (§8.2): 1 when the track was played less than [full] ago,
/// 0 from [zero] on, in between a smoothstep over *log* time (so the penalty
/// fades quickly during the first day and slowly afterwards). 0 when never
/// played ([ageMs] null). Negative ages (clock skew) count as «just now».
double recentPenalty(
  int? ageMs, {
  Duration full = const Duration(hours: 2),
  Duration zero = const Duration(days: 3),
}) {
  if (ageMs == null) return 0;
  final f = full.inMilliseconds, z = zero.inMilliseconds;
  if (ageMs < f) return 1;
  if (ageMs >= z) return 0;
  final t = (math.log(ageMs) - math.log(f)) / (math.log(z) - math.log(f));
  return 1 - t * t * (3 - 2 * t);
}

/// Exponential decay weight `0.5^(age / halfLife)`; future events weigh 1.
double decayWeight(int ageMs, Duration halfLife) {
  if (ageMs <= 0) return 1;
  return math.pow(0.5, ageMs / halfLife.inMilliseconds).toDouble();
}

/// What the ranking needs to know about one track's history.
class TrackHistory {
  int countedListens = 0;

  /// Start of the most recent play of any kind (for `recent`).
  int? lastPlayedAny;

  /// Start of the most recent counted listen (for the `longNotHeard` hint).
  int? lastCounted;

  /// Plays and quick skips (< 30 s, pressed «next») inside the skip window.
  int windowPlays = 0, windowQuickSkips = 0;

  /// `skip(c)` (§8.2): share of quick skips among the plays of the last 30
  /// days; 0 without plays.
  double get skipShare => windowPlays == 0 ? 0 : windowQuickSkips / windowPlays;
}

/// Aggregates [events] into per-track [TrackHistory] relative to [nowMs].
Map<int, TrackHistory> buildHistories(
  Iterable<PlayEvent> events, {
  required int nowMs,
  Duration skipWindow = const Duration(days: 30),
  int quickSkipMs = 30000,
}) {
  final from = nowMs - skipWindow.inMilliseconds;
  final out = <int, TrackHistory>{};
  for (final e in events) {
    final h = out.putIfAbsent(e.trackId, TrackHistory.new);
    final t = e.startedAt;
    if (h.lastPlayedAny == null || t > h.lastPlayedAny!) h.lastPlayedAny = t;
    if (e.counted) {
      h.countedListens++;
      if (h.lastCounted == null || t > h.lastCounted!) h.lastCounted = t;
    }
    if (t >= from) {
      h.windowPlays++;
      if (e.endReason == EndReason.next && e.playedMs < quickSkipMs) h.windowQuickSkips++;
    }
  }
  return out;
}

/// Taste vector (§8.2): exponentially decayed (half-life [halfLife]) weighted
/// average of the (L2-normalized) embeddings of counted listens and likes;
/// a like weighs [likeWeight] listens. A like without a known time
/// ([likedAt] has no entry) is treated as made now. Tracks without
/// [vectors] are skipped. Null when nothing contributes.
TrackVectors? buildTasteVector({
  required Iterable<PlayEvent> events,
  required Map<int, TrackVectors> vectors,
  required int nowMs,
  Iterable<int> likes = const [],
  Map<int, int> likedAt = const {},
  Duration halfLife = const Duration(days: 14),
  double likeWeight = 2,
}) {
  Float64List? mood, style;
  var wSum = 0.0, val = 0.0, aro = 0.0;
  void add(int trackId, double w) {
    final v = vectors[trackId];
    if (v == null || w <= 0) return;
    mood ??= Float64List(v.mood.length);
    style ??= Float64List(v.style.length);
    _addNormalized(mood!, v.mood, w);
    _addNormalized(style!, v.style, w);
    val += w * v.valence;
    aro += w * v.arousal;
    wSum += w;
  }

  for (final e in events) {
    if (e.counted) add(e.trackId, decayWeight(nowMs - e.startedAt, halfLife));
  }
  for (final id in likes) {
    final at = likedAt[id];
    add(id, likeWeight * (at == null ? 1 : decayWeight(nowMs - at, halfLife)));
  }
  if (wSum == 0) return null;
  Float32List fin(Float64List a) => Float32List.fromList([for (final x in a) x / wSum]);
  return TrackVectors(mood: fin(mood!), style: fin(style!), valence: val / wSum, arousal: aro / wSum);
}

void _addNormalized(Float64List acc, Float32List v, double w) {
  final n = norm(v);
  if (n == 0) return;
  for (var i = 0; i < math.min(acc.length, v.length); i++) {
    acc[i] += w * v[i] / n;
  }
}
