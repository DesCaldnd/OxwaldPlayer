import 'dart:async';

import 'package:oxwald_app/domain/playback.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_player/oxwald_player.dart';

/// One recorded call on [FakePlaybackFacade].
class PlaybackCall {
  const PlaybackCall(this.method, [this.args = const {}]);

  /// Method name, e.g. `playTracks`.
  final String method;

  /// Named arguments as passed.
  final Map<String, Object?> args;

  @override
  String toString() => 'PlaybackCall($method, $args)';
}

/// [PlaybackFacade] that records every command in [calls] and keeps a
/// [PlaybackSnapshot] that tests can drive via [emit].
///
/// Mode setters (repeat/order/source/speed/pitch/rating) update the snapshot
/// so UI reacting to them can be tested.
class FakePlaybackFacade implements PlaybackFacade {
  FakePlaybackFacade({PlaybackSnapshot initial = const PlaybackSnapshot()}) : _snapshot = initial;

  PlaybackSnapshot _snapshot;
  final _controller = StreamController<PlaybackSnapshot>.broadcast();

  /// All calls, in order.
  final List<PlaybackCall> calls = [];

  /// Names of all calls, in order.
  List<String> get methods => [for (final c in calls) c.method];

  /// Calls of one method.
  List<PlaybackCall> callsOf(String method) => calls.where((c) => c.method == method).toList();

  /// The last call of [method], or null.
  PlaybackCall? lastOf(String method) {
    final list = callsOf(method);
    return list.isEmpty ? null : list.last;
  }

  /// Publishes a new snapshot.
  void emit(PlaybackSnapshot snapshot) {
    _snapshot = snapshot;
    _controller.add(snapshot);
  }

  PlaybackSnapshot _copy({
    Track? current,
    RepeatMode? repeat,
    QueueOrder? order,
    QueueSourceMode? source,
    double? speed,
    bool? keepPitch,
    Rating? rating,
    bool? playing,
    int? positionMs,
  }) {
    final s = _snapshot;
    return PlaybackSnapshot(
      current: current ?? s.current,
      positionMs: positionMs ?? s.positionMs,
      durationMs: s.durationMs,
      playing: playing ?? s.playing,
      buffering: s.buffering,
      repeat: repeat ?? s.repeat,
      order: order ?? s.order,
      source: source ?? s.source,
      speed: speed ?? s.speed,
      keepPitch: keepPitch ?? s.keepPitch,
      rating: rating ?? s.rating,
      sourceHint: s.sourceHint,
      queue: s.queue,
      sleepTimer: s.sleepTimer,
    );
  }

  Future<void> _record(String method, [Map<String, Object?> args = const {}, PlaybackSnapshot? next]) async {
    calls.add(PlaybackCall(method, args));
    if (next != null) emit(next);
  }

  @override
  Stream<PlaybackSnapshot> get snapshots => _controller.stream;

  @override
  PlaybackSnapshot get snapshot => _snapshot;

  @override
  Future<void> playTracks(
    List<int> trackIds, {
    int startIndex = 0,
    PlaySource source = PlaySource.library,
    String? label,
  }) => _record('playTracks', {
    'trackIds': List.of(trackIds),
    'startIndex': startIndex,
    'source': source,
    'label': label,
  });

  @override
  Future<void> playNext(List<int> trackIds) => _record('playNext', {'trackIds': List.of(trackIds)});

  @override
  Future<void> addToEnd(List<int> trackIds) => _record('addToEnd', {'trackIds': List.of(trackIds)});

  @override
  Future<void> playPause() => _record('playPause', const {}, _copy(playing: !_snapshot.playing));

  @override
  Future<void> next() => _record('next');

  @override
  Future<void> previous() => _record('previous');

  @override
  Future<void> seekTo(int positionMs) => _record('seekTo', {'positionMs': positionMs}, _copy(positionMs: positionMs));

  @override
  Future<void> jumpTo(int queueUid) => _record('jumpTo', {'queueUid': queueUid});

  @override
  Future<void> setRepeat(RepeatMode mode) => _record('setRepeat', {'mode': mode}, _copy(repeat: mode));

  @override
  Future<void> setOrder(QueueOrder order) => _record('setOrder', {'order': order}, _copy(order: order));

  @override
  Future<void> reshuffle() => _record('reshuffle');

  @override
  Future<void> setSourceMode(QueueSourceMode mode) => _record('setSourceMode', {'mode': mode}, _copy(source: mode));

  @override
  Future<void> setSpeed(double speed) => _record('setSpeed', {'speed': speed}, _copy(speed: speed));

  @override
  Future<void> setKeepPitch(bool keep) => _record('setKeepPitch', {'keep': keep}, _copy(keepPitch: keep));

  @override
  Future<void> rateCurrent(Rating rating) => _record('rateCurrent', {'rating': rating}, _copy(rating: rating));

  @override
  late final QueueController queue = QueueController();

  @override
  late final SleepTimerController sleepTimer = SleepTimerController();

  /// Closes the snapshot stream.
  Future<void> dispose() => _controller.close();
}
