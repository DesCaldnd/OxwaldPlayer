import 'package:oxwald_reco/oxwald_reco.dart';
import 'package:test/test.dart';

void main() {
  group('cosine', () {
    test('basic values', () {
      expect(cosine([1, 0], [1, 0]), closeTo(1, 1e-12));
      expect(cosine([1, 0], [0, 1]), closeTo(0, 1e-12));
      expect(cosine([1, 0], [-2, 0]), closeTo(-1, 1e-12));
      expect(cosine([1, 1], [1, 0]), closeTo(0.7071067811865476, 1e-12));
    });
    test('zero vector gives 0', () {
      expect(cosine([0, 0], [1, 2]), 0);
      expect(cosine([1, 2], [0, 0]), 0);
    });
    test('different length compares the common prefix', () {
      expect(cosine([1, 0, 5], [1, 0]), closeTo(1, 1e-12));
    });
    test('norm', () => expect(norm([3, 4]), 5));
  });

  group('similarity', () {
    final a = TrackVectors.of([1, 0], [1, 0]);
    final b = TrackVectors.of([1, 0], [0, 1]);
    final c = TrackVectors.of([0, 1], [1, 0]);

    test('α weights mood vs style (default 0.75)', () {
      expect(similarity(a, b), closeTo(0.75, 1e-12));
      expect(similarity(a, c), closeTo(0.25, 1e-12));
      expect(similarity(a, b, alpha: 1), closeTo(1, 1e-12));
      expect(similarity(a, b, alpha: 0), closeTo(0, 1e-12));
      expect(similarity(a, a), closeTo(1, 1e-12));
      expect(distance(a, b), closeTo(0.25, 1e-12));
    });
    test('α outside [0,1] throws', () {
      expect(() => similarity(a, b, alpha: 1.1), throwsRangeError);
      expect(() => checkMoodWeight(double.nan), throwsRangeError);
    });
    test('dims and fields', () {
      final v = TrackVectors.of([1, 2, 3], [4], valence: 3, arousal: 7);
      expect(v.dims, 4);
      expect(v.valence, 3);
      expect(v.arousal, 7);
    });
  });

  group('multi-seed target §8.1', () {
    test('0.5·max + 0.5·mean', () {
      expect(combineSeedSims([0.9, 0.1, 0.2]), closeTo(0.5 * 0.9 + 0.5 * 0.4, 1e-12));
      expect(combineSeedSims([0.3]), closeTo(0.3, 1e-12));
      expect(combineSeedSims([]), 0);
      expect(combineSeedSims([-0.5, -0.1]), closeTo(0.5 * -0.1 + 0.5 * -0.3, 1e-12));
    });
    test('multiSeedScore', () {
      final c = TrackVectors.of([1, 0], [1, 0]);
      final s1 = TrackVectors.of([1, 0], [1, 0]); // sim 1
      final s2 = TrackVectors.of([0, 1], [0, 1]); // sim 0
      expect(multiSeedScore(c, [s1, s2]), closeTo(0.5 * 1 + 0.5 * 0.5, 1e-12));
      expect(multiSeedScore(c, []), 0);
    });
  });
}
