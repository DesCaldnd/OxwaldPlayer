import 'dart:math' as math;
import 'dart:typed_data';

import 'package:oxwald_ml/oxwald_ml.dart';
import 'package:oxwald_reco/oxwald_reco.dart';
import 'package:test/test.dart';

TrackEmbedding sample({int seed = 1, double valence = 7, double arousal = 3}) {
  final r = math.Random(seed);
  return TrackEmbedding(
    backbone: Float32List.fromList([for (var i = 0; i < 1280; i++) r.nextDouble() * 2 - 1]),
    headProbs: Float32List.fromList([for (var i = 0; i < 65; i++) r.nextDouble()]),
    valence: valence,
    arousal: arousal,
    modelVer: 'mood1-test',
  );
}

void main() {
  test('normalization layout and constants', () {
    final raw = Float32List(65)
      ..[0] = 1
      ..[1] = 0
      ..[2] = 0.5
      ..[9] = 1 / 56
      ..[10] = 1
      ..[11] = 0
      ..[12] = 56 / 56 / 56 * 10;
    final v = MoodVector.normalize(raw, 9, 1);
    expect(v, hasLength(67));
    expect(v.sublist(0, 3), [1, -1, 0]);
    expect(v[9], closeTo(0, 1e-6));
    expect(v[10], closeTo(0.4, 1e-6)); // log10(56)/1.5 > 1 → clamped
    expect(v[11], closeTo(-0.4, 1e-6)); // p = 0 → 1e-6 floor → clamped
    expect(v[12], closeTo(0.4 / 1.5, 1e-6)); // 10× the prior → log10 = 1
    expect(v[MoodVector.valenceIndex], 1.5);
    expect(v[MoodVector.arousalIndex], -1.5);
    expect(MoodVector.normalize(raw, 5, 13)[66], 1.5);
    expect(MoodVector.av01(7), 0.5);
    expect(() => MoodVector.normalize(Float32List(10), 5, 5), throwsArgumentError);
    expect(MoodVector.indexOf('voice_instrumental'), 8);
    expect(() => MoodVector.indexOf('mtg_jamendo_moodtheme'), throwsArgumentError);
  });

  test('voice / musicality signals', () {
    final raw = Float32List(65)
      ..[8] =
          0.9 // voice
      ..[4] =
          0.1 // party
      ..[5] =
          0.25 // danceable
      ..[7] =
          0.05 // electronic
      ..[3] =
          0.2 // aggressive
      ..[6] = 0.99; // acoustic: ignored
    expect(MoodVector.voiceScore(raw), closeTo(0.9, 1e-7));
    expect(MoodVector.musicality(raw), closeTo(0.25, 1e-7));
    expect(MoodVector.voiceWithoutMusic(raw), closeTo(0.9 * 0.75, 1e-6));
    final t = TrackEmbedding(backbone: Float32List(1280), headProbs: raw, valence: 5, arousal: 5, modelVer: 'v');
    expect(t.voiceScore, closeTo(0.9, 1e-7));
    expect(t.musicality, closeTo(0.25, 1e-7));
    expect(t.voiceWithoutMusic, closeTo(0.675, 1e-6));
    expect(t.probability('danceability'), closeTo(0.25, 1e-7));
    expect(() => t.themeProbability(56), throwsRangeError);
    expect((t.valenceNorm, t.arousalNorm), (0.0, 0.0));
  });

  test('database blobs round-trip through float16', () {
    final t = sample();
    final b = t.toBlobs();
    expect(b.backbone.length, 2560);
    expect(b.mood.length, 130);
    expect(b.style, isEmpty);
    final back = TrackEmbedding.fromBlobs(
      backbone: b.backbone,
      mood: b.mood,
      style: b.style,
      valence: t.valence,
      arousal: t.arousal,
      modelVer: t.modelVer,
    );
    expect(back.style, isNull);
    expect(back.modelVer, 'mood1-test');
    for (var i = 0; i < 1280; i++) {
      expect(back.backbone[i], closeTo(t.backbone[i], 5e-4));
    }
    for (var i = 0; i < 65; i++) {
      expect(back.headProbs[i], closeTo(t.headProbs[i], 5e-4));
    }
    expect(cosine(back.toVectors().mood, t.toVectors().mood), greaterThan(0.99999));

    final proj = StyleProjector.fitFromBackbones([for (var s = 0; s < 8; s++) sample(seed: s).backbone], dims: 4);
    final styled = t.withStyle(proj);
    final sb = styled.toBlobs();
    expect(sb.style.length, 8);
    final back2 = TrackEmbedding.fromBlobs(
      backbone: sb.backbone,
      mood: sb.mood,
      style: sb.style,
      valence: 5,
      arousal: 5,
      modelVer: 'x',
    );
    expect(back2.style, hasLength(4));
    expect(styled.withStyle(null).style, isNull);
  });

  test('toVectors: mood-only similarity until a style projection exists', () {
    final a = sample(seed: 1), b = sample(seed: 2, valence: 2, arousal: 8);
    final va = a.toVectors(), vb = b.toVectors();
    expect(va.mood, a.mood);
    expect(va.style, isEmpty);
    expect(va.valence, 7);
    expect(vb.arousal, 8);
    expect(similarity(va, vb), closeTo(defaultMoodWeight * cosine(a.mood, b.mood), 1e-9));
    expect(similarity(va, va), closeTo(defaultMoodWeight, 1e-6));
    final proj = StyleProjector.fitFromBackbones([for (var s = 0; s < 10; s++) sample(seed: s).backbone], dims: 8);
    final sa = a.withStyle(proj).toVectors();
    expect(sa.style, hasLength(8));
    expect(similarity(sa, sa), closeTo(1, 1e-6));
    expect(
      () =>
          TrackEmbedding(backbone: Float32List(1280), headProbs: Float32List(3), valence: 5, arousal: 5, modelVer: ''),
      throwsArgumentError,
    );
  });
}
