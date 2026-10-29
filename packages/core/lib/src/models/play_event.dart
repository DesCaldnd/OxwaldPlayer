import 'context.dart';
import 'enums.dart';

/// One playback of a track (§9.2, §12 `play_event`).
class PlayEvent {
  const PlayEvent({
    required this.id,
    required this.trackId,
    required this.startedAt,
    required this.endedAt,
    required this.playedMs,
    required this.durationMs,
    required this.endReason,
    required this.source,
    this.speed = 1.0,
    this.exitPositionMs,
    this.context,
  });

  /// UUID, used to merge events without duplicates on transfer (§11.2.7).
  final String id;
  final int trackId;
  final int startedAt;
  final int endedAt;
  final int playedMs;

  /// Track duration at play time; needed for the 50% rule.
  final int durationMs;
  final EndReason endReason;
  final PlaySource source;
  final double speed;
  final int? exitPositionMs;
  final ListeningContext? context;

  /// Counted listen: played ≥ 30 s or ≥ 50% of duration, whichever is smaller (§1, §9.2).
  bool get counted => isCountedListen(playedMs: playedMs, durationMs: durationMs);

  /// Quick skip: user pressed next before 30 s (§9.2).
  bool get quickSkip => endReason == EndReason.next && playedMs < 30000;
}

/// Threshold rule shared by the player and stats (§1).
bool isCountedListen({required int playedMs, required int durationMs}) {
  const thirty = 30000;
  final half = durationMs ~/ 2;
  final threshold = durationMs > 0 && half < thirty ? half : thirty;
  return playedMs >= threshold;
}
