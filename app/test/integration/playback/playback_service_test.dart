// drift is a dependency of oxwald_data (same pub workspace); only the test imports it directly.
// ignore_for_file: depend_on_referenced_packages
import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/playback.dart' show SourceHint;
import 'package:oxwald_app/integration/audio_engine.dart';
import 'package:oxwald_app/integration/playback/playback_service.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_platform/oxwald_platform.dart';
import 'package:oxwald_player/oxwald_player.dart';

import 'harness.dart';

const _ctx = ListeningContext(
  dayPart: DayPart.day,
  hour: 12,
  dayType: DayType.workday,
  season: Season.spring,
  dayOfYear: 61,
);

void main() {
  late Harness h;
  late List<int> ids;

  Future<void> setUpWith({
    int count = 3,
    BookIdResolver? bookIdOf,
    ListeningContextSource? context,
    RecommendationSource? recommendations,
    SleepTimerController Function(Clock clock)? sleepTimer,
    bool defaultAutosaver = false,
  }) async {
    h = Harness();
    h.start(
      bookIdOf: bookIdOf,
      context: context,
      recommendations: recommendations,
      sleepTimer: sleepTimer,
      defaultAutosaver: defaultAutosaver,
    );
    ids = await h.addTracks([for (var i = 0; i < count; i++) 't$i']);
  }

  tearDown(() => h.close());

  int uidOf(int trackId) => h.service.queue.state.active.firstWhere((i) => i.trackId == trackId).uid;

  group('queue → engine', () {
    test('playTracks loads the start item, plays, requests focus and preloads the next', () async {
      await setUpWith();
      await h.service.playTracks(ids, startIndex: 1, source: PlaySource.album, label: 'Album');
      await h.settle();

      final s = h.service.snapshot;
      expect(s.current!.id, ids[1]);
      expect(s.playing, isTrue);
      expect(s.durationMs, 200000);
      expect(s.queue!.current!.trackId, ids[1]);
      expect(h.engine.current!.path, '/m/t1.mp3');
      expect(h.engine.playing, isTrue);
      expect(h.engine.next!.uid, uidOf(ids[2]));
      expect(h.focus.requests, 1);
      expect(h.focus.playingReports.last, isTrue);
      expect(h.service.queue.state.seeds, [ids[1]]);
      expect(h.snapshots, isNotEmpty);
    });

    test('unknown ids are skipped and the start index follows the remaining tracks', () async {
      await setUpWith();
      await h.service.playTracks([999, ids[0], 998, ids[2]], startIndex: 3);
      await h.settle();
      expect(h.service.queue.state.items.map((i) => i.trackId), [ids[0], ids[2]]);
      expect(h.currentTrackId, ids[2]);
    });

    test('empty list stops the engine', () async {
      await setUpWith();
      await h.service.playTracks([]);
      await h.settle();
      expect(h.service.snapshot.current, isNull);
      expect(h.engine.calls, contains('stop'));
    });

    test('external pause and resume are idempotent and preserve the loaded media', () async {
      await setUpWith();
      expect(await h.service.setExternalPlayback(true), isFalse);
      await h.service.playTracks(ids);
      await h.service.seekTo(5000);
      expect(await h.service.setExternalPlayback(false), isTrue);
      expect(await h.service.setExternalPlayback(false), isTrue);
      expect(h.engine.playing, isFalse);
      expect(await h.service.setExternalPlayback(true), isTrue);
      expect(await h.service.setExternalPlayback(true), isTrue);
      expect(h.engine.playing, isTrue);
      expect(h.currentTrackId, ids.first);
      expect(h.engine.position, 5000);
      expect(h.engine.calls.where((entry) => entry.startsWith('load')), hasLength(1));
    });

    test('gapless completion chain keeps engine and queue in sync, then ends', () async {
      await setUpWith();
      await h.service.playTracks(ids);
      await h.settle();
      await h.playToEnd();
      expect(h.currentTrackId, ids[1]);
      expect(h.engine.calls.where((c) => c.startsWith('load')), hasLength(1), reason: 'gapless, no reload');
      expect(h.engine.next!.uid, uidOf(ids[2]));
      await h.playToEnd();
      expect(h.currentTrackId, ids[2]);
      expect(h.engine.next, isNull);

      await h.playToEnd();
      final s = h.service.snapshot;
      expect(s.playing, isFalse);
      expect(s.current!.id, ids[2], reason: 'last track stays shown');
      expect(h.service.queue.state.status, QueueStatus.ended);
      expect(h.focus.abandons, 1);
      final ev = await h.events();
      expect(ev.map((e) => e.endReason), everyElement(EndReason.completed));
      expect(ev.map((e) => e.trackId), ids);
      expect(ev.every((e) => e.counted), isTrue);

      // Play after the end restarts from the first item.
      await h.service.playPause();
      await h.settle();
      expect(h.currentTrackId, ids[0]);
      expect(h.service.snapshot.playing, isTrue);
    });

    test('playNext / addToEnd update the preload; adding to an empty player loads paused', () async {
      await setUpWith(count: 4);
      await h.service.addToEnd([ids[0]]);
      await h.settle();
      expect(h.currentTrackId, ids[0]);
      expect(h.service.snapshot.playing, isFalse);
      expect(h.engine.current, isNotNull);

      await h.service.addToEnd([ids[1]]);
      await h.settle();
      expect(h.engine.next!.uid, uidOf(ids[1]));

      await h.service.playTracks([ids[0], ids[1]]);
      await h.service.playNext([ids[2], ids[3]]);
      await h.settle();
      expect(h.engine.next!.uid, uidOf(ids[2]));
    });

    test('jumpTo plays the item and ends the play as selectedOther', () async {
      await setUpWith();
      await h.service.playTracks(ids);
      await h.play(5000);
      await h.service.jumpTo(uidOf(ids[2]));
      await h.service.jumpTo(12345);
      await h.settle();
      expect(h.currentTrackId, ids[2]);
      expect((await h.events()).single.endReason, EndReason.selectedOther);
    });

    test('direct queue edits from the UI resync the preload and follow the current item', () async {
      await setUpWith(count: 4);
      await h.service.playTracks(ids);
      await h.settle();
      h.service.queue.remove(uidOf(ids[1]));
      await h.settle();
      expect(h.engine.next!.uid, uidOf(ids[2]));
      h.service.queue.jumpTo(uidOf(ids[3]));
      await h.settle();
      expect(h.currentTrackId, ids[3]);
      expect(h.engine.current!.uid, uidOf(ids[3]));
    });

    test('seek clamps and is reported; buffering and ticker positions reach the snapshot', () async {
      await setUpWith();
      await h.service.playTracks(ids);
      await h.settle();
      await h.service.seekTo(500000);
      expect(h.engine.position, 200000);
      await h.service.seekTo(-5);
      expect(h.service.snapshot.positionMs, 0);

      h.engine.setStatus(EngineStatus.buffering);
      expect(h.service.snapshot.buffering, isTrue);
      h.engine.setStatus(EngineStatus.ready);
      expect(h.service.snapshot.buffering, isFalse);

      h.engine.position = 4200;
      h.clock.advance(const Duration(seconds: 1));
      h.ticks.fire();
      expect(h.service.snapshot.positionMs, 4200);
    });

    test('position-only snapshots are throttled to ~4 Hz', () async {
      await setUpWith();
      await h.service.playTracks(ids);
      await h.settle();
      h.clock.advance(const Duration(seconds: 1));
      h.engine.advance(1);
      final before = h.snapshots.length;
      for (var i = 0; i < 10; i++) {
        h.clock.advance(const Duration(milliseconds: 50));
        h.engine.advance(50);
      }
      await h.settle();
      expect(h.snapshots.length - before, inInclusiveRange(1, 3));
    });
  });

  group('repeat and order', () {
    test('repeat-one preloads the same item and replays it', () async {
      await setUpWith(count: 2);
      await h.service.playTracks(ids);
      await h.service.setRepeat(RepeatMode.one);
      await h.settle();
      expect(h.engine.next!.uid, uidOf(ids[0]));
      await h.playToEnd();
      expect(h.currentTrackId, ids[0]);
      expect(h.service.snapshot.playing, isTrue);
      expect(h.service.snapshot.repeat, RepeatMode.one);
      await h.playToEnd();
      expect((await h.events()).map((e) => e.trackId), [ids[0], ids[0]]);
    });

    test('repeat-all (sequential) wraps gaplessly to the first item', () async {
      await setUpWith(count: 2);
      await h.service.playTracks(ids, startIndex: 1);
      await h.service.setRepeat(RepeatMode.all);
      await h.settle();
      expect(h.engine.next!.uid, uidOf(ids[0]));
      await h.playToEnd();
      expect(h.currentTrackId, ids[0]);
      expect(h.service.snapshot.playing, isTrue);
      expect(h.engine.calls.where((c) => c.startsWith('load')), hasLength(1));
    });

    test('repeat-all in shuffle reloads after a new permutation', () async {
      await setUpWith(count: 3);
      await h.service.playTracks(ids);
      await h.service.setOrder(QueueOrder.shuffle);
      await h.service.setRepeat(RepeatMode.all);
      await h.settle();
      expect(h.service.snapshot.order, QueueOrder.shuffle);
      await h.playToEnd();
      await h.playToEnd();
      expect(h.engine.next, isNull);
      await h.playToEnd();
      expect(h.service.snapshot.playing, isTrue);
      expect(h.service.queue.state.currentIndex, 0);
      expect(h.engine.calls.where((c) => c.startsWith('load')), hasLength(2));
    });

    test('shuffle on/off via the facade keeps the current track and re-preloads', () async {
      await setUpWith(count: 6);
      await h.service.playTracks(ids, startIndex: 2);
      await h.service.setOrder(QueueOrder.shuffle);
      await h.settle();
      final st = h.service.queue.state;
      expect(h.currentTrackId, ids[2]);
      expect(st.currentIndex, 0);
      expect(h.engine.next!.uid, st.upcoming.first.uid);

      await h.service.reshuffle();
      await h.settle();
      expect(h.engine.next!.uid, h.service.queue.state.upcoming.first.uid);

      await h.service.setOrder(QueueOrder.sequential);
      await h.settle();
      expect(h.service.snapshot.order, QueueOrder.sequential);
      expect(h.currentTrackId, ids[2]);
      expect(h.engine.next!.uid, uidOf(ids[3]));
      expect(h.engine.calls.where((c) => c.startsWith('load')), hasLength(1));
    });

    test('next at the end with repeat off stops; next while paused stays paused', () async {
      await setUpWith(count: 2);
      await h.service.playTracks(ids);
      await h.settle();
      await h.service.next();
      await h.service.playPause();
      await h.settle();
      expect(h.currentTrackId, ids[1]);
      expect(h.service.snapshot.playing, isFalse);
      await h.service.next();
      await h.settle();
      expect(h.service.queue.state.status, QueueStatus.ended);
      expect(h.engine.calls.last, 'stop');
    });
  });

  group('previous', () {
    test('beyond 3 s restarts the track, otherwise goes to the previous item', () async {
      await setUpWith();
      await h.service.playTracks(ids, startIndex: 1);
      await h.play(5000);
      await h.service.previous();
      expect(h.currentTrackId, ids[1]);
      expect(h.engine.position, 0);
      await h.play(2000);
      await h.service.previous();
      await h.settle();
      expect(h.currentTrackId, ids[0]);
      expect(h.service.snapshot.playing, isTrue);
      final ev = await h.events();
      expect(ev.single.endReason, EndReason.prev);
      expect(ev.single.playedMs, 7000);

      // First item: restart even within 3 s.
      await h.play(1000);
      await h.service.previous();
      expect(h.currentTrackId, ids[0]);
      expect(h.engine.position, 0);
    });
  });

  group('rating', () {
    test('like is stored; dislike while playing rates and skips', () async {
      await setUpWith();
      await h.service.playTracks(ids);
      await h.settle();
      await h.service.rateCurrent(Rating.like);
      expect(h.service.snapshot.rating, Rating.like);
      expect(await h.db.statsDao.rating(ids[0]), Rating.like);
      expect(h.currentTrackId, ids[0]);

      await h.play(3000);
      await h.service.rateCurrent(Rating.dislike);
      await h.settle();
      expect(await h.db.statsDao.rating(ids[0]), Rating.dislike);
      expect(h.currentTrackId, ids[1]);
      expect(h.service.snapshot.rating, Rating.none);
      final ev = (await h.events()).single;
      expect(ev.endReason, EndReason.next);
      expect(ev.quickSkip, isTrue);

      // Paused: dislike does not skip.
      await h.service.playPause();
      await h.service.rateCurrent(Rating.dislike);
      expect(h.currentTrackId, ids[1]);
    });

    test('rating with nothing loaded is a no-op', () async {
      await setUpWith();
      await h.service.rateCurrent(Rating.like);
      expect(h.service.snapshot.rating, Rating.none);
    });
  });

  group('sleep timer', () {
    test('"after 3 tracks" fades the third track out and pauses at its end', () async {
      await setUpWith(count: 5);
      await h.service.playTracks(ids);
      await h.settle();
      h.service.sleepTimer.start(const SleepAfterTracks(3));
      await h.settle();
      expect(h.service.snapshot.sleepTimer!.tracksRemaining, 3);

      await h.playToEnd();
      await h.playToEnd();
      expect(h.currentTrackId, ids[2]);
      expect(h.engine.next, isNull, reason: 'no preload: the timer stops after this track');
      await h.play(190000);
      expect(h.engine.volume, 1.0);
      await h.play(5000);
      expect(h.engine.volume, closeTo(0.5, 0.01));
      expect(h.service.snapshot.sleepTimer!.fading, isTrue);

      await h.playToEnd();
      final s = h.service.snapshot;
      expect(s.playing, isFalse);
      expect(h.engine.playing, isFalse);
      expect(s.current!.id, ids[3], reason: 'next track loaded, paused');
      expect(h.engine.volume, 1.0);
      expect(s.sleepTimer!.active, isFalse);
      expect((await h.events()).map((e) => e.endReason), everyElement(EndReason.completed));
      expect(h.focus.playingReports.last, isFalse);
    });

    test('duration mode pauses with EndReason.timer', () async {
      late SleepTimerController timer;
      await setUpWith(
        sleepTimer: (clock) => timer = SleepTimerController(
          clock: clock,
          fadeDuration: Duration.zero,
          tickInterval: const Duration(milliseconds: 5),
        ),
      );
      addTearDown(timer.dispose);
      await h.service.playTracks(ids);
      await h.play(40000);
      timer.startMinutes(5);
      expect(h.service.snapshot.sleepTimer!.active, isTrue);
      h.clock.advance(const Duration(minutes: 6));
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await h.settle();
      expect(h.service.snapshot.playing, isFalse);
      expect((await h.events()).single.endReason, EndReason.timer);

      // Resuming starts a new play of the same track.
      await h.service.playPause();
      await h.play(1000);
      expect(h.service.snapshot.playing, isTrue);
      expect(h.currentTrackId, ids[0]);
    });

    test('sleep fade multiplies with the duck level', () async {
      await setUpWith();
      await h.service.playTracks(ids);
      await h.settle();
      h.service.sleepTimer.start(const SleepAtEndOfTrack());
      h.focus.send(AudioFocusEventType.duck, level: 0.5);
      await h.settle();
      expect(h.engine.volume, 0.5);
      await h.play(195000);
      expect(h.engine.volume, closeTo(0.25, 0.01));
      h.focus.send(AudioFocusEventType.unduck);
      await h.settle();
      expect(h.engine.volume, closeTo(0.5, 0.01));
    });
  });

  group('audio focus', () {
    test('transient loss pauses and resume restarts; duck/unduck change volume', () async {
      await setUpWith();
      await h.service.playTracks(ids);
      await h.settle();
      h.focus.send(AudioFocusEventType.pause, reason: AudioFocusReason.focusLossTransient);
      await h.settle();
      expect(h.service.snapshot.playing, isFalse);
      expect(h.focus.playingReports.last, isFalse);
      h.focus.send(AudioFocusEventType.resume, reason: AudioFocusReason.focusGain);
      await h.settle();
      expect(h.service.snapshot.playing, isTrue);
      expect(h.engine.playing, isTrue);

      h.focus.send(AudioFocusEventType.duck, level: 0.2);
      await h.settle();
      expect(h.engine.volume, 0.2);
      h.focus.send(AudioFocusEventType.unduck);
      await h.settle();
      expect(h.engine.volume, 1.0);
    });

    test('a call pauses and resumes afterwards; a user pause is not undone by resume', () async {
      await setUpWith();
      await h.service.playTracks(ids);
      await h.settle();
      h.focus.send(AudioFocusEventType.pause, reason: AudioFocusReason.call);
      await h.settle();
      expect(h.service.snapshot.playing, isFalse);
      h.focus.send(AudioFocusEventType.resume, reason: AudioFocusReason.callEnded);
      await h.settle();
      expect(h.service.snapshot.playing, isTrue);

      await h.service.playPause();
      h.focus.send(AudioFocusEventType.resume);
      await h.settle();
      expect(h.service.snapshot.playing, isFalse);
    });

    test('noisy (headphones unplugged) pauses for good', () async {
      await setUpWith();
      await h.service.playTracks(ids);
      await h.settle();
      h.focus.send(AudioFocusEventType.noisy, reason: AudioFocusReason.becomingNoisy);
      await h.settle();
      expect(h.service.snapshot.playing, isFalse);
      h.focus.send(AudioFocusEventType.resume);
      await h.settle();
      expect(h.service.snapshot.playing, isFalse);
    });

    test('delayed focus waits for the resume event', () async {
      await setUpWith();
      h.focus.result = AudioFocusRequestResult.delayed;
      await h.service.playTracks(ids);
      await h.settle();
      expect(h.service.snapshot.playing, isFalse);
      h.focus.send(AudioFocusEventType.resume);
      await h.settle();
      expect(h.service.snapshot.playing, isTrue);
    });
  });

  group('play events', () {
    test('skip at 10 s is a quick skip and not counted; 40 s is counted (§14.3)', () async {
      await setUpWith(context: () async => _ctx);
      await h.service.playTracks(ids, source: PlaySource.playlist);
      await h.play(10000);
      await h.service.next();
      await h.play(40000);
      await h.service.next();
      await h.settle();
      final ev = await h.events();
      expect(ev, hasLength(2));
      expect(ev[0].trackId, ids[0]);
      expect(ev[0].playedMs, 10000);
      expect(ev[0].counted, isFalse);
      expect(ev[0].quickSkip, isTrue);
      expect(ev[0].source, PlaySource.playlist);
      expect(ev[0].context, _ctx);
      expect(ev[1].playedMs, 40000);
      expect(ev[1].counted, isTrue);
      expect(ev[1].quickSkip, isFalse);
      expect(ev[1].exitPositionMs, 40000);
    });

    test('pauses and seeks are not counted as listened time', () async {
      await setUpWith();
      await h.service.playTracks(ids);
      await h.play(5000);
      await h.service.playPause();
      h.clock.advance(const Duration(minutes: 5));
      await h.service.playPause();
      await h.service.seekTo(100000);
      await h.play(5000);
      await h.service.next();
      await h.settle();
      expect((await h.events()).single.playedMs, 10000);
    });

    test('context is attached when it resolves late, and dropped when it fails', () async {
      final late = Completer<ListeningContext?>();
      var calls = 0;
      await setUpWith(
        context: () {
          calls++;
          if (calls == 1) return late.future;
          throw StateError('no context');
        },
      );
      await h.service.playTracks(ids);
      await h.play(1000);
      await h.service.next();
      await h.settle();
      expect(await h.events(), isEmpty, reason: 'waiting for the context');
      late.complete(_ctx);
      await h.play(1000);
      await h.service.next();
      await h.settle();
      final ev = await h.events();
      expect(ev, hasLength(2));
      expect(ev[0].context, _ctx);
      expect(ev[1].context, isNull);
    });

    test('dispose closes the current play as stopped', () async {
      await setUpWith();
      await h.service.playTracks(ids);
      await h.play(40000);
      await h.service.dispose();
      final ev = (await h.events()).single;
      expect(ev.endReason, EndReason.stopped);
      expect(ev.counted, isTrue);
    });
  });

  group('persistence', () {
    test('restore after restart loads the queue and position paused (file DB)', () async {
      final dir = Directory.systemTemp.createTempSync('oxwald_playback');
      final file = File('${dir.path}/db.sqlite');

      final h1 = Harness(database: OxwaldDatabase(NativeDatabase(file)));
      h1.start(defaultAutosaver: true);
      final ids1 = await h1.addTracks(['a', 'b', 'c']);
      await h1.service.playTracks(ids1, startIndex: 1, label: 'L');
      await h1.service.setRepeat(RepeatMode.all);
      await h1.play(30000);
      await h1.service.playPause();
      await h1.close();

      h = Harness(database: OxwaldDatabase(NativeDatabase(file)));
      h.start();
      await h.service.restore();
      await h.settle();
      final s = h.service.snapshot;
      expect(s.current!.id, ids1[1]);
      expect(s.positionMs, 30000);
      expect(s.playing, isFalse);
      expect(s.repeat, RepeatMode.all);
      expect(h.engine.position, 30000);
      expect(h.engine.playing, isFalse);
      expect(h.focus.requests, 0);
      expect(h.service.queue.state.sourceLabel, 'L');

      await h.service.playPause();
      await h.play(1000);
      expect(h.engine.position, 31000);
      expect(h.service.snapshot.playing, isTrue);
      await h.close();
      dir.deleteSync(recursive: true);
      h = Harness()..start();
    });

    test('restore with nothing saved does nothing; flush writes the queue', () async {
      await setUpWith();
      await h.service.restore();
      expect(h.service.snapshot.current, isNull);
      await h.service.playTracks(ids);
      await h.play(2000);
      await h.service.flush();
      final saved = await QueuePersistence(h.db).load();
      expect(saved!.state.current!.trackId, ids[0]);
    });
  });

  group('speed', () {
    test('music shares one speed, every book has its own', () async {
      h = Harness();
      h.start();
      final folder = await h.db.foldersDao.ensurePath('/books/one');
      final bookId = await h.db.booksDao.insertBook(
        Book(id: 0, title: 'One', folderId: folder, totalMs: 400000, updatedAt: 1),
      );
      final music = await h.addTracks(['m1', 'm2']);
      final book = await h.addTracks(['b1', 'b2'], kind: TrackKind.book, folderId: folder);

      await h.service.playTracks(music);
      await h.settle();
      await h.service.setSpeed(1.5);
      expect(h.engine.speed, 1.5);
      expect(h.service.snapshot.speed, 1.5);

      await h.service.playTracks(book);
      await h.settle();
      expect(h.engine.speed, 1.0);
      await h.service.setSpeed(2.0);
      expect((await h.db.booksDao.bookById(bookId))!.speed, 2.0);
      await h.service.setKeepPitch(false);
      expect(h.engine.keepPitch, isFalse);
      expect(h.service.snapshot.keepPitch, isFalse);

      // Gapless chapter → chapter keeps the book speed.
      await h.playToEnd();
      expect(h.currentTrackId, book[1]);
      expect(h.engine.speed, 2.0);

      await h.service.playTracks([music[1]]);
      await h.settle();
      expect(h.engine.speed, 1.5);
      expect(await h.db.settingsDao.getDouble(DbSpeedStore.musicSpeedKey), 1.5);

      await h.service.playTracks([book[0]]);
      await h.settle();
      expect(h.engine.speed, 2.0);
      expect(h.engine.keepPitch, isFalse);
    });

    test('a book track without a known book uses the music speed; custom resolver is used', () async {
      final asked = <int>[];
      await setUpWith(
        bookIdOf: (t) async {
          asked.add(t.id);
          return null;
        },
      );
      final loose = await h.addTracks(['x'], kind: TrackKind.book);
      await h.service.playTracks(ids);
      await h.service.setSpeed(1.25);
      await h.service.playTracks(loose);
      await h.settle();
      expect(asked, loose);
      expect(h.engine.speed, 1.25);
    });
  });

  group('errors', () {
    test('a file that fails to load is skipped and reported once', () async {
      await setUpWith();
      h.engine.throwOnLoad.add('/m/t1.mp3');
      await h.service.playTracks(ids, startIndex: 1);
      await h.settle();
      expect(h.currentTrackId, ids[2]);
      expect(h.service.snapshot.playing, isTrue);
      expect(h.errors.single.trackId, ids[1]);

      await h.service.setRepeat(RepeatMode.all);
      await h.service.jumpTo(uidOf(ids[1]));
      await h.settle();
      expect(h.currentTrackId, ids[2]);
      expect(h.errors, hasLength(1));
    });

    test('DRM tracks are skipped without loading; a broken queue stops instead of looping', () async {
      await setUpWith(count: 1);
      final drm = await h.addTracks(['d1', 'd2'], drm: true);
      await h.service.setRepeat(RepeatMode.all);
      await h.service.playTracks(drm);
      await h.settle();
      expect(h.engine.calls.where((c) => c.startsWith('load')), isEmpty);
      expect(h.errors.map((e) => e.trackId), drm);
      expect(h.service.snapshot.playing, isFalse);

      // A DRM track is never preloaded.
      await h.service.playTracks([ids[0], drm[0]]);
      await h.settle();
      expect(h.engine.next, isNull);
    });

    test('a broken last track with repeat off ends the queue', () async {
      await setUpWith();
      h.engine.throwOnLoad.add('/m/t2.mp3');
      await h.service.playTracks(ids, startIndex: 2);
      await h.settle();
      expect(h.service.queue.state.status, QueueStatus.ended);
      expect(h.service.snapshot.playing, isFalse);
      expect(h.errors.single.trackId, ids[2]);
    });

    test('a decoder error while playing skips to the next track', () async {
      await setUpWith();
      await h.service.playTracks(ids);
      await h.play(1000);
      h.engine.failCurrent();
      await h.settle();
      expect(h.currentTrackId, ids[1]);
      expect(h.service.snapshot.playing, isTrue);
      expect(h.errors.single.trackId, ids[0]);
      expect((await h.events()).single.endReason, EndReason.stopped);
    });

    test('a track deleted from the library is skipped', () async {
      await setUpWith();
      await h.service.playTracks([ids[0]]);
      await h.settle();
      h.service.queue.addToEnd([const QueueTrack(4242)]);
      h.service.queue.addToEnd([QueueTrack(ids[1])]);
      await h.service.next();
      await h.settle();
      expect(h.currentTrackId, ids[1]);
      expect(h.errors.single.trackId, 4242);
    });
  });

  group('recommendations', () {
    test('needMore asks the generator and appends the result', () async {
      final requests = <RecommendationRequest>[];
      await setUpWith(
        count: 6,
        recommendations: (r) async {
          requests.add(r);
          return requests.length == 1 ? [ids[2], ids[3]] : <int>[];
        },
      );
      await h.service.playTracks([ids[0], ids[1]]);
      await h.service.setSourceMode(QueueSourceMode.recommendations);
      await h.settle();
      expect(requests.first.seeds, [ids[0]]);
      expect(requests.first.excludeIds, [ids[0]]);
      expect(requests.first.count, 20);
      expect(requests.first.toString(), contains('count: 20'));
      final items = h.service.queue.state.items;
      expect(items.where((i) => i.isRecommendation).map((i) => i.trackId), [ids[2], ids[3]]);
      expect(h.service.snapshot.source, QueueSourceMode.recommendations);

      // Recommendation items are tracked with the recommendations source.
      await h.service.next();
      await h.service.next();
      await h.play(1000);
      await h.service.next();
      await h.settle();
      expect((await h.events()).last.source, PlaySource.recommendations);
    });

    test('at the end of the queue playback resumes when recommendations arrive', () async {
      final pending = Completer<List<int>>();
      await setUpWith(count: 4, recommendations: (_) => pending.future);
      await h.service.playTracks([ids[0]]);
      await h.service.setSourceMode(QueueSourceMode.recommendations);
      await h.settle();
      await h.playToEnd();
      expect(h.service.queue.state.status, QueueStatus.awaitingMore);
      expect(h.service.snapshot.playing, isFalse);
      await h.service.next();
      await h.service.playPause();
      pending.complete([ids[1], ids[2]]);
      await h.settle();
      expect(h.currentTrackId, ids[1]);
      expect(h.service.snapshot.playing, isTrue);
      expect(h.engine.next!.uid, uidOf(ids[2]));
    });

    test('generator failures are reported; turning the source off ignores late results', () async {
      final pending = Completer<List<int>>();
      var n = 0;
      await setUpWith(
        recommendations: (_) {
          n++;
          if (n == 1) throw StateError('model missing');
          return pending.future;
        },
      );
      await h.service.playTracks([ids[0]]);
      await h.service.setSourceMode(QueueSourceMode.recommendations);
      await h.settle();
      expect(h.errors.single.message, contains('model missing'));
      expect(h.errors.single.toString(), contains('model missing'));

      await h.service.setSourceMode(QueueSourceMode.normal);
      await h.service.setSourceMode(QueueSourceMode.recommendations);
      await h.service.setSourceMode(QueueSourceMode.normal);
      pending.complete([ids[1]]);
      await h.settle();
      expect(h.service.queue.state.items, hasLength(1));
    });
  });

  group('external recommendation hooks', () {
    test('sourceHintOf feeds PlaybackSnapshot.sourceHint of the current item', () async {
      await setUpWith();
      h.service.sourceHintOf = (uid) => uid == h.service.queue.state.items.last.uid ? SourceHint.longNotHeard : null;
      await h.service.playTracks(ids);
      await h.settle();
      expect(h.service.snapshot.sourceHint, isNull);
      await h.service.jumpTo(h.service.queue.state.items.last.uid);
      await h.settle();
      expect(h.service.snapshot.sourceHint, SourceHint.longNotHeard);
    });

    test('onPlayRecorded gets the stored event and the uid it was played from (also with a late context)', () async {
      await setUpWith(context: () async => _ctx);
      final seen = <(PlayEvent, int?)>[];
      h.service.onPlayRecorded = (e, uid) => seen.add((e, uid));
      await h.service.playTracks(ids);
      await h.settle();
      final firstUid = h.service.queue.state.current!.uid;
      await h.play(5000);
      await h.service.next();
      await h.settle();
      expect(seen, hasLength(1));
      expect(seen.single.$2, firstUid);
      expect(seen.single.$1.trackId, ids[0]);
      expect(seen.single.$1.context, _ctx);
      expect((await h.events()).single.id, seen.single.$1.id);
    });

    test(
      'onPlayRecorded without a context source is called synchronously after the sink; failures are reported',
      () async {
        await setUpWith();
        var calls = 0;
        h.service.onPlayRecorded = (e, uid) {
          calls++;
          throw StateError('listener broke');
        };
        await h.service.playTracks(ids);
        await h.settle();
        await h.play(2000);
        await h.service.next();
        await h.settle();
        expect(calls, 1);
        expect(h.errors.single.message, contains('listener broke'));
      },
    );

    test('with externalRecommendations playback resumes when items are appended while waiting for more', () async {
      await setUpWith(count: 4);
      h.service.externalRecommendations = true;
      await h.service.playTracks([ids[0]]);
      await h.service.setSourceMode(QueueSourceMode.recommendations);
      await h.settle();
      await h.playToEnd();
      expect(h.service.queue.state.status, QueueStatus.awaitingMore);
      expect(h.service.snapshot.playing, isFalse);

      h.service.queue.appendRecommendations([QueueTrack(ids[1]), QueueTrack(ids[2])]);
      await h.settle();
      expect(h.currentTrackId, ids[1]);
      expect(h.service.snapshot.playing, isTrue);
      expect(h.engine.next!.uid, uidOf(ids[2]));
    });

    test('without externalRecommendations appended items do not resume playback by themselves', () async {
      await setUpWith(count: 4);
      await h.service.playTracks([ids[0]]);
      await h.service.setSourceMode(QueueSourceMode.recommendations);
      await h.settle();
      await h.playToEnd();
      h.service.queue.appendRecommendations([QueueTrack(ids[1])]);
      await h.settle();
      expect(h.currentTrackId, ids[0]);
    });
  });

  test('default autosaver and ticker wiring work with real timers', () async {
    await setUpWith(defaultAutosaver: true);
    await h.service.playTracks(ids);
    await h.settle();
    expect(h.ticks.active, 1);
    await h.service.playPause();
    expect(h.ticks.active, 0);
  });
}
