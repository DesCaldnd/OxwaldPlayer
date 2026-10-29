import 'package:drift/drift.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../database.dart';
import '../tables.dart';

part 'stats_dao.g.dart';

@DriftAccessor(tables: [TrackStats])
class StatsDao extends DatabaseAccessor<OxwaldDatabase> with _$StatsDaoMixin {
  StatsDao(super.attachedDatabase);

  /// Sets the rating of [trackId] (creates the stats row if needed).
  Future<void> setRating(int trackId, Rating rating) =>
      into(trackStats).insertOnConflictUpdate(
        TrackStatsCompanion(trackId: Value(trackId), rating: Value(rating)),
      );

  /// Rating of [trackId]; [Rating.none] when never rated.
  Future<Rating> rating(int trackId) async =>
      (await statsFor(trackId))?.rating ?? Rating.none;

  /// Ratings for many tracks; unrated tracks are absent from the map.
  Future<Map<int, Rating>> ratings(List<int> trackIds) async {
    final rows =
        await (select(trackStats)..where(
              (s) => s.trackId.isIn(trackIds) & s.rating.equals(0).not(),
            ))
            .get();
    return {for (final r in rows) r.trackId: r.rating};
  }

  Future<TrackStatsRow?> statsFor(int trackId) => (select(
    trackStats,
  )..where((s) => s.trackId.equals(trackId))).getSingleOrNull();

  Stream<TrackStatsRow?> watchStatsFor(int trackId) => (select(
    trackStats,
  )..where((s) => s.trackId.equals(trackId))).watchSingleOrNull();

  /// Every stats row (for ranking / statistics screens).
  Future<List<TrackStatsRow>> allStats() => select(trackStats).get();
}
