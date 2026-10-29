import 'dart:math' as math;

/// Pure timing / volume math of the audio engine (no just_audio dependency).
abstract final class EngineMath {
  /// Longest supported crossfade (settings slider 0–12 s).
  static const Duration maxCrossfade = Duration(seconds: 12);

  /// Clamps a requested crossfade to 0..[maxCrossfade].
  static Duration clampCrossfade(Duration d) {
    if (d.isNegative) return Duration.zero;
    return d > maxCrossfade ? maxCrossfade : d;
  }

  /// ReplayGain dB → linear amplitude factor (`10^(dB/20)`).
  static double gainToLinear(double db) => db == 0 ? 1.0 : math.pow(10, db / 20).toDouble();

  /// Final player volume: user/duck [volume] × ReplayGain × [fade], clamped to 0..1
  /// (ExoPlayer cannot amplify, so positive gain only compensates a lowered volume).
  static double outputVolume({required double volume, double gainDb = 0, double fade = 1.0}) {
    final v = volume.clamp(0.0, 1.0) * gainToLinear(gainDb) * fade.clamp(0.0, 1.0);
    return v.clamp(0.0, 1.0).toDouble();
  }

  /// Equal-power fade-in curve, [t] in 0..1.
  static double fadeIn(double t) => math.sin(t.clamp(0.0, 1.0) * math.pi / 2);

  /// Equal-power fade-out curve, [t] in 0..1.
  static double fadeOut(double t) => math.cos(t.clamp(0.0, 1.0) * math.pi / 2);

  /// Progress of a fade after [elapsed] out of [total] (0..1; zero total = done).
  static double fadeProgress(Duration elapsed, Duration total) {
    if (total <= Duration.zero) return 1.0;
    return (elapsed.inMicroseconds / total.inMicroseconds).clamp(0.0, 1.0).toDouble();
  }

  /// Crossfade actually used between two sources: never longer than half of either one, so short tracks still get
  /// a recognisable body. Durations ≤ 0 are unknown and do not limit it.
  static Duration effectiveCrossfade(Duration crossfade, {required int currentDurationMs, int? nextDurationMs}) {
    var ms = clampCrossfade(crossfade).inMilliseconds;
    if (currentDurationMs > 0) ms = math.min(ms, currentDurationMs ~/ 2);
    if (nextDurationMs != null && nextDurationMs > 0) ms = math.min(ms, nextDurationMs ~/ 2);
    return Duration(milliseconds: ms);
  }

  /// Whether the crossfade into the next source must begin now: the real (speed-adjusted) time left in the current
  /// source is within [crossfade].
  static bool shouldStartCrossfade({
    required int positionMs,
    required int durationMs,
    required Duration crossfade,
    double speed = 1.0,
  }) {
    if (crossfade <= Duration.zero || durationMs <= 0 || positionMs <= 0) return false;
    final leftMs = (durationMs - positionMs) / (speed <= 0 ? 1.0 : speed);
    return leftMs <= crossfade.inMilliseconds;
  }

  /// Pitch to set together with [speed]: 1.0 keeps the original pitch, otherwise pitch follows speed (tape-like).
  static double pitchFor(double speed, {required bool keepPitch}) => keepPitch ? 1.0 : speed;
}
