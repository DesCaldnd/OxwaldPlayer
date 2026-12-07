import 'package:drift/drift.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../database.dart';

part 'stats_dao.g.dart';

@DriftAccessor(include: {'../schema.drift'})
class StatsDao extends DatabaseAccessor<OxwaldDatabase> with _$StatsDaoMixin {
  StatsDao(super.attachedDatabase);

  /// Timestamps are local metadata because the numeric track IDs are device-specific.
  static const ratingTimestampPrefix = 'device.sync.rating.';

  /// Sets the rating (including an explicit removal) at the current device time.
  Future<void> setRating(int trackId, Rating rating) => transaction(() async {
    final key = '$ratingTimestampPrefix$trackId';
    final last = await attachedDatabase.settingsDao.getInt(key) ?? 0;
    final now = attachedDatabase.clock.nowMs();
    await _writeRating(trackId, rating, now > last ? now : last + 1);
  });

  Future<void> _writeRating(int trackId, Rating rating, int timestamp) async {
    await into(trackStats).insertOnConflictUpdate(TrackStatsCompanion(trackId: Value(trackId), rating: Value(rating)));
    await attachedDatabase.settingsDao.setInt('$ratingTimestampPrefix$trackId', timestamp);
  }

  /// Applies a cloud rating only if it wins the same conflict order on every device.
  Future<void> mergeRating(int trackId, Rating rating, int timestamp) => transaction(() async {
    final current = await this.rating(trackId);
    final last = await attachedDatabase.settingsDao.getInt('$ratingTimestampPrefix$trackId');
    if (last == null || timestamp > last || (timestamp == last && ratingOrder(rating) > ratingOrder(current))) {
      await _writeRating(trackId, rating, timestamp);
    }
  });

  /// An explicit removal wins an exact clock tie; remaining ties are deterministic.
  static int ratingOrder(Rating rating) => switch (rating) {
    Rating.none => 2,
    Rating.like => 1,
    Rating.dislike => 0,
  };

  /// Rating of [trackId]; [Rating.none] when never rated.
  Future<Rating> rating(int trackId) async => (await statsFor(trackId))?.rating ?? Rating.none;

  /// Ratings for many track; unrated track are absent from the map.
  Future<Map<int, Rating>> ratings(List<int> trackIds) async {
    final rows = await (select(trackStats)..where((s) => s.trackId.isIn(trackIds) & s.rating.equals(0).not())).get();
    return {for (final r in rows) r.trackId: r.rating};
  }

  Future<TrackStatsRow?> statsFor(int trackId) =>
      (select(trackStats)..where((s) => s.trackId.equals(trackId))).getSingleOrNull();

  Stream<TrackStatsRow?> watchStatsFor(int trackId) =>
      (select(trackStats)..where((s) => s.trackId.equals(trackId))).watchSingleOrNull();

  /// Every stats row (for ranking / statistics screens).
  Future<List<TrackStatsRow>> allStats() => select(trackStats).get();
}
