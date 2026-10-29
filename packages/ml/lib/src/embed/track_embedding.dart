import 'dart:typed_data';

import 'package:oxwald_reco/oxwald_reco.dart';

import 'float16.dart';
import 'mood_vector.dart';
import 'style_projector.dart';

/// Result of the mood analysis of one track (spec §7.1).
///
/// Database mapping (`embedding` table, all vectors float16 little-endian via [Float16]): `backbone` ← [backbone]
/// (1280), `mood` ← [headProbs] (the 65 *raw* probabilities, see [MoodVector]; normalization is applied when
/// reading, so it can change without re-analysis), `style` ← [style] or an empty blob when there is no projection
/// yet, `valence`/`arousal` ← DEAM 1…9, `model_ver` ← [modelVer].
final class TrackEmbedding {
  TrackEmbedding({
    required this.backbone,
    required this.headProbs,
    required this.valence,
    required this.arousal,
    required this.modelVer,
    this.style,
  }) {
    if (headProbs.length != MoodVector.rawLength) {
      throw ArgumentError('expected ${MoodVector.rawLength} head probabilities, got ${headProbs.length}');
    }
  }

  /// Rebuilds an embedding from database columns (see the class doc).
  factory TrackEmbedding.fromBlobs({
    required Uint8List backbone,
    required Uint8List mood,
    required Uint8List style,
    required double valence,
    required double arousal,
    required String modelVer,
  }) => TrackEmbedding(
    backbone: Float16.decode(backbone),
    headProbs: Float16.decode(mood),
    style: style.isEmpty ? null : Float16.decode(style),
    valence: valence,
    arousal: arousal,
    modelVer: modelVer,
  );

  /// Mean EffNet-Discogs embedding over the analysed fragments (1280).
  final Float32List backbone;

  /// Raw head probabilities (65, [MoodVector] layout).
  final Float32List headProbs;

  /// PCA style vector (64), null until the library projection exists.
  final Float32List? style;

  /// DEAM valence and arousal, 1…9 scale.
  final double valence, arousal;

  /// Model set version ([ModelManifest.versionOf]).
  final String modelVer;

  /// Normalized mood vector (67, [MoodVector.normalize]).
  Float32List get mood => MoodVector.normalize(headProbs, valence, arousal);

  /// Valence in [−1, 1].
  double get valenceNorm => MoodVector.av01(valence);

  /// Arousal in [−1, 1].
  double get arousalNorm => MoodVector.av01(arousal);

  /// P(voice), for the audiobook classifier (`TrackExtras.voiceScore`).
  double get voiceScore => MoodVector.voiceScore(headProbs);

  /// Musicality, for the audiobook classifier (`TrackExtras.musicality`).
  double get musicality => MoodVector.musicality(headProbs);

  /// `voiceScore · (1 − musicality)`.
  double get voiceWithoutMusic => MoodVector.voiceWithoutMusic(headProbs);

  /// Positive probability of binary head [head] (manifest id, e.g. `mood_sad`).
  double probability(String head) => headProbs[MoodVector.indexOf(head)];

  /// Probability of mood/theme tag number [i] (manifest order).
  double themeProbability(int i) => headProbs[MoodVector.themeOffset + RangeError.checkValidIndex(i, this, 'i', 56)];

  /// The same embedding with the style vector projected by [projector] (or cleared when null).
  TrackEmbedding withStyle(StyleProjector? projector) => TrackEmbedding(
    backbone: backbone,
    headProbs: headProbs,
    style: projector?.project(backbone),
    valence: valence,
    arousal: arousal,
    modelVer: modelVer,
  );

  /// Vectors for the recommender. Without a style vector, `style` is empty: `cosine` of empty vectors is 0, so
  /// `sim = α·cos(mood)` — the same ordering as mood-only similarity.
  TrackVectors toVectors() =>
      TrackVectors(mood: mood, style: style ?? Float32List(0), valence: valence, arousal: arousal);

  /// float16 blobs for the `embedding` table.
  ({Uint8List backbone, Uint8List mood, Uint8List style}) toBlobs() => (
    backbone: Float16.encode(backbone),
    mood: Float16.encode(headProbs),
    style: style == null ? Uint8List(0) : Float16.encode(style!),
  );
}
