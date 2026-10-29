import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Square artwork: an image if given, otherwise a 135° placeholder gradient
/// (explicit [colors], or picked from [AppColors.coverGradients] by [seed]).
class CoverArt extends StatelessWidget {
  const CoverArt({
    super.key,
    this.size = AppSizes.cover,
    this.radius = AppRadii.r8,
    this.colors,
    this.seed,
    this.image,
  });

  /// Edge length.
  final double size;

  /// Corner radius.
  final double radius;

  /// Explicit gradient colours (two or more).
  final List<Color>? colors;

  /// Stable seed (e.g. album or track id) for a fallback gradient.
  final String? seed;

  /// Real artwork; when set, it is drawn over the gradient.
  final ImageProvider? image;

  /// Deterministic gradient for [seed] (FNV-1a hash, stable across runs).
  static List<Color> gradientFor(String? seed) {
    const palette = AppColors.coverGradients;
    if (seed == null || seed.isEmpty) return palette.first;
    var hash = 0x811c9dc5;
    for (final unit in seed.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    return palette[hash % palette.length];
  }

  @override
  Widget build(BuildContext context) {
    final gradient = colors ?? gradientFor(seed);
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: AppRadii.all(radius),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: gradient,
            ),
            image: image == null
                ? null
                : DecorationImage(image: image!, fit: BoxFit.cover),
          ),
        ),
      ),
    );
  }
}
