import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_stats/oxwald_stats.dart';

export 'package:oxwald_stats/oxwald_stats.dart'
    show
        ActivityHeatmap,
        AlbumKey,
        AudiobookStats,
        ChartBucket,
        ChartGranularity,
        ContextFeature,
        ContextHighlight,
        ContextProfile,
        FixedOffsetTimeZone,
        ForgottenFavorite,
        LibraryShare,
        LocalCalendar,
        LocalTimeZone,
        MoodCoordinates,
        MoodPoint,
        PeriodRange,
        RankedEntry,
        StatsPeriod,
        SystemTimeZone,
        TrackPlayStats,
        TrackStats,
        UserStats;

/// Listening statistics for the «Я» screen (17) and the track info screen (18), §9.3.
///
/// Implemented in app/lib/integration over the DB (play events, tracks, books, embeddings) with
/// `computeUserStats` / `computeTrackStats` from `oxwald_stats`.
abstract interface class StatsRepository {
  /// Zone used to bucket days/months/hours; the UI formats chart labels and dates in it.
  LocalTimeZone get timeZone;

  /// Stats of the calendar [period] containing now; [shift] moves by whole periods
  /// (−1 = previous week/month/year), ignored for [StatsPeriod.allTime].
  Future<UserStats> userStats(StatsPeriod period, {int shift = 0});

  /// Per-track stats (counts, monthly chart, context profile, similar tracks, mood).
  Future<TrackStats> trackStats(int trackId);

  /// Tracks by id (hidden included) in the order of [ids]; unknown ids are skipped.
  /// Used for the track header and to name mood-map points.
  Future<List<Track>> tracksByIds(List<int> ids);
}
