import 'dart:async';

import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart' hide TrackStats;
import 'package:oxwald_stats/oxwald_stats.dart';

import '../domain/library_repository.dart';
import '../domain/stats.dart';
import '../features/settings/settings_ports.dart';

/// [StatsRepository] over the database: loads play events, tracks and books and aggregates them with
/// `oxwald_stats`. Similar tracks and mood coordinates need the ML embeddings and stay empty until then.
class DbStatsRepository implements StatsRepository {
  DbStatsRepository(this._db, {Clock clock = const SystemClock(), this.timeZone = const SystemTimeZone()})
    : _clock = clock;

  final OxwaldDatabase _db;
  final Clock _clock;

  @override
  final LocalTimeZone timeZone;

  /// Upper bound of the event query (one day ahead tolerates small clock skew).
  int get _until => _clock.nowMs() + const Duration(days: 1).inMilliseconds;

  @override
  Future<UserStats> userStats(StatsPeriod period, {int shift = 0}) async {
    final events = await _db.playEventsDao.eventsBetween(0, _until);
    final tracks = await _db.tracksDao.all(const TrackFilter(hidden: null, includeMissing: true));
    final books = await _db.booksDao.allBooks();
    return computeUserStats(
      events: events,
      library: StatsLibrary(tracks: tracks, books: books),
      period: period,
      clock: _clock,
      zone: timeZone,
      shift: shift,
    );
  }

  @override
  Future<TrackStats> trackStats(int trackId) async => computeTrackStats(
    trackId: trackId,
    events: await _db.playEventsDao.eventsBetween(0, _until, trackId: trackId),
    clock: _clock,
    zone: timeZone,
  );

  @override
  Future<List<Track>> tracksByIds(List<int> ids) async {
    final found = {for (final t in await _db.tracksDao.byIds(ids, includeMissing: true)) t.id: t};
    return [for (final id in ids) ?found[id]];
  }
}

/// Mood analysis is not wired yet (ML analyzer pending): reports the analyzed share of the library and does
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
