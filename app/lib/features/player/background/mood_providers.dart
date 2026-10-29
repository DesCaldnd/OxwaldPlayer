import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'mood_palette.dart';

/// What the integration knows about the current track (everything nullable: no embedding / no cover yet).
final class MoodInput {
  const MoodInput({this.valence, this.arousal, this.dominantTag, this.coverColors = const []});

  /// DEAM 1..9.
  final double? valence;
  final double? arousal;
  final String? dominantTag;

  /// Dominant cover colours (see `medianCutPalette` / `coverColorsFromBytes`).
  final List<Color> coverColors;

  bool get hasMood => valence != null && arousal != null;
}

/// Written by the player integration on track change.
final class MoodInputNotifier extends Notifier<MoodInput> {
  @override
  MoodInput build() => const MoodInput();

  void set(MoodInput input) => state = input;
}

final moodInputProvider = NotifierProvider<MoodInputNotifier, MoodInput>(MoodInputNotifier.new);

/// User settings of the background: [intensity] 0..1, [enabled] false = static gradient (battery saving).
final class MoodBackgroundSettings {
  const MoodBackgroundSettings({this.intensity = 1, this.enabled = true});

  final double intensity;
  final bool enabled;

  MoodBackgroundSettings copyWith({double? intensity, bool? enabled}) =>
      MoodBackgroundSettings(intensity: intensity ?? this.intensity, enabled: enabled ?? this.enabled);
}

final class MoodBackgroundSettingsNotifier extends Notifier<MoodBackgroundSettings> {
  @override
  MoodBackgroundSettings build() => const MoodBackgroundSettings();

  void set(MoodBackgroundSettings settings) => state = settings;
}

final moodBackgroundSettingsProvider = NotifierProvider<MoodBackgroundSettingsNotifier, MoodBackgroundSettings>(
  MoodBackgroundSettingsNotifier.new,
);

/// Weight of the cover when it is blended into a mood palette.
const double coverBlendWeight = 0.4;

/// Mood palette (embedding) blended with the cover palette; cover only without an embedding; the design default
/// when nothing is known.
final currentMoodPaletteProvider = Provider<MoodPalette>((ref) {
  final input = ref.watch(moodInputProvider);
  final cover = input.coverColors.isEmpty ? null : MoodPalette.fromCover(input.coverColors);
  if (!input.hasMood) return cover ?? MoodPalette.defaultAmbient;
  final mood = MoodPalette.fromMood(valence: input.valence!, arousal: input.arousal!, dominantTag: input.dominantTag);
  return cover == null ? mood : MoodPalette.blend(mood, cover, coverBlendWeight);
});
