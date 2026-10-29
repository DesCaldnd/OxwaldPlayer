import 'package:oxwald_core/oxwald_core.dart';

import 'context_profile.dart';
import 'period.dart';

/// One chart bar: local day or month `[startMs, endMs)`.
class ChartBucket {
  const ChartBucket({required this.startMs, required this.endMs, this.listenedMs = 0, this.listens = 0});

  final int startMs;
  final int endMs;

  /// Sum of `playedMs` of events started in this bucket.
  final int listenedMs;

  /// Counted listens started in this bucket.
  final int listens;

  @override
  bool operator ==(Object other) =>
      other is ChartBucket &&
      other.startMs == startMs &&
      other.endMs == endMs &&
      other.listenedMs == listenedMs &&
      other.listens == listens;

  @override
  int get hashCode => Object.hash(startMs, endMs, listenedMs, listens);

  @override
  String toString() => 'ChartBucket($startMs, ms: $listenedMs, listens: $listens)';
}

/// Valence × arousal coordinates of a track (from embeddings, §8).
class MoodCoordinates {
  const MoodCoordinates(this.valence, this.arousal);

  final double valence;
  final double arousal;

  @override
  bool operator ==(Object other) => other is MoodCoordinates && other.valence == valence && other.arousal == arousal;

  @override
  int get hashCode => Object.hash(valence, arousal);
}

/// A point of the mood map; size is [listenedMs].
class MoodPoint {
  const MoodPoint({required this.trackId, required this.mood, required this.listenedMs});

  final int trackId;
  final MoodCoordinates mood;
  final int listenedMs;

  double get valence => mood.valence;
  double get arousal => mood.arousal;
}

/// Album identity in top lists.
class AlbumKey implements Comparable<AlbumKey> {
  const AlbumKey(this.artist, this.album);

  /// Artist key (album artist, else artist).
  final String artist;
  final String album;

  @override
  int compareTo(AlbumKey other) {
    final c = album.compareTo(other.album);
    return c != 0 ? c : artist.compareTo(other.artist);
  }

  @override
  bool operator ==(Object other) => other is AlbumKey && other.artist == artist && other.album == album;

  @override
  int get hashCode => Object.hash(artist, album);

  @override
  String toString() => 'AlbumKey($artist — $album)';
}

/// An entry of a "top" list.
class RankedEntry<K> {
  const RankedEntry({required this.key, required this.listens, required this.listenedMs, this.trackCount = 1});

  /// [Track] for top tracks, artist name, [AlbumKey], or folder path.
  final K key;

  /// Counted listens in the period.
  final int listens;
  final int listenedMs;

  /// Distinct tracks of the group that contributed (1 for top tracks).
  final int trackCount;

  @override
  String toString() => 'RankedEntry($key, $listens, $listenedMs ms)';
}

/// Listening time per local day of week × hour.
class ActivityHeatmap {
  ActivityHeatmap(this.cells) : assert(cells.length == 7 * 24);

  /// Row-major `[weekday * 24 + hour]`, weekday 0 = Monday, in ms.
  final List<int> cells;

  int at(int weekday, int hour) => cells[weekday * 24 + hour];

  int get maxMs => cells.fold(0, (a, b) => b > a ? b : a);

  int get totalMs => cells.fold(0, (a, b) => a + b);
}

/// Share of the (visible music) library listened to.
class LibraryShare {
  const LibraryShare({required this.listened, required this.total});

  final int listened;
  final int total;

  /// 0..1; 0 for an empty library.
  double get ratio => total == 0 ? 0 : listened / total;
}

/// A track listened a lot long ago.
class ForgottenFavorite {
  const ForgottenFavorite({required this.track, required this.listens, required this.lastListenMs});

  final Track track;

  /// All-time counted listens.
  final int listens;

  /// Last counted listen (`startedAt`).
  final int lastListenMs;
}

class AudiobookStats {
  const AudiobookStats({required this.listenedMs, required this.finished});

  /// `playedMs` of events (in the period) whose track is a book part.
  final int listenedMs;

  /// Books with status finished whose `updatedAt` is in the period, latest first.
  final List<Book> finished;

  int get finishedCount => finished.length;
  double get hours => listenedMs / 3600000;
}

/// View model of the «Я» screen (§9.3, screen 17).
class UserStats {
  const UserStats({
    required this.period,
    required this.range,
    required this.granularity,
    required this.totalListenedMs,
    required this.musicListenedMs,
    required this.listens,
    required this.quickSkips,
    required this.uniqueTracks,
    required this.chart,
    required this.topTracks,
    required this.topArtists,
    required this.topAlbums,
    required this.topFolders,
    required this.moodMap,
    required this.heatmap,
    required this.libraryShare,
    required this.neverOpened,
    required this.neverOpenedShare,
    required this.forgottenFavorites,
    required this.audiobooks,
  });

  final StatsPeriod period;
  final PeriodRange range;
  final ChartGranularity granularity;

  /// All listening in the period (music + audiobooks).
  final int totalListenedMs;
  final int musicListenedMs;

  /// Counted listens of music tracks.
  final int listens;
  final int quickSkips;

  /// Music tracks with ≥ 1 counted listen in the period.
  final int uniqueTracks;

  /// From the period start (all time: first event) to the bucket containing
  /// now (or the period end for past periods). Includes audiobooks.
  final List<ChartBucket> chart;
  final List<RankedEntry<Track>> topTracks;
  final List<RankedEntry<String>> topArtists;
  final List<RankedEntry<AlbumKey>> topAlbums;
  final List<RankedEntry<String>> topFolders;

  /// Music tracks listened in the period that have mood coordinates, largest first.
  final List<MoodPoint> moodMap;

  /// All listening in the period (music + audiobooks).
  final ActivityHeatmap heatmap;
  final LibraryShare libraryShare;

  /// All-time: visible music tracks without any play event; oldest added first.
  final List<Track> neverOpened;

  /// `neverOpened.length` relative to the visible music library.
  final LibraryShare neverOpenedShare;

  /// All-time; most-listened first.
  final List<ForgottenFavorite> forgottenFavorites;
  final AudiobookStats audiobooks;
}

/// Denormalized per-track aggregates, identical to the DB `track_stats` row
/// (without rating): `plays` and `first/lastPlayed` count only counted
/// listens; `totalMs` sums `playedMs` of every event.
class TrackPlayStats {
  const TrackPlayStats({this.plays = 0, this.quickSkips = 0, this.totalMs = 0, this.firstPlayed, this.lastPlayed});

  final int plays;
  final int quickSkips;
  final int totalMs;
  final int? firstPlayed;
  final int? lastPlayed;

  @override
  bool operator ==(Object other) =>
      other is TrackPlayStats &&
      other.plays == plays &&
      other.quickSkips == quickSkips &&
      other.totalMs == totalMs &&
      other.firstPlayed == firstPlayed &&
      other.lastPlayed == lastPlayed;

  @override
  int get hashCode => Object.hash(plays, quickSkips, totalMs, firstPlayed, lastPlayed);

  @override
  String toString() => 'TrackPlayStats(plays: $plays, skips: $quickSkips, ms: $totalMs, $firstPlayed..$lastPlayed)';
}

/// View model of the track «Info» screen (§9.3, screen 18).
class TrackStats {
  const TrackStats({
    required this.trackId,
    required this.summary,
    required this.allPlays,
    required this.completedPlays,
    required this.monthly,
    required this.similar,
    this.mood,
    this.context = ContextProfile.empty,
  });

  final int trackId;

  /// Counted listens, quick skips, total time, first & last counted listen.
  final TrackPlayStats summary;

  /// Every play event of the track (counted or not).
  final int allPlays;

  /// Events that ended with [EndReason.completed].
  final int completedPlays;
  final List<ChartBucket> monthly;
  final List<Track> similar;
  final MoodCoordinates? mood;

  /// Distribution of counted listens over contexts (§7.5); the «Когда вы его
  /// слушаете» card uses [ContextProfile.topContexts].
  final ContextProfile context;

  int get listens => summary.plays;
  int get quickSkips => summary.quickSkips;
  int get totalMs => summary.totalMs;
  int? get firstListenMs => summary.firstPlayed;
  int? get lastListenMs => summary.lastPlayed;

  /// `completedPlays / allPlays` (0..1); null when never played.
  double? get completionRate => allPlays == 0 ? null : completedPlays / allPlays;
}

/// Result of [mergeEvents].
class EventMergeResult {
  const EventMergeResult({required this.merged, required this.added, required this.duplicates, required this.rejected});

  /// Existing events (first occurrence per id) followed by [added].
  final List<PlayEvent> merged;

  /// Incoming events whose id was new, in incoming order.
  final List<PlayEvent> added;

  /// Incoming events skipped because the id already existed (or repeated).
  final int duplicates;

  /// Incoming events refused by the `accept` filter.
  final int rejected;
}
