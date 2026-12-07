import 'dart:math' as math;
import 'dart:typed_data';

/// Per-track embeddings used by the recommender (§7.1 step 6).
///
/// * [mood] — concatenated head outputs (≈70 dims: binary mood heads + 56
///   MTG-Jamendo mood/theme tags);
/// * [style] — 1280-d EffNet backbone embedding projected to 64 dims by [Pca];
/// * [valence], [arousal] — DEAM regression (1…9 scale), not part of [sim].
class TrackVectors {
  TrackVectors({required this.mood, required this.style, this.valence = 5, this.arousal = 5});

  /// Convenience constructor from plain lists.
  factory TrackVectors.of(List<double> mood, List<double> style, {double valence = 5, double arousal = 5}) =>
      TrackVectors(
        mood: Float32List.fromList(mood),
        style: Float32List.fromList(style),
        valence: valence,
        arousal: arousal,
      );

  final Float32List mood;
  final Float32List style;
  final double valence;
  final double arousal;

  /// False when any component is NaN / Inf (such vectors must never reach similarity or rankings).
  bool get isFinite {
    if (!valence.isFinite || !arousal.isFinite) return false;
    for (final x in mood) {
      if (!x.isFinite) return false;
    }
    for (final x in style) {
      if (!x.isFinite) return false;
    }
    return true;
  }

  /// Total dimensionality (mood + style).
  int get dims => mood.length + style.length;
}

/// Default α of `sim` («Похожесть: по настроению ↔ по звучанию»).
const double defaultMoodWeight = 0.75;

/// Euclidean norm.
double norm(List<double> v) {
  var s = 0.0;
  for (var i = 0; i < v.length; i++) {
    s += v[i] * v[i];
  }
  return math.sqrt(s);
}

/// Cosine similarity in [-1, 1]; 0 when either vector is zero. Vectors of
/// different length are compared over the common prefix.
double cosine(List<double> a, List<double> b) {
  final n = math.min(a.length, b.length);
  var dot = 0.0, na = 0.0, nb = 0.0;
  for (var i = 0; i < n; i++) {
    final x = a[i], y = b[i];
    dot += x * y;
    na += x * x;
    nb += y * y;
  }
  if (na == 0 || nb == 0) return 0;
  return (dot / math.sqrt(na * nb)).clamp(-1.0, 1.0);
}

/// `sim(a, b) = α·cos(mood) + (1 − α)·cos(style)`, in [-1, 1].
double similarity(TrackVectors a, TrackVectors b, {double alpha = defaultMoodWeight}) {
  checkMoodWeight(alpha);
  return alpha * cosine(a.mood, b.mood) + (1 - alpha) * cosine(a.style, b.style);
}

/// `1 − sim`, in [0, 2].
double distance(TrackVectors a, TrackVectors b, {double alpha = defaultMoodWeight}) =>
    1 - similarity(a, b, alpha: alpha);

/// Multi-seed target (§8.1): `0.5·max_s sim(c, s) + 0.5·mean_s sim(c, s)`.
/// 0 when there are no seeds.
double multiSeedScore(TrackVectors c, List<TrackVectors> seeds, {double alpha = defaultMoodWeight}) {
  if (seeds.isEmpty) return 0;
  return combineSeedSims([for (final s in seeds) similarity(c, s, alpha: alpha)]);
}

/// `0.5·max + 0.5·mean` of per-seed similarities; 0 for an empty list.
double combineSeedSims(List<double> sims) {
  if (sims.isEmpty) return 0;
  var mx = sims.first, sum = 0.0;
  for (final s in sims) {
    if (s > mx) mx = s;
    sum += s;
  }
  return 0.5 * mx + 0.5 * sum / sims.length;
}

/// Throws [RangeError] unless α is in [0, 1].
void checkMoodWeight(double alpha) {
  if (!(alpha >= 0 && alpha <= 1)) throw RangeError.range(alpha, 0, 1, 'alpha');
}
