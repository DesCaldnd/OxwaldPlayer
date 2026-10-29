// drift is a dependency of oxwald_data/oxwald_infra (same pub workspace); only the test imports it directly.
// ignore_for_file: depend_on_referenced_packages
import 'dart:math';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:oxwald_app/domain/playback.dart';
import 'package:oxwald_app/integration/playback/playback_service.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_player/oxwald_player.dart';

import 'fake_audio_engine.dart';

/// A [PlaybackService] over an in-memory database, a [FakeAudioEngine] and a [FakeAudioFocus].
class Harness {
  Harness({OxwaldDatabase? database, this.ownsDb = true})
    : db = database ?? (OxwaldDatabase(NativeDatabase.memory(), clock: FakeClock(DateTime.utc(2026, 3, 2, 12)))) {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  }

  final OxwaldDatabase db;
  final bool ownsDb;
  final clock = FakeClock(DateTime.utc(2026, 3, 2, 12));
  final engine = FakeAudioEngine();
  final focus = FakeAudioFocus();
  final ticks = ManualTimers();
  final saveTimers = ManualTimers();
  final errors = <PlaybackError>[];
  final snapshots = <PlaybackSnapshot>[];

  /// Paths reported as not existing on disk.
  final missingFiles = <String>{};
  late PlaybackService service;
  var _ids = 0;

  /// Creates the service. Extra hooks are optional.
  PlaybackService start({
    BookIdResolver? bookIdOf,
    ListeningContextSource? context,
    RecommendationSource? recommendations,
    bool defaultAutosaver = false,
    SleepTimerController Function(Clock clock)? sleepTimer,
  }) {
    service = PlaybackService(
      engine: engine,
      db: db,
      focus: focus,
      clock: clock,
      random: Random(7),
      sleepTimer:
          sleepTimer?.call(clock) ?? SleepTimerController(clock: clock, fadeDuration: const Duration(seconds: 10)),
      autosaver: defaultAutosaver
          ? null
          : QueueAutosaver(QueuePersistence(db), timer: saveTimers.oneShot, periodic: saveTimers.periodic),
      bookIdOf: bookIdOf,
      listeningContext: context,
      recommendations: recommendations,
      playIdGenerator: () => 'play-${++_ids}',
      ticker: ticks.periodic,
      bookAutosave: BookAutosave(
        store: DbBookProgressStore(db),
        clock: clock,
        interval: const Duration(milliseconds: 20),
      ),
      fileExists: (path) async => !missingFiles.contains(path),
    );
    service.errors.listen(errors.add);
    service.snapshots.listen(snapshots.add);
    return service;
  }

  /// Inserts tracks `/m/<name>.mp3` and returns their ids.
  Future<List<int>> addTracks(
    List<String> names, {
    int durationMs = 200000,
    TrackKind kind = TrackKind.music,
    int? folderId,
    bool drm = false,
    double? rgTrackGain,
    double? rgAlbumGain,
    double? rgTrackPeak,
    double? rgAlbumPeak,
  }) => db.tracksDao.upsertAll([
    for (final n in names)
      Track(
        id: 0,
        path: '/m/$n.mp3',
        size: 1,
        mtime: 1,
        durationMs: durationMs,
        title: n,
        artist: 'artist $n',
        kind: kind,
        folderId: folderId,
        drmProtected: drm,
        rgTrackGain: rgTrackGain,
        rgAlbumGain: rgAlbumGain,
        rgTrackPeak: rgTrackPeak,
        rgAlbumPeak: rgAlbumPeak,
        addedAt: 1,
      ),
  ]);

  /// Lets queued async work (DB, serialized commands) finish.
  Future<void> settle() async {
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
      await service.whenIdle();
    }
  }

  /// Plays [ms] of wall and media time in 1 s steps.
  Future<void> play(int ms) async {
    var left = ms;
    while (left > 0) {
      final step = left < 1000 ? left : 1000;
      clock.advance(Duration(milliseconds: step));
      engine.advance(step);
      left -= step;
    }
    await settle();
  }

  /// Plays the current track to its end (natural completion).
  Future<void> playToEnd() async {
    final cur = engine.current!;
    await play(cur.durationMs - engine.position);
    engine.finish();
    await settle();
  }

  int? get currentTrackId => service.snapshot.current?.id;

  Future<List<PlayEvent>> events() => db.playEventsDao.eventsBetween(0, 1 << 52);

  Future<void> close() async {
    await service.dispose();
    if (ownsDb) await db.close();
  }
}
