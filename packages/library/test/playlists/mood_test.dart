import 'package:oxwald_library/oxwald_library.dart';
import 'package:test/test.dart';

void main() {
  const rules = MoodRules();
  bool calm(MoodProfile m) => rules.matches(MoodKind.calm, m);
  bool energetic(MoodProfile m) => rules.matches(MoodKind.energetic, m);
  bool sad(MoodProfile m) => rules.matches(MoodKind.sad, m);

  test('valence/arousal scaling is clamped', () {
    const m = MoodProfile(valence: 0, arousal: 12);
    expect(m.valence01, 0);
    expect(m.arousal01, 1);
    expect(const MoodProfile(valence: 5, arousal: 5).arousal01, 0.5);
  });

  test('calm gates', () {
    expect(calm(const MoodProfile(valence: 5, arousal: 4.5, relaxed: 0.5)), isTrue);
    expect(calm(const MoodProfile(valence: 5, arousal: 4.6, relaxed: 0.9)), isFalse);
    expect(calm(const MoodProfile(valence: 5, arousal: 3, relaxed: 0.4)), isFalse);
    expect(calm(const MoodProfile(valence: 5, arousal: 3, relaxed: 0.9, aggressive: 0.3)), isFalse);
    expect(calm(const MoodProfile(valence: 5, arousal: 3, relaxed: 0.9, party: 0.5)), isFalse);
    // No heads: valence/arousal only.
    expect(calm(const MoodProfile(valence: 5, arousal: 3)), isTrue);
  });

  test('energetic gates', () {
    expect(energetic(const MoodProfile(valence: 5, arousal: 5.5, party: 0.5)), isTrue);
    expect(energetic(const MoodProfile(valence: 5, arousal: 5.5, aggressive: 0.7, party: 0.1)), isTrue);
    expect(energetic(const MoodProfile(valence: 5, arousal: 6, party: 0.2, aggressive: 0.3)), isFalse);
    expect(energetic(const MoodProfile(valence: 5, arousal: 6.5, party: 0.1)), isTrue);
    expect(energetic(const MoodProfile(valence: 5, arousal: 8, relaxed: 0.6)), isFalse);
    expect(energetic(const MoodProfile(valence: 5, arousal: 5.4, party: 1)), isFalse);
    expect(energetic(const MoodProfile(valence: 5, arousal: 5.5)), isTrue);
  });

  test('sad gates', () {
    expect(sad(const MoodProfile(valence: 4.5, arousal: 3, sad: 0.5)), isTrue);
    expect(sad(const MoodProfile(valence: 4.6, arousal: 3, sad: 0.9)), isFalse);
    expect(sad(const MoodProfile(valence: 3, arousal: 3, sad: 0.4)), isFalse);
    expect(sad(const MoodProfile(valence: 3, arousal: 3, sad: 0.9, happy: 0.5)), isFalse);
    expect(sad(const MoodProfile(valence: 3, arousal: 3, sad: 0.9, party: 0.6)), isFalse);
    expect(sad(const MoodProfile(valence: 3, arousal: 3)), isTrue);
  });

  test('scores mix head probability and valence/arousal', () {
    expect(rules.score(MoodKind.calm, const MoodProfile(valence: 5, arousal: 1, relaxed: 1)), closeTo(1, 1e-9));
    expect(rules.score(MoodKind.calm, const MoodProfile(valence: 5, arousal: 5)), closeTo(0.5, 1e-9));
    expect(
      rules.score(MoodKind.energetic, const MoodProfile(valence: 5, arousal: 9, party: 0.5, aggressive: 0.9)),
      closeTo(0.6 * 0.9 + 0.4, 1e-9),
    );
    expect(
      rules.score(MoodKind.energetic, const MoodProfile(valence: 5, arousal: 9, party: 0.9, aggressive: 0.5)),
      closeTo(0.6 * 0.9 + 0.4, 1e-9),
    );
    expect(rules.score(MoodKind.energetic, const MoodProfile(valence: 5, arousal: 9, aggressive: 0.5)), 0.7);
    expect(rules.score(MoodKind.energetic, const MoodProfile(valence: 5, arousal: 9)), 1);
    expect(rules.score(MoodKind.sad, const MoodProfile(valence: 1, arousal: 5, sad: 0.5)), closeTo(0.7, 1e-9));
  });

  test('thresholds are configurable', () {
    const loose = MoodRules(headMin: 0.3, calmMaxArousal: 6);
    expect(loose.matches(MoodKind.calm, const MoodProfile(valence: 5, arousal: 5.5, relaxed: 0.35)), isTrue);
  });
}
