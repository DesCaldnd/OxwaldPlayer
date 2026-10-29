import 'dart:async';
import 'dart:typed_data';

import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart' hide TrackStats;
import 'package:oxwald_reco/oxwald_reco.dart' show VectorIndex;
import 'package:oxwald_stats/oxwald_stats.dart';

import '../domain/library_repository.dart';
import '../domain/stats.dart';
import '../features/settings/settings_ports.dart';
import '../integration/reco/reco_snapshot.dart' show EmbeddingBlobs, decodeEmbeddings;

/// DEAM valence/arousal (1..9, as stored) → the stats mood plane (−1..1).
MoodCoordinates moodCoordinatesOf(double valence, double arousal) =>
    MoodCoordinates(((valence - 5) / 4).clamp(-1.0, 1.0), ((arousal - 5) / 4).clamp(-1.0, 1.0));

/// [StatsRepository] over the database: loads play events, tracks and books and aggregates them with
/// `oxwald_stats`; mood coordinates come from the analysis embeddings. Similar tracks are the nearest neighbours in the
/// recommender's [VectorIndex] ([indexSource]), else in an index built from the embeddings on demand.
class DbStatsRepository implements StatsRepository {
  DbStatsRepository(this._db, {Clock clock = const SystemClock(), this.timeZone = const SystemTimeZone()})
    : _clock = clock;

  final OxwaldDatabase _db;
  final Clock _clock;

  /// Number of similar tracks shown in the per-track stats.
  static const similarCount = 10;

  /// The recommender's current index (null while there is none); set once the recommendations are running.
  VectorIndex? Function()? indexSource;

  @override
  final LocalTimeZone timeZone;

  /// Upper bound of the event query (one day ahead tolerates small clock skew).
  int get _until => _clock.nowMs() + const Duration(days: 1).inMilliseconds;

  @override
  Future<UserStats> userStats(StatsPeriod period, {int shift = 0}) async {
    final events = await _db.playEventsDao.eventsBetween(0, _until);
    final tracks = await _db.tracksDao.all(const TrackFilter(hidden: null, includeMissing: true));
    final books = await _db.booksDao.allBooks();
    final moods = {for (final e in await _db.embeddingsDao.all()) e.trackId: moodCoordinatesOf(e.valence, e.arousal)};
    return computeUserStats(
      moods: moods,
      events: events,
      library: StatsLibrary(tracks: tracks, books: books),
      period: period,
      clock: _clock,
      zone: timeZone,
      shift: shift,
    );
  }

  @override
  Future<TrackStats> trackStats(int trackId) async {
    final e = await _db.embeddingsDao.get(trackId);
    return computeTrackStats(
      trackId: trackId,
      events: await _db.playEventsDao.eventsBetween(0, _until, trackId: trackId),
      clock: _clock,
      zone: timeZone,
      mood: e == null ? null : moodCoordinatesOf(e.valence, e.arousal),
      similar: await _similar(trackId, e),
    );
  }

  /// Up to [similarCount] present, visible tracks nearest to [trackId] by mood and style (most similar first).
  Future<List<Track>> _similar(int trackId, EmbeddingRow? own) async {
    if (own == null) return const [];
    try {
      var index = indexSource?.call();
      if (index == null || !index.contains(trackId)) {
        final rows = await _db.embeddingsDao.all(modelVer: own.modelVer);
        final vectors = decodeEmbeddings([
          for (final r in rows) EmbeddingBlobs(r.trackId, r.mood, r.style, Uint8List(0), r.valence, r.arousal),
        ], null);
        if (!vectors.containsKey(trackId)) return const [];
        index = VectorIndex(vectors);
      }
      final ids = [for (final n in index.knnOf(trackId, similarCount * 3)) n.id];
      final found = await _db.tracksDao.byIds(ids);
      return [
        for (final t in found)
          if (!t.hidden && !t.isBook) t,
      ].take(similarCount).toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<List<Track>> tracksByIds(List<int> ids) async {
    final found = {for (final t in await _db.tracksDao.byIds(ids, includeMissing: true)) t.id: t};
    return [for (final id in ids) ?found[id]];
  }
}

/// Fallback when the background analysis cannot start (tests, no WorkManager): reports the analyzed share of the library and does
/// nothing on [runNow].
class LibraryAnalysisController implements AnalysisController {
  LibraryAnalysisController(this._library);

  final LibraryRepository _library;

  @override
  Stream<AnalysisProgress> watch() =>
      _library.watchCounts(TrackKind.music).map((c) => AnalysisProgress(done: c.analyzed, total: c.tracks));

  @override
  Future<void> runNow() async {}
}

/// No system folder picker is exposed by the platform plugin yet: always "cancelled".
class UnavailableFolderPicker implements FolderPicker {
  const UnavailableFolderPicker();

  @override
  Future<String?> pickFolder() async => null;
}
