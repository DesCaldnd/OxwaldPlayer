import 'package:oxwald_core/oxwald_core.dart';

import 'context_profile.dart';
import 'models.dart';
import 'period.dart';
import 'time_zone.dart';

/// Per-track «Info» stats (§9.3, screen 18) in a single pass over [events]
/// (events of other tracks are ignored, so the whole history can be passed).
///
/// * [TrackStats.summary] follows the DB `track_stats` rules (see [TrackPlayStats]);
/// * completion = events ended with [EndReason.completed] / all events of the
///   track (counted or not, including quick skips);
/// * [TrackStats.monthly] covers the last [months] local calendar months up to
///   and including the current one, oldest first;
/// * [similar] is passed through without the track itself and duplicates.
TrackStats computeTrackStats({
  required int trackId,
  required Iterable<PlayEvent> events,
  required Clock clock,
  LocalTimeZone zone = const SystemTimeZone(),
  int months = 12,
  Iterable<Track> similar = const [],
  MoodCoordinates? mood,
}) {
  final nowMs = clock.nowMs();
  final cal = LocalCalendar(zone);
  final w = cal.wall(nowMs);
  final bounds = months <= 0
      ? const <int>[]
      : bucketBoundaries(
          firstMs: cal.toUtc(DateTime.utc(w.year, w.month - months + 1)),
          lastMs: nowMs,
          granularity: ChartGranularity.month,
          zone: zone,
        );
  final n = bounds.isEmpty ? 0 : bounds.length - 1;
  final bMs = List<int>.filled(n, 0), bListens = List<int>.filled(n, 0);
  final s = TrackPlayStatsBuilder();
  final ctx = ContextProfileBuilder();
  var all = 0, completed = 0;
  for (final e in events) {
    if (e.trackId != trackId) continue;
    s.add(e);
    ctx.add(e);
    all++;
    if (e.endReason == EndReason.completed) completed++;
    final b = bucketIndex(bounds, e.startedAt);
    if (b >= 0) {
      bMs[b] += e.playedMs;
      if (e.counted) bListens[b]++;
    }
  }
  final seen = <int>{trackId};
  return TrackStats(
    trackId: trackId,
    summary: s.build(),
    allPlays: all,
    completedPlays: completed,
    monthly: [
      for (var i = 0; i < n; i++)
        ChartBucket(startMs: bounds[i], endMs: bounds[i + 1], listenedMs: bMs[i], listens: bListens[i]),
    ],
    similar: [
      for (final t in similar)
        if (seen.add(t.id)) t,
    ],
    mood: mood,
    context: ctx.build(),
  );
}

/// Incremental builder with the same semantics as the DB insert path.
class TrackPlayStatsBuilder {
  int plays = 0, quickSkips = 0, totalMs = 0;
  int? firstPlayed, lastPlayed;

  void add(PlayEvent e) {
    totalMs += e.playedMs;
    if (e.quickSkip) quickSkips++;
    if (!e.counted) return;
    plays++;
    final t = e.startedAt;
    if (firstPlayed == null || t < firstPlayed!) firstPlayed = t;
    if (lastPlayed == null || t > lastPlayed!) lastPlayed = t;
  }

  TrackPlayStats build() => TrackPlayStats(
    plays: plays,
    quickSkips: quickSkips,
    totalMs: totalMs,
    firstPlayed: firstPlayed,
    lastPlayed: lastPlayed,
  );
}

/// Recomputes denormalized `track_stats` (§12) from raw events, identical to
/// what the DB maintains; for verification and after transfer merges.
/// Only tracks with at least one event appear.
Map<int, TrackPlayStats> recomputeTrackStats(Iterable<PlayEvent> events) {
  final b = <int, TrackPlayStatsBuilder>{};
  for (final e in events) {
    b.putIfAbsent(e.trackId, TrackPlayStatsBuilder.new).add(e);
  }
  return b.map((k, v) => MapEntry(k, v.build()));
}

/// Merges transferred events into [existing], deduplicating by
/// [PlayEvent.id] (§11.2.7). Duplicates inside [incoming] count once; events
/// refused by [accept] (e.g. unknown track) are dropped. Order is preserved.
EventMergeResult mergeEvents(
  Iterable<PlayEvent> existing,
  Iterable<PlayEvent> incoming, {
  bool Function(PlayEvent e)? accept,
}) {
  final ids = <String>{};
  final merged = <PlayEvent>[
    for (final e in existing)
      if (ids.add(e.id)) e,
  ];
  final added = <PlayEvent>[];
  var dup = 0, rejected = 0;
  for (final e in incoming) {
    if (ids.contains(e.id)) {
      dup++;
    } else if (accept != null && !accept(e)) {
      rejected++;
    } else {
      ids.add(e.id);
      added.add(e);
    }
  }
  merged.addAll(added);
  return EventMergeResult(merged: merged, added: added, duplicates: dup, rejected: rejected);
}
