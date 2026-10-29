import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_player/oxwald_player.dart';

/// Everything the player UI needs, emitted on each change.
class PlaybackSnapshot {
  const PlaybackSnapshot({
    this.current,
    this.positionMs = 0,
    this.durationMs = 0,
    this.playing = false,
    this.buffering = false,
    this.repeat = RepeatMode.off,
    this.order = QueueOrder.sequential,
    this.source = QueueSourceMode.normal,
    this.speed = 1.0,
    this.keepPitch = true,
    this.rating = Rating.none,
    this.sourceHint,
    this.queue,
    this.sleepTimer,
  });

  final Track? current;
  final int positionMs;
  final int durationMs;
  final bool playing;
  final bool buffering;
  final RepeatMode repeat;
  final QueueOrder order;
  final QueueSourceMode source;
  final double speed;
  final bool keepPitch;
  final Rating rating;

  /// "Новое для вас" / "Давно не слушали" (§8.3); null = none.
  final SourceHint? sourceHint;
  final QueueView? queue;
  final SleepTimerState? sleepTimer;
}

enum SourceHint { newForYou, longNotHeard }

/// Commands from the UI to playback (implemented in app/lib/integration).
abstract interface class PlaybackFacade {
  Stream<PlaybackSnapshot> get snapshots;
  PlaybackSnapshot get snapshot;

  Future<void> playTracks(
    List<int> trackIds, {
    int startIndex = 0,
    PlaySource source = PlaySource.library,
    String? label,
  });
  Future<void> playNext(List<int> trackIds);
  Future<void> addToEnd(List<int> trackIds);
  Future<void> playPause();
  Future<void> next();
  Future<void> previous();
  Future<void> seekTo(int positionMs);
  Future<void> jumpTo(int queueUid);

  Future<void> setRepeat(RepeatMode mode);
  Future<void> setOrder(QueueOrder order);
  Future<void> reshuffle();
  Future<void> setSourceMode(QueueSourceMode mode);
  Future<void> setSpeed(double speed);
  Future<void> setKeepPitch(bool keep);
  Future<void> rateCurrent(Rating rating);

  QueueController get queue;
  SleepTimerController get sleepTimer;
}
