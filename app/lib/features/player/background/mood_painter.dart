import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';

import 'mood_layout.dart';
import 'mood_palette.dart';

/// Mutable animation state shared between the widget's ticker and the painter (repaints without rebuilds).
final class MoodFrame extends ChangeNotifier {
  MoodFrame(this._palette);

  MoodPalette _palette;
  double _phase = 0;

  MoodPalette get palette => _palette;

  /// Drift phase in radians.
  double get phase => _phase;

  void update({MoodPalette? palette, double? phase}) {
    _palette = palette ?? _palette;
    _phase = phase ?? _phase;
    notifyListeners();
  }
}

/// Paints the blobs: through the fragment [shader] when given, otherwise with radial gradients (same palette,
/// positions and falloff as `shaders/mood.frag`).
final class MoodPainter extends CustomPainter {
  MoodPainter({required this.frame, required this.intensity, this.loudness, this.shader})
    : super(repaint: loudness == null ? frame : Listenable.merge([frame, loudness]));

  final MoodFrame frame;
  final double intensity;

  /// v1.1 hook: 0..1 loudness; swells the blobs slightly.
  final ValueListenable<double>? loudness;
  final ui.FragmentShader? shader;

  @override
  void paint(Canvas canvas, Size size) {
    if (intensity <= 0 || size.isEmpty) return;
    final p = frame.palette;
    final loud = (loudness?.value ?? 0).clamp(0.0, 1.0);
    final s = shader;
    if (s != null) {
      var i = 0;
      s
        ..setFloat(i++, size.width)
        ..setFloat(i++, size.height)
        ..setFloat(i++, frame.phase)
        ..setFloat(i++, p.motion)
        ..setFloat(i++, intensity)
        ..setFloat(i++, loud);
      for (final c in p.colors) {
        s
          ..setFloat(i++, c.r)
          ..setFloat(i++, c.g)
          ..setFloat(i++, c.b);
      }
      canvas.drawRect(Offset.zero & size, Paint()..shader = s);
      return;
    }
    for (var i = 0; i < MoodPalette.count; i++) {
      final b = MoodLayout.blobs[i];
      final c = b.center(frame.phase, p.motion);
      final center = Offset(c.dx * size.width, c.dy * size.height);
      final radius = b.radius * size.height * (1 + 0.08 * loud);
      final color = p.colors[i];
      final alpha = (b.peak * intensity).clamp(0.0, 1.0);
      final paint = Paint()
        ..shader = ui.Gradient.radial(
          center,
          radius,
          [color.withValues(alpha: alpha), color.withValues(alpha: 0)],
          [0, MoodLayout.falloff],
        );
      canvas.drawCircle(center, radius, paint);
    }
  }

  @override
  bool shouldRepaint(MoodPainter old) =>
      old.frame != frame || old.intensity != intensity || old.shader != shader || old.loudness != loudness;
}
