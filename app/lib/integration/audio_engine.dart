import 'dart:async';

/// One playable entry handed to the engine.
class EngineSource {
  const EngineSource({required this.uid, required this.path, required this.durationMs, this.startMs = 0, this.endMs});

  /// Queue item uid (see QueueItem.uid).
  final int uid;
  final String path;
  final int durationMs;

  /// Clip inside the file (M4B chapters); null end = till the end of the file.
  final int startMs;
  final int? endMs;
}

enum EngineStatus { idle, loading, ready, buffering, completed, error }

class EngineState {
  const EngineState({
    this.uid,
    this.status = EngineStatus.idle,
    this.playing = false,
    this.positionMs = 0,
    this.durationMs = 0,
    this.error,
  });

  /// uid of the source currently loaded.
  final int? uid;
  final EngineStatus status;
  final bool playing;
  final int positionMs;
  final int durationMs;
  final String? error;
}

/// Low-level audio output (just_audio/ExoPlayer on Android; fakes in tests).
///
/// The engine knows only the current and the preloaded next source (gapless).
/// It never handles audio focus itself (oxwald_platform AudioFocusPlatform does).
abstract interface class AudioEngine {
  Stream<EngineState> get states;
  EngineState get state;

  /// Fired when the current source finished naturally and the engine advanced to the preloaded next
  /// one (gapless) — payload is the new uid — or stopped if none was preloaded (payload null).
  Stream<int?> get completions;

  Future<void> load(EngineSource source, {int positionMs = 0, bool play = false});

  /// Preloads [source] for gapless transition; null clears it.
  Future<void> setNext(EngineSource? source);
  Future<void> play();
  Future<void> pause();
  Future<void> stop();
  Future<void> seek(int positionMs);
  Future<void> setSpeed(double speed, {required bool keepPitch});

  /// 0..1, used for ducking, sleep-timer fade and crossfade.
  Future<void> setVolume(double volume);

  /// ReplayGain in dB applied on top of [setVolume] (0 = off).
  Future<void> setGainDb(double db);
  Future<void> setCrossfade(Duration duration);

  /// Android audio session id (for equalizer); null when unknown.
  int? get audioSessionId;
  Future<void> dispose();
}
