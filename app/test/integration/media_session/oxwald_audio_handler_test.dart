import 'package:audio_service/audio_service.dart' as svc;
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/playback.dart';
import 'package:oxwald_app/integration/media_session/media_mapping.dart';
import 'package:oxwald_app/integration/media_session/oxwald_audio_handler.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_player/oxwald_player.dart';

import '../../fakes/fake_playback_facade.dart';

Track track(int id) =>
    Track(id: id, path: '/m/$id.mp3', size: 1, mtime: 0, durationMs: 100000, title: 'T$id', artist: 'A', addedAt: 0);

QueueView view({bool hidden = false}) => QueueView.of(
  QueueState(
    items: const [
      QueueItem(uid: 1, trackId: 1, origin: QueueOrigin.source),
      QueueItem(uid: 2, trackId: 2, origin: QueueOrigin.source),
    ],
    currentIndex: 0,
    hidden: hidden,
  ),
  revealed: false,
);

void main() {
  late FakePlaybackFacade facade;
  late OxwaldAudioHandler handler;
  var now = DateTime(2026, 1, 1);

  PlaybackSnapshot snap({bool playing = false, int pos = 0, bool hidden = false, Rating rating = Rating.none}) =>
      PlaybackSnapshot(
        current: track(1),
        playing: playing,
        positionMs: pos,
        durationMs: 100000,
        rating: rating,
        queue: view(hidden: hidden),
      );

  setUp(() {
    now = DateTime(2026, 1, 1);
    facade = FakePlaybackFacade(initial: snap());
    handler = OxwaldAudioHandler(facade, trackLookup: track, now: () => now);
  });

  tearDown(() async {
    await handler.close();
    await facade.dispose();
  });

  test('publishes the initial snapshot', () {
    expect(handler.mediaItem.value!.title, 'T1');
    expect(handler.queue.value.map((m) => m.title), ['T1', 'T2']);
    expect(handler.playbackState.value.processingState, svc.AudioProcessingState.ready);
    expect(handler.ratingStyle.value, svc.RatingStyle.thumbUpDown);
  });

  test('follows snapshots, dedupes unchanged state', () async {
    final first = handler.playbackState.value;
    facade.emit(snap());
    await pumpEventQueue();
    expect(identical(handler.playbackState.value, first), isTrue);
    facade.emit(snap(playing: true));
    await pumpEventQueue();
    expect(handler.playbackState.value.playing, isTrue);
    final item = handler.mediaItem.value;
    facade.emit(snap(playing: true, rating: Rating.like));
    await pumpEventQueue();
    expect(identical(handler.mediaItem.value, item), isFalse);
    expect(handler.mediaItem.value!.rating, const svc.Rating.newThumbRating(true));
  });

  test('hidden queue hides next', () async {
    facade.emit(snap(hidden: true));
    await pumpEventQueue();
    expect(handler.queue.value, hasLength(1));
  });

  test('empty snapshot clears item', () async {
    facade.emit(const PlaybackSnapshot());
    await pumpEventQueue();
    expect(handler.mediaItem.value, isNull);
    expect(handler.queue.value, isEmpty);
    await handler.customAction(MediaActions.like);
    await handler.setRating(const svc.Rating.newThumbRating(true));
    expect(facade.callsOf('rateCurrent'), isEmpty);
  });

  test('transport commands', () async {
    await handler.play();
    expect(facade.methods, ['playPause']);
    await handler.play(); // already playing
    expect(facade.methods, ['playPause']);
    await handler.pause();
    expect(facade.methods, ['playPause', 'playPause']);
    await handler.pause(); // already paused
    await handler.skipToNext();
    await handler.skipToPrevious();
    await handler.seek(const Duration(seconds: 42));
    await handler.seek(const Duration(seconds: -1));
    expect(facade.methods, ['playPause', 'playPause', 'next', 'previous', 'seekTo', 'seekTo']);
    expect(facade.callsOf('seekTo').map((c) => c.args['positionMs']), [42000, 0]);
  });

  test('stop pauses playback', () async {
    facade.emit(snap(playing: true));
    await handler.stop();
    expect(facade.methods, ['playPause']);
  });

  test('fast forward and rewind are clamped', () async {
    facade.emit(snap(pos: 95000));
    await handler.fastForward();
    expect(facade.lastOf('seekTo')!.args['positionMs'], 100000);
    facade.emit(snap(pos: 5000));
    await handler.rewind();
    expect(facade.lastOf('seekTo')!.args['positionMs'], 0);
    facade.emit(snap(pos: 5000));
    await handler.fastForward();
    expect(facade.lastOf('seekTo')!.args['positionMs'], 15000);
  });

  test('skipToQueueItem only advances to the visible next', () async {
    await handler.skipToQueueItem(0);
    expect(facade.methods, isEmpty);
    await handler.skipToQueueItem(1);
    expect(facade.methods, ['next']);
  });

  test('like / dislike toggle', () async {
    await handler.customAction(MediaActions.like);
    expect(facade.snapshot.rating, Rating.like);
    await handler.customAction(MediaActions.like);
    expect(facade.snapshot.rating, Rating.none);
    await handler.customAction(MediaActions.dislike);
    expect(facade.snapshot.rating, Rating.dislike);
    await handler.customAction('unknown');
    expect(facade.callsOf('rateCurrent'), hasLength(3));
  });

  test('session rating, repeat, shuffle, speed', () async {
    await handler.setRating(const svc.Rating.newThumbRating(false));
    expect(facade.snapshot.rating, Rating.dislike);
    await handler.setRepeatMode(svc.AudioServiceRepeatMode.all);
    expect(facade.snapshot.repeat, RepeatMode.all);
    await handler.setShuffleMode(svc.AudioServiceShuffleMode.all);
    expect(facade.snapshot.order, QueueOrder.shuffle);
    await handler.setSpeed(1.25);
    expect(facade.snapshot.speed, 1.25);
  });

  test('media buttons: next / previous are direct', () async {
    await handler.click(svc.MediaButton.next);
    await handler.click(svc.MediaButton.previous);
    expect(facade.methods, ['next', 'previous']);
  });

  test('headset hook multi-press', () {
    fakeAsync((fa) {
      final f = FakePlaybackFacade(initial: snap());
      final h = OxwaldAudioHandler(f);
      h.click();
      fa.elapse(const Duration(milliseconds: 450));
      h
        ..click()
        ..click();
      fa.elapse(const Duration(milliseconds: 450));
      h
        ..click()
        ..click()
        ..click();
      fa.flushMicrotasks();
      expect(f.methods, ['playPause', 'next', 'previous']);
      h.close();
      f.dispose();
      fa.flushMicrotasks();
    });
  });
}
