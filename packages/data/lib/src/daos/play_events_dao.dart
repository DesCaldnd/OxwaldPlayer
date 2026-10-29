import 'package:drift/drift.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../database.dart';
import '../mappers.dart';
import '../tables.dart';

part 'play_events_dao.g.dart';

@DriftAccessor(tables: [PlayEvents, TrackStats, Tracks])
class PlayEventsDao extends DatabaseAccessor<OxwaldDatabase>
    with _$PlayEventsDaoMixin {
  PlayEventsDao(super.attachedDatabase);

  /// Inserts [e] and updates the denormalized `track_stats` row in the same
  /// transaction: `plays += counted`, `quick_skips += quick_skip`,
  /// `total_ms += played_ms`; `first_played`/`last_played` track counted
  /// plays only. Throws if an event with the same id exists.
  Future<void> insert(PlayEvent e) => transaction(() async {
    await into(playEvents).insert(e.toCompanion());
    final old = await (select(
      trackStats,
    )..where((s) => s.trackId.equals(e.trackId))).getSingleOrNull();
    final counted = e.counted;
    int? first = old?.firstPlayed, last = old?.lastPlayed;
    if (counted) {
      first = first == null || e.startedAt < first ? e.startedAt : first;
      last = last == null || e.startedAt > last ? e.startedAt : last;
    }
    await into(trackStats).insertOnConflictUpdate(
      TrackStatsCompanion(
        trackId: Value(e.trackId),
        plays: Value((old?.plays ?? 0) + (counted ? 1 : 0)),
        quickSkips: Value((old?.quickSkips ?? 0) + (e.quickSkip ? 1 : 0)),
        totalMs: Value((old?.totalMs ?? 0) + e.playedMs),
        firstPlayed: Value(first),
        lastPlayed: Value(last),
      ),
    );
  });

  /// Rebuilds the `track_stats` aggregates of [trackId] from its events,
  /// keeping the rating.
  Future<void> recomputeStats(int trackId) => transaction(() async {
    final row = await customSelect(
      'SELECT COALESCE(SUM(counted), 0) AS plays, '
      'COALESCE(SUM(quick_skip), 0) AS skips, '
      'COALESCE(SUM(played_ms), 0) AS total, '
      'MIN(CASE WHEN counted THEN started_at END) AS first, '
      'MAX(CASE WHEN counted THEN started_at END) AS last '
      'FROM play_event WHERE track_id = ?',
      variables: [Variable.withInt(trackId)],
      readsFrom: {playEvents},
    ).getSingle();
    await into(trackStats).insertOnConflictUpdate(
      TrackStatsCompanion(
        trackId: Value(trackId),
        plays: Value(row.read<int>('plays')),
        quickSkips: Value(row.read<int>('skips')),
        totalMs: Value(row.read<int>('total')),
        firstPlayed: Value(row.readNullable<int>('first')),
        lastPlayed: Value(row.readNullable<int>('last')),
      ),
    );
  });

  /// Merges events (data transfer, §11.2.7): events whose id already exists
  /// or whose track is unknown are skipped; stats of affected tracks are
  /// recomputed. Returns the number of inserted events.
  Future<int> insertAllIgnoringDuplicates(Iterable<PlayEvent> events) =>
      transaction(() async {
        final list = events.toList();
        final trackIds = list.map((e) => e.trackId).toSet().toList();
        final known = <int>{};
        final existingIds = <String>{};
        const chunk = 500;
        for (var i = 0; i < trackIds.length; i += chunk) {
          final part = trackIds.skip(i).take(chunk).toList();
          final q = selectOnly(tracks)
            ..addColumns([tracks.id])
            ..where(tracks.id.isIn(part));
          known.addAll((await q.get()).map((r) => r.read(tracks.id)!));
        }
        final ids = list.map((e) => e.id).toSet().toList();
        for (var i = 0; i < ids.length; i += chunk) {
          final part = ids.skip(i).take(chunk).toList();
          final q = selectOnly(playEvents)
            ..addColumns([playEvents.id])
            ..where(playEvents.id.isIn(part));
          existingIds.addAll((await q.get()).map((r) => r.read(playEvents.id)!));
        }
        final affected = <int>{};
        var inserted = 0;
        for (final e in list) {
          if (!known.contains(e.trackId) || !existingIds.add(e.id)) continue;
          await into(playEvents).insert(e.toCompanion());
          affected.add(e.trackId);
          inserted++;
        }
        for (final t in affected) {
          await recomputeStats(t);
        }
        return inserted;
      });

  /// Events with `fromMs <= started_at < toMs`, oldest first; optionally of
  /// one track.
  Future<List<PlayEvent>> eventsBetween(
    int fromMs,
    int toMs, {
    int? trackId,
  }) async {
    final q = select(playEvents)
      ..where(
        (p) =>
            p.startedAt.isBiggerOrEqualValue(fromMs) &
            p.startedAt.isSmallerThanValue(toMs) &
            (trackId == null ? const Constant(true) : p.trackId.equals(trackId)),
      )
      ..orderBy([
        (p) => OrderingTerm.asc(p.startedAt),
        (p) => OrderingTerm.asc(p.id),
      ]);
    return (await q.get()).map((r) => r.toModel()).toList();
  }

  Future<PlayEvent?> byId(String id) async => (await (select(
    playEvents,
  )..where((p) => p.id.equals(id))).getSingleOrNull())?.toModel();
}
