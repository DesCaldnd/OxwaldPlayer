import 'package:audio_service/audio_service.dart' as svc;
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/playback.dart';
import 'package:oxwald_app/integration/media_session/media_mapping.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_player/oxwald_player.dart';

Track track(int id, {String title = 'Song', String artist = 'Artist', String? coverRef, String album = 'Album'}) =>
    Track(
      id: id,
      path: '/music/$id.mp3',
      size: 1,
      mtime: 0,
      durationMs: 200000,
      title: title,
      artist: artist,
      album: album,
      genre: 'Rock',
      coverRef: coverRef,
      addedAt: 0,
    );

QueueView view({required bool hidden, List<QueueOrigin> upcoming = const [QueueOrigin.source]}) {
  final items = [
    const QueueItem(uid: 1, trackId: 10, origin: QueueOrigin.source),
    for (var i = 0; i < upcoming.length; i++) QueueItem(uid: 2 + i, trackId: 20 + i, origin: upcoming[i]),
  ];
  return QueueView.of(QueueState(items: items, currentIndex: 0, hidden: hidden), revealed: false);
}

void main() {
  const strings = MediaSessionStrings();
  final now = DateTime(2026, 1, 1, 12);

  group('sleep text', () {
    test('formatSleepRemaining', () {
      expect(formatSleepRemaining(const Duration(seconds: 45)), '0:45');
      expect(formatSleepRemaining(const Duration(seconds: 5)), '0:05');
      expect(formatSleepRemaining(const Duration(seconds: -3)), '0:00');
      expect(formatSleepRemaining(const Duration(minutes: 12)), '12 мин');
      expect(formatSleepRemaining(const Duration(minutes: 11, seconds: 1)), '12 мин');
      expect(formatSleepRemaining(const Duration(minutes: 65)), '1 ч 05 мин');
    });

    test('sleepTimerText per mode', () {
      expect(sleepTimerText(null, strings), isNull);
      expect(sleepTimerText(SleepTimerState.idle, strings), isNull);
      expect(
        sleepTimerText(
          const SleepTimerState(mode: SleepAfterDuration(Duration(minutes: 30)), remaining: Duration(minutes: 30)),
          strings,
        ),
        'Сон через 30 мин',
      );
      expect(
        sleepTimerText(const SleepTimerState(mode: SleepAfterTracks(3), tracksRemaining: 3), strings),
        'Сон: ещё 3 тр.',
      );
      expect(sleepTimerText(const SleepTimerState(mode: SleepAtEndOfTrack()), strings), 'Сон: в конце трека');
    });
  });

  group('media item', () {
    test('maps track metadata', () {
      final m = mediaItemFor(track(1, coverRef: '/music/cover.jpg'), durationMs: 1000, rating: Rating.like, uid: 7);
      expect(m.id, 'queue:7');
      expect(m.title, 'Song');
      expect(m.artist, 'Artist');
      expect(m.album, 'Album');
      expect(m.genre, 'Rock');
      expect(m.duration, const Duration(seconds: 1));
      expect(m.artUri, Uri.file('/music/cover.jpg'));
      expect(m.displaySubtitle, 'Artist');
      expect(m.rating, const svc.Rating.newThumbRating(true));
      expect(m.extras, {'trackId': 1, 'uid': 7});
    });

    test('fallbacks', () {
      final m = mediaItemFor(track(2, title: '', artist: '', album: '', coverRef: 'embedded'), durationMs: 0);
      expect(m.id, 'track:2');
      expect(m.title, '2.mp3');
      expect(m.artist, isNull);
      expect(m.album, isNull);
      expect(m.duration, const Duration(milliseconds: 200000));
      expect(m.artUri, isNull);
      expect(m.displaySubtitle, isNull);
      expect(m.extras, {'trackId': 2});
    });

    test('sleep text goes into the subtitle', () {
      expect(mediaItemFor(track(1), sleepText: 'Сон через 5 мин').displaySubtitle, 'Artist · Сон через 5 мин');
      expect(mediaItemFor(track(1, artist: ''), sleepText: 'Z').displaySubtitle, 'Z');
    });

    test('current item from snapshot', () {
      expect(currentMediaItem(const PlaybackSnapshot()), isNull);
      final s = PlaybackSnapshot(
        current: track(1),
        durationMs: 5000,
        queue: view(hidden: false),
        sleepTimer: const SleepTimerState(mode: SleepAtEndOfTrack()),
      );
      final m = currentMediaItem(s)!;
      expect(m.id, 'queue:1');
      expect(m.duration, const Duration(seconds: 5));
      expect(m.displaySubtitle, 'Artist · Сон: в конце трека');
    });

    test('ratings', () {
      expect(ratingFor(Rating.dislike), const svc.Rating.newThumbRating(false));
      expect(ratingFor(Rating.none), const svc.Rating.newUnratedRating(svc.RatingStyle.thumbUpDown));
      expect(ratingFromSession(const svc.Rating.newThumbRating(true)), Rating.like);
      expect(ratingFromSession(const svc.Rating.newThumbRating(false)), Rating.dislike);
      expect(ratingFromSession(const svc.Rating.newUnratedRating(svc.RatingStyle.thumbUpDown)), Rating.none);
      expect(ratingFromSession(const svc.Rating.newHeartRating(true)), Rating.like);
      expect(ratingFromSession(const svc.Rating.newHeartRating(false)), Rating.none);
    });
  });

  group('session queue (hidden queue §6.3)', () {
    Track? lookup(int id) => track(id, title: 'T$id');

    test('empty when nothing plays', () {
      expect(sessionQueue(const PlaybackSnapshot(), trackLookup: lookup), isEmpty);
    });

    test('visible queue exposes next', () {
      final q = sessionQueue(
        PlaybackSnapshot(current: track(10), queue: view(hidden: false)),
        trackLookup: lookup,
      );
      expect(q.map((m) => m.id), ['queue:1', 'queue:2']);
      expect(q[1].title, 'T20');
    });

    test('concealed queue never exposes the next track', () {
      final q = sessionQueue(
        PlaybackSnapshot(current: track(10), queue: view(hidden: true)),
        trackLookup: lookup,
      );
      expect(q.map((m) => m.id), ['queue:1']);
    });

    test('concealed queue still shows a user-added next', () {
      final q = sessionQueue(
        PlaybackSnapshot(
          current: track(10),
          queue: view(hidden: true, upcoming: [QueueOrigin.manual]),
        ),
        trackLookup: lookup,
      );
      expect(q, hasLength(2));
    });

    test('without lookup only the current item', () {
      expect(sessionQueue(PlaybackSnapshot(current: track(10), queue: view(hidden: false))), hasLength(1));
    });
  });

  group('playback state', () {
    test('controls and compact actions', () {
      final s = PlaybackSnapshot(current: track(1), playing: true, rating: Rating.like);
      final c = controlsFor(s, strings);
      expect(c.map((e) => e.action), [
        svc.MediaAction.custom,
        svc.MediaAction.skipToPrevious,
        svc.MediaAction.pause,
        svc.MediaAction.skipToNext,
        svc.MediaAction.custom,
      ]);
      expect(c.first.customAction!.name, MediaActions.dislike);
      expect(c.first.androidIcon, MediaIcons.dislike);
      expect(c.last.customAction!.name, MediaActions.like);
      expect(c.last.androidIcon, MediaIcons.liked);
      final paused = controlsFor(PlaybackSnapshot(current: track(1), rating: Rating.dislike), strings);
      expect(paused[2].action, svc.MediaAction.play);
      expect(paused.first.androidIcon, MediaIcons.disliked);
      expect(paused.last.androidIcon, MediaIcons.like);
      expect(compactActionIndices, [1, 2, 3]);
    });

    test('maps snapshot fields', () {
      final s = PlaybackSnapshot(
        current: track(1),
        playing: true,
        positionMs: 3000,
        speed: 1.5,
        repeat: RepeatMode.one,
        order: QueueOrder.shuffle,
      );
      final ps = playbackStateFor(s, now: now);
      expect(ps.processingState, svc.AudioProcessingState.ready);
      expect(ps.playing, isTrue);
      expect(ps.updatePosition, const Duration(seconds: 3));
      expect(ps.updateTime, now);
      expect(ps.speed, 1.5);
      expect(ps.repeatMode, svc.AudioServiceRepeatMode.one);
      expect(ps.shuffleMode, svc.AudioServiceShuffleMode.all);
      expect(ps.queueIndex, 0);
      expect(ps.androidCompactActionIndices, [1, 2, 3]);
      expect(ps.systemActions, contains(svc.MediaAction.seek));
      expect(playbackStateFor(const PlaybackSnapshot(), now: now).processingState, svc.AudioProcessingState.idle);
      expect(
        playbackStateFor(PlaybackSnapshot(current: track(1), buffering: true), now: now).processingState,
        svc.AudioProcessingState.buffering,
      );
    });

    test('mode mappings', () {
      for (final m in RepeatMode.values) {
        expect(repeatModeFromSession(repeatModeFor(m)), m);
      }
      expect(repeatModeFromSession(svc.AudioServiceRepeatMode.group), RepeatMode.all);
      for (final o in QueueOrder.values) {
        expect(orderFromSession(shuffleModeFor(o)), o);
      }
      expect(orderFromSession(svc.AudioServiceShuffleMode.group), QueueOrder.shuffle);
    });

    test('change detection ignores natural position advance', () {
      final base = PlaybackSnapshot(current: track(1), playing: true, positionMs: 10000);
      final a = playbackStateFor(base, now: now);
      expect(playbackStateChanged(null, a), isTrue);
      PlaybackSnapshot at(int pos, {bool playing = true, Rating rating = Rating.none}) =>
          PlaybackSnapshot(current: track(1), playing: playing, positionMs: pos, rating: rating);
      final later = now.add(const Duration(seconds: 5));
      expect(playbackStateChanged(a, playbackStateFor(at(15000), now: later)), isFalse);
      expect(playbackStateChanged(a, playbackStateFor(at(60000), now: later)), isTrue);
      expect(playbackStateChanged(a, playbackStateFor(at(15000, playing: false), now: later)), isTrue);
      expect(playbackStateChanged(a, playbackStateFor(at(15000, rating: Rating.like), now: later)), isTrue);
      final paused = playbackStateFor(at(10000, playing: false), now: now);
      expect(playbackStateChanged(paused, playbackStateFor(at(10000, playing: false), now: later)), isFalse);
      final fewer = a.copyWith(controls: a.controls.sublist(1));
      expect(playbackStateChanged(a, fewer), isTrue);
    });

    test('media item key', () {
      expect(mediaItemKey(null), '');
      final a = mediaItemFor(track(1));
      expect(mediaItemKey(a), mediaItemKey(mediaItemFor(track(1))));
      expect(mediaItemKey(a), isNot(mediaItemKey(mediaItemFor(track(1), rating: Rating.like))));
    });
  });
}
