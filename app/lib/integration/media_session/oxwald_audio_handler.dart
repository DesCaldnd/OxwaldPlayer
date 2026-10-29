import 'dart:async';

import 'package:audio_service/audio_service.dart' as svc;
import 'package:oxwald_core/oxwald_core.dart';

import '../../domain/playback.dart';
import 'media_mapping.dart';
import 'multi_press_detector.dart';

/// MediaSession / notification / Bluetooth handler: mirrors [PlaybackFacade] snapshots into audio_service state and
/// routes session commands back to the facade.
class OxwaldAudioHandler extends svc.BaseAudioHandler with svc.QueueHandler, svc.SeekHandler {
  OxwaldAudioHandler(
    this._facade, {
    this.strings = const MediaSessionStrings(),
    this.trackLookup,
    this.artUri = defaultArtUri,
    DateTime Function()? now,
    Duration multiPressWindow = const Duration(milliseconds: 400),
    this.seekStep = const Duration(seconds: 10),
  }) : _now = now ?? DateTime.now {
    _detector = MultiPressDetector(window: multiPressWindow, onAction: _onHeadset);
    ratingStyle.add(svc.RatingStyle.thumbUpDown);
    _sub = _facade.snapshots.listen(_publish);
    _publish(_facade.snapshot);
  }

  final PlaybackFacade _facade;
  final MediaSessionStrings strings;

  /// Resolves the visible next track for the session queue; null = publish only the current one.
  final Track? Function(int trackId)? trackLookup;
  final Uri? Function(Track) artUri;

  /// Fast-forward / rewind step (session and Bluetooth buttons).
  final Duration seekStep;

  final DateTime Function() _now;
  late final MultiPressDetector _detector;
  late final StreamSubscription<PlaybackSnapshot> _sub;
  String _lastItemKey = '';
  String _lastQueueKey = '';

  PlaybackSnapshot get _s => _facade.snapshot;

  void _publish(PlaybackSnapshot s) {
    final ps = playbackStateFor(s, now: _now(), strings: strings);
    if (playbackStateChanged(playbackState.value, ps)) playbackState.add(ps);

    final item = currentMediaItem(s, strings: strings, artUri: artUri);
    final itemKey = mediaItemKey(item);
    if (itemKey != _lastItemKey) {
      _lastItemKey = itemKey;
      mediaItem.add(item);
    }

    final q = sessionQueue(s, trackLookup: trackLookup, strings: strings, artUri: artUri);
    final queueKey = q.map(mediaItemKey).join('\n');
    if (queueKey != _lastQueueKey) {
      _lastQueueKey = queueKey;
      queue.add(q);
    }
  }

  void _onHeadset(HeadsetAction a) {
    unawaited(switch (a) {
      HeadsetAction.playPause => _facade.playPause(),
      HeadsetAction.next => _facade.next(),
      HeadsetAction.previous => _facade.previous(),
    });
  }

  @override
  Future<void> play() async {
    if (!_s.playing) await _facade.playPause();
  }

  @override
  Future<void> pause() async {
    if (_s.playing) await _facade.playPause();
  }

  @override
  Future<void> stop() async {
    await pause();
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) => _facade.seekTo(position.inMilliseconds < 0 ? 0 : position.inMilliseconds);

  @override
  Future<void> fastForward() => _seekBy(seekStep);

  @override
  Future<void> rewind() => _seekBy(-seekStep);

  Future<void> _seekBy(Duration d) {
    final s = _s;
    var target = s.positionMs + d.inMilliseconds;
    if (s.durationMs > 0 && target > s.durationMs) target = s.durationMs;
    return seek(Duration(milliseconds: target));
  }

  @override
  Future<void> skipToNext() => _facade.next();

  @override
  Future<void> skipToPrevious() => _facade.previous();

  @override
  Future<void> skipToQueueItem(int index) async {
    // The session queue is [current, visible next?]; only the next one is selectable.
    if (index == 1 && queue.value.length > 1) await _facade.next();
  }

  /// Media buttons: headset hook / play-pause counts presses (1 = play/pause, 2 = next, 3 = previous, §5.1).
  @override
  Future<void> click([svc.MediaButton button = svc.MediaButton.media]) async {
    switch (button) {
      case svc.MediaButton.media:
        _detector.press();
      case svc.MediaButton.next:
        await _facade.next();
      case svc.MediaButton.previous:
        await _facade.previous();
    }
  }

  @override
  Future<dynamic> customAction(String name, [Map<String, dynamic>? extras]) async {
    switch (name) {
      case MediaActions.like:
        await _rate(Rating.like);
      case MediaActions.dislike:
        await _rate(Rating.dislike);
    }
  }

  Future<void> _rate(Rating pressed) async {
    if (_s.current == null) return;
    await _facade.rateCurrent(_s.rating.toggle(pressed));
  }

  @override
  Future<void> setRating(svc.Rating rating, [Map<String, dynamic>? extras]) async {
    if (_s.current == null) return;
    await _facade.rateCurrent(ratingFromSession(rating));
  }

  @override
  Future<void> setRepeatMode(svc.AudioServiceRepeatMode repeatMode) =>
      _facade.setRepeat(repeatModeFromSession(repeatMode));

  @override
  Future<void> setShuffleMode(svc.AudioServiceShuffleMode shuffleMode) =>
      _facade.setOrder(orderFromSession(shuffleMode));

  @override
  Future<void> setSpeed(double speed) => _facade.setSpeed(speed);

  /// Stops listening to the facade.
  Future<void> close() async {
    _detector.dispose();
    await _sub.cancel();
  }
}
