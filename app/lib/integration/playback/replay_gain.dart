import 'dart:math' as math;

import 'package:oxwald_core/oxwald_core.dart';

/// ReplayGain (§5.1): which tagged gain a track gets and the engine gain derived from it.
///
/// ExoPlayer volume cannot exceed 1.0, so a positive gain would be lost at full volume. While ReplayGain is on, every
/// track is therefore attenuated by [headroomDb] (−6 dB), which makes tagged gains up to +6 dB representable (typical
/// RG 2.0 gains at the −18 LUFS reference are −12…+6 dB); tracks without tags only get the headroom, so levels stay
/// consistent. Loud masters that need more than +6 dB are limited to the cap, as are tracks whose tagged peak would
/// clip: the applied gain never exceeds `−20·log10(peak)`. Gain is one engine-wide value, so during a crossfade both
/// tracks share the gain of the one that just started.
abstract final class ReplayGainMath {
  /// Baseline attenuation applied to all tracks while ReplayGain is on.
  static const double headroomDb = -6;

  /// Pre-amp in dB added to the tagged gain (no setting yet; 0 = the reference level).
  static const double defaultPreampDb = 0;

  /// The tagged gain for [mode]: track → track gain, else album gain; album → the reverse; off/untagged → null.
  static double? taggedGain(Track t, ReplayGainMode mode) => switch (mode) {
    ReplayGainMode.off => null,
    ReplayGainMode.track => t.rgTrackGain ?? t.rgAlbumGain,
    ReplayGainMode.album => t.rgAlbumGain ?? t.rgTrackGain,
  };

  /// The peak belonging to the gain [taggedGain] picked (the other kind's peak when only that gain was tagged).
  static double? taggedPeak(Track t, ReplayGainMode mode) {
    final trackFirst = mode == ReplayGainMode.track;
    final useTrack = trackFirst ? t.rgTrackGain != null : t.rgAlbumGain == null && t.rgTrackGain != null;
    final peak = useTrack ? t.rgTrackPeak : t.rgAlbumPeak;
    return peak != null && peak > 0 ? peak : null;
  }

  /// Engine gain in dB for [t] (≤ 0): 0 when [mode] is off.
  static double engineGainDb(Track t, ReplayGainMode mode, {double preampDb = defaultPreampDb}) {
    if (mode == ReplayGainMode.off) return 0;
    var db = headroomDb + preampDb + (taggedGain(t, mode) ?? 0);
    final peak = taggedPeak(t, mode);
    if (peak != null) db = math.min(db, -20 * math.log(peak) / math.ln10);
    return math.min(db, 0);
  }
}
