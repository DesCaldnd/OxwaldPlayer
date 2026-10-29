/// Mood features of a track and the mood autoplaylist rules (§10.1).
library;

/// Mood buckets of «По настроению».
enum MoodKind { calm, energetic, sad }

/// Mood features of one track, from the analysis (§7):
/// [valence]/[arousal] are DEAM regressions on the 1…9 scale; the head
/// values are positive-class probabilities (0…1) of the binary Essentia
/// heads, null when unknown (the rules then rely on valence/arousal alone).
class MoodProfile {
  const MoodProfile({
    required this.valence,
    required this.arousal,
    this.relaxed,
    this.sad,
    this.happy,
    this.aggressive,
    this.party,
  });

  final double valence;
  final double arousal;
  final double? relaxed;
  final double? sad;
  final double? happy;
  final double? aggressive;
  final double? party;

  /// Valence mapped to 0…1.
  double get valence01 => ((valence - 1) / 8).clamp(0.0, 1.0);

  /// Arousal mapped to 0…1.
  double get arousal01 => ((arousal - 1) / 8).clamp(0.0, 1.0);
}

/// Rule-based mood buckets (chosen over k-means: deterministic, explainable,
/// stable as the library grows, and meaningful for tiny libraries where
/// clusters would be arbitrary). A track belongs to a bucket when it passes
/// the bucket's gates; members are ranked by [score] (higher first).
///
/// * **calm** («Спокойное»): arousal ≤ [calmMaxArousal] (4.5),
///   relaxed ≥ [headMin] (0.5), aggressive < [calmMaxAggressive] (0.3),
///   party < [headMin]. Score = 0.6·relaxed + 0.4·(1 − arousal₀₁).
/// * **energetic** («Энергичное»): arousal ≥ [energeticMinArousal] (5.5) and
///   max(party, aggressive) ≥ [headMin], or arousal ≥
///   [energeticStrongArousal] (6.5) alone; relaxed < [headMin].
///   Score = 0.6·arousal₀₁ + 0.4·max(party, aggressive).
/// * **sad** («Грустное»): valence ≤ [sadMaxValence] (4.5), sad ≥ [headMin],
///   happy < [headMin], party < [headMin]. Score = 0.6·sad + 0.4·(1 − valence₀₁).
///
/// A missing head skips its gate and is replaced in the score by the
/// valence/arousal term (e.g. calm without `relaxed` scores 1 − arousal₀₁).
/// Calm and energetic are disjoint (arousal gates); sad may overlap calm.
class MoodRules {
  const MoodRules({
    this.headMin = 0.5,
    this.calmMaxArousal = 4.5,
    this.calmMaxAggressive = 0.3,
    this.energeticMinArousal = 5.5,
    this.energeticStrongArousal = 6.5,
    this.sadMaxValence = 4.5,
  });

  final double headMin;
  final double calmMaxArousal;
  final double calmMaxAggressive;
  final double energeticMinArousal;
  final double energeticStrongArousal;
  final double sadMaxValence;

  bool _below(double? head, double max) => head == null || head < max;
  bool _atLeast(double? head) => head == null || head >= headMin;

  bool matches(MoodKind kind, MoodProfile m) => switch (kind) {
    MoodKind.calm =>
      m.arousal <= calmMaxArousal &&
          _atLeast(m.relaxed) &&
          _below(m.aggressive, calmMaxAggressive) &&
          _below(m.party, headMin),
    MoodKind.energetic =>
      _below(m.relaxed, headMin) &&
          (m.arousal >= energeticStrongArousal || (m.arousal >= energeticMinArousal && _atLeast(_drive(m)))),
    MoodKind.sad =>
      m.valence <= sadMaxValence && _atLeast(m.sad) && _below(m.happy, headMin) && _below(m.party, headMin),
  };

  static double? _drive(MoodProfile m) => switch ((m.party, m.aggressive)) {
    (null, null) => null,
    (final p?, null) => p,
    (null, final a?) => a,
    (final p?, final a?) => p > a ? p : a,
  };

  /// Ranking score in 0…1.
  double score(MoodKind kind, MoodProfile m) {
    double mix(double? head, double va) => head == null ? va : 0.6 * head + 0.4 * va;
    return switch (kind) {
      MoodKind.calm => mix(m.relaxed, 1 - m.arousal01),
      MoodKind.energetic => mix(_drive(m), m.arousal01),
      MoodKind.sad => mix(m.sad, 1 - m.valence01),
    };
  }
}
