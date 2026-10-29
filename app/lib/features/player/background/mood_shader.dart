import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show visibleForTesting;

/// Lazy, cached loader of `shaders/mood.frag`. Resolves to null when fragment programs are unavailable (old
/// Android / Skia without runtime effects, tests without compiled assets): callers fall back to gradients.
abstract final class MoodShader {
  static const String asset = 'shaders/mood.frag';

  static Future<ui.FragmentProgram?>? _program;

  static Future<ui.FragmentProgram?> load() => _program ??= _load();

  static Future<ui.FragmentProgram?> _load() async {
    try {
      return await ui.FragmentProgram.fromAsset(asset);
      // ignore: avoid_catches_without_on_clauses
    } catch (_) {
      return null;
    }
  }

  @visibleForTesting
  static void resetForTest() => _program = null;
}
