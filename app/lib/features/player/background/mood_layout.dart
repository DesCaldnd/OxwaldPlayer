import 'dart:math' as math;
import 'dart:ui';

/// One drifting blob. Mirrors the table in `shaders/mood.frag`.
final class BlobSpec {
  const BlobSpec(this.anchor, this.amp, this.freq, this.phase, this.radius, this.peak);

  /// Resting centre, unit coordinates (0..1 of width/height).
  final Offset anchor;

  /// Drift amplitude per axis (unit coordinates).
  final Offset amp;

  /// Integer frequencies per axis, so the path closes after one period.
  final Offset freq;
  final Offset phase;

  /// Radius as a fraction of the height.
  final double radius;

  /// Alpha at the centre.
  final double peak;

  /// Centre in unit coordinates at drift [phase] (radians) for [motion] 0..1.
  Offset center(double t, double motion) {
    final k = 0.7 + 0.3 * motion;
    return Offset(
      anchor.dx + amp.dx * k * math.sin(t * freq.dx + phase.dx),
      anchor.dy + amp.dy * k * math.sin(t * freq.dy + phase.dy),
    );
  }
}

abstract final class MoodLayout {
  /// Alpha reaches zero at `falloff * radius` (the radial gradient stop).
  static const double falloff = 0.65;

  static const List<BlobSpec> blobs = [
    BlobSpec(Offset(0.10, 0.12), Offset(0.18, 0.10), Offset(1, 2), Offset(0, 1.3), 0.70, 0.85),
    BlobSpec(Offset(0.95, 0.50), Offset(0.12, 0.16), Offset(2, 1), Offset(2.1, 0.4), 0.60, 0.70),
    BlobSpec(Offset(0.20, 0.95), Offset(0.20, 0.08), Offset(1, 3), Offset(4.0, 2.2), 0.55, 0.60),
    BlobSpec(Offset(0.75, 0.20), Offset(0.15, 0.12), Offset(3, 1), Offset(1.0, 5.0), 0.45, 0.55),
    BlobSpec(Offset(0.45, 0.65), Offset(0.18, 0.14), Offset(2, 2), Offset(3.3, 0.9), 0.45, 0.50),
  ];
}
