import 'package:oxwald_app/domain/stats.dart';
import 'package:oxwald_core/oxwald_core.dart';

/// An all-zero [UserStats] of [period]; override any block.
UserStats fakeUserStats({
  StatsPeriod period = StatsPeriod.month,
  PeriodRange range = PeriodRange.unbounded,
  ChartGranularity? granularity,
  int totalListenedMs = 0,
  int? musicListenedMs,
  int listens = 0,
  int quickSkips = 0,
  int uniqueTracks = 0,
  List<ChartBucket> chart = const [],
  List<RankedEntry<Track>> topTracks = const [],
  List<RankedEntry<String>> topArtists = const [],
  List<RankedEntry<AlbumKey>> topAlbums = const [],
  List<RankedEntry<String>> topFolders = const [],
  List<MoodPoint> moodMap = const [],
  ActivityHeatmap? heatmap,
  LibraryShare libraryShare = const LibraryShare(listened: 0, total: 0),
  List<Track> neverOpened = const [],
  LibraryShare? neverOpenedShare,
  List<ForgottenFavorite> forgottenFavorites = const [],
  AudiobookStats audiobooks = const AudiobookStats(listenedMs: 0, finished: []),
}) => UserStats(
  period: period,
  range: range,
  granularity: granularity ?? period.defaultGranularity,
  totalListenedMs: totalListenedMs,
  musicListenedMs: musicListenedMs ?? totalListenedMs,
  listens: listens,
  quickSkips: quickSkips,
  uniqueTracks: uniqueTracks,
  chart: chart,
  topTracks: topTracks,
  topArtists: topArtists,
  topAlbums: topAlbums,
  topFolders: topFolders,
  moodMap: moodMap,
  heatmap: heatmap ?? ActivityHeatmap(List<int>.filled(7 * 24, 0)),
  libraryShare: libraryShare,
  neverOpened: neverOpened,
  neverOpenedShare: neverOpenedShare ?? LibraryShare(listened: neverOpened.length, total: libraryShare.total),
  forgottenFavorites: forgottenFavorites,
  audiobooks: audiobooks,
);

/// [TrackStats] of a never-played track; override any field.
TrackStats fakeTrackStats(
  int trackId, {
  TrackPlayStats summary = const TrackPlayStats(),
  int allPlays = 0,
  int completedPlays = 0,
  List<ChartBucket> monthly = const [],
  List<Track> similar = const [],
  MoodCoordinates? mood,
  ContextProfile context = ContextProfile.empty,
}) => TrackStats(
  trackId: trackId,
  summary: summary,
  allPlays: allPlays,
  completedPlays: completedPlays,
  monthly: monthly,
  similar: similar,
  mood: mood,
  context: context,
);

/// One recorded [FakeStatsRepository.userStats] call.
typedef UserStatsCall = ({StatsPeriod period, int shift});

/// In-memory [StatsRepository] (UTC zone by default). [userStatsFor] builds the answer per call
/// (default: [fakeUserStats] of the requested period); calls are recorded in [userStatsCalls].
class FakeStatsRepository implements StatsRepository {
  FakeStatsRepository({
    this.userStatsFor,
    Map<int, TrackStats> trackStats = const {},
    List<Track> tracks = const [],
    this.timeZone = FixedOffsetTimeZone.utc,
    this.error,
  }) : _trackStats = {...trackStats},
       _tracks = {for (final t in tracks) t.id: t};

  UserStats Function(StatsPeriod period, int shift)? userStatsFor;
  final Map<int, TrackStats> _trackStats;
  final Map<int, Track> _tracks;

  /// When set, every call throws it.
  Object? error;

  @override
  final LocalTimeZone timeZone;

  final List<UserStatsCall> userStatsCalls = [];
  final List<int> trackStatsCalls = [];

  void putTrackStats(TrackStats s) => _trackStats[s.trackId] = s;
  void putTrack(Track t) => _tracks[t.id] = t;

  @override
  Future<UserStats> userStats(StatsPeriod period, {int shift = 0}) async {
    userStatsCalls.add((period: period, shift: shift));
    if (error != null) throw error!;
    return userStatsFor?.call(period, shift) ?? fakeUserStats(period: period);
  }

  @override
  Future<TrackStats> trackStats(int trackId) async {
    trackStatsCalls.add(trackId);
    if (error != null) throw error!;
    return _trackStats[trackId] ?? fakeTrackStats(trackId);
  }

  @override
  Future<List<Track>> tracksByIds(List<int> ids) async {
    if (error != null) throw error!;
    return [
      for (final id in ids)
        if (_tracks[id] != null) _tracks[id]!,
    ];
  }
}
