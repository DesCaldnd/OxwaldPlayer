import 'dart:ui';

import 'package:flutter/painting.dart' show HSVColor;
import 'package:flutter/foundation.dart';

import '../../../ui/theme/app_colors.dart';
import 'oklab.dart';

/// Five blob colours plus how fast they drift (DESIGN §10.4).
@immutable
final class MoodPalette {
  const MoodPalette({required this.colors, this.motion = 0.4})
    : assert(colors.length == count, 'a mood palette has exactly $count colours');

  static const int count = 5;

  /// Blob colours, in blob order (see [MoodLayout.blobs]).
  final List<Color> colors;

  /// Motion energy 0..1 (arousal). Drives [periodSeconds].
  final double motion;

  /// Drift period: 40 s when calm, 20 s at full arousal.
  double get periodSeconds => 40 - 20 * motion.clamp(0.0, 1.0);

  /// Design default: the three static blobs of DESIGN §1.1 plus two blends between them.
  static final MoodPalette defaultAmbient = MoodPalette(
    colors: [
      AppColors.ambientBlobs[0],
      AppColors.ambientBlobs[1],
      AppColors.ambientBlobs[2],
      lerpOklab(AppColors.ambientBlobs[0], AppColors.ambientBlobs[2], 0.5),
      lerpOklab(AppColors.ambientBlobs[1], AppColors.ambientBlobs[0], 0.5),
    ],
  );

  /// Cold blue-violet (valence 1) to warm yellow-orange (valence 9), degrees. Goes through magenta/red so that the
  /// mid-range stays rich instead of passing through green.
  static double hueForValence(double valence) {
    final v = ((valence - 1) / 8).clamp(0.0, 1.0);
    return (250 + (395 - 250) * v) % 360;
  }

  /// Calm tracks are muted, energetic ones vivid.
  static double saturationForArousal(double arousal) => 0.35 + 0.45 * ((arousal - 1) / 8).clamp(0.0, 1.0);

  /// Accent for a dominant mood head (`happy`, `sad`, `relaxed`, `aggressive`); null for anything else.
  static Color? accentForTag(String? tag) => switch (tag?.toLowerCase()) {
    'happy' => AppColors.amber,
    'sad' => const Color(0xFF4B4FC4),
    'relaxed' => const Color(0xFF2FB8B0),
    'aggressive' => const Color(0xFFD9363E),
    _ => null,
  };

  /// Strongest of the mood heads (probabilities by name), null when none reaches [threshold] or the map is empty.
  static String? dominantTag(Map<String, double> probabilities, {double threshold = 0.5}) {
    String? best;
    var bestP = threshold;
    for (final e in probabilities.entries) {
      if (accentForTag(e.key) != null && e.value >= bestP) {
        best = e.key;
        bestP = e.value;
      }
    }
    return best;
  }

  /// Palette from DEAM valence/arousal (1..9) and the dominant mood tag.
  factory MoodPalette.fromMood({required double valence, required double arousal, String? dominantTag}) {
    final hue = hueForValence(valence);
    final sat = saturationForArousal(arousal);
    final a01 = ((arousal - 1) / 8).clamp(0.0, 1.0);
    Color hsv(double h, double s, double v) =>
        HSVColor.fromAHSV(1, (h % 360 + 360) % 360, s.clamp(0.0, 1.0), v).toColor();
    final accent = accentForTag(dominantTag);
    final c0 = hsv(hue, sat, 0.72);
    return MoodPalette(
      colors: [
        accent == null ? c0 : lerpOklab(c0, accent, 0.3),
        hsv(hue - 35, sat * 0.9, 0.58),
        hsv(hue + 40, sat * 0.8, 0.62),
        accent ?? hsv(hue + 90, sat * 0.7, 0.6),
        hsv(hue - 70, sat * 0.6, 0.5),
      ],
      motion: a01,
    );
  }

  /// Palette from the dominant colours of the cover (most frequent first). Empty → [defaultAmbient]; fewer than
  /// five are extended with hue-shifted variants.
  factory MoodPalette.fromCover(List<Color> cover) {
    if (cover.isEmpty) return defaultAmbient;
    final base = [
      for (final c in cover.take(count))
        () {
          final h = HSVColor.fromColor(c);
          return h.withSaturation(h.saturation.clamp(0.35, 1.0)).withValue(h.value.clamp(0.4, 0.85)).toColor();
        }(),
    ];
    final given = base.length;
    for (var i = given; i < count; i++) {
      final h = HSVColor.fromColor(base[i % given]);
      base.add(
        h.withHue((h.hue + 28.0 * (i - given + 1)) % 360).withValue((h.value * 0.85).clamp(0.4, 0.85)).toColor(),
      );
    }
    return MoodPalette(colors: base);
  }

  /// OKLab blend of [a] → [b] by [t] (0 → a, 1 → b); also blends motion. Used for the 1.5 s track change and for
  /// mixing the cover into the mood palette.
  static MoodPalette blend(MoodPalette a, MoodPalette b, [double t = 0.5]) {
    final k = t.clamp(0.0, 1.0);
    return MoodPalette(
      colors: [for (var i = 0; i < count; i++) lerpOklab(a.colors[i], b.colors[i], k)],
      motion: a.motion + (b.motion - a.motion) * k,
    );
  }

  @override
  bool operator ==(Object other) => other is MoodPalette && other.motion == motion && listEquals(other.colors, colors);

  @override
  int get hashCode => Object.hash(motion, Object.hashAll(colors));

  @override
  String toString() => 'MoodPalette(${colors.map((c) => c.toARGB32().toRadixString(16)).join(',')}, motion: $motion)';
}

/// Hue (degrees) of [c].
double hueOf(Color c) => HSVColor.fromColor(c).hue;
