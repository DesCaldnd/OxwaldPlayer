import 'package:flutter/material.dart';

import '../../../ui/theme/app_theme.dart';

/// Player background slot: `bgPlayer` + three static radial blobs
/// ([AppColors.ambientBlobs]) and the darkening overlay (DESIGN §1.1).
///
/// Placeholder for the animated mood shader (stage 4); keep the API small:
/// [colors] lets the integration tint the blobs from the artwork later.
class MoodBackground extends StatelessWidget {
  const MoodBackground({super.key, this.colors = AppColors.ambientBlobs, this.child});

  /// Blob colours c1, c2, c3.
  final List<Color> colors;
  final Widget? child;

  static const _blobs = [(Alignment(-0.9, -0.85), 0.85), (Alignment(1.0, 0.1), 0.7), (Alignment(-0.6, 0.95), 0.6)];

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return DecoratedBox(
      decoration: BoxDecoration(color: t.bgPlayer),
      child: Stack(
        fit: StackFit.expand,
        children: [
          for (var i = 0; i < _blobs.length && i < colors.length; i++)
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: _blobs[i].$1,
                  radius: 0.9,
                  colors: [
                    colors[i].withValues(alpha: _blobs[i].$2),
                    colors[i].withValues(alpha: 0),
                  ],
                  stops: const [0, 0.65],
                ),
              ),
            ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [t.bgPlayer.withValues(alpha: 0.15), t.bgPlayer.withValues(alpha: 0.55)],
              ),
            ),
          ),
          ?child,
        ],
      ),
    );
  }
}
