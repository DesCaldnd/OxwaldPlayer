import 'dart:math' as math;
import 'dart:typed_data';

/// A binary head and the class read as its positive probability.
typedef BinaryHead = ({String head, String positive});

/// Layout and fixed normalization of the mood vector (spec §7.1 step 6).
///
/// Raw head probabilities ([rawLength] = 65, stored in `embedding.mood` as float16):
///
/// | index | value |
/// |---|---|
/// | 0–8 | P(positive class) of the binary heads, in [binaryHeads] order: happy, sad, relaxed, aggressive, party, danceable, acoustic, electronic, voice |
/// | 9–64 | the 56 MTG-Jamendo mood/theme sigmoids, in manifest order (action … uplifting) |
///
/// Normalized mood vector ([length] = 67, what similarity uses; built by [normalize]):
///
/// | index | value | range |
/// |---|---|---|
/// | 0–8 | `2p − 1` (0 at the decision boundary) | [−1, 1] |
/// | 9–64 | `0.4 · clamp(log10(56·p) / 1.5, −1, 1)` (0 at the uniform prior p = 1/56, ±1 at ×/÷ 31.6) | [−0.4, 0.4] |
/// | 65 | `1.5 · clamp((valence − 5) / 4, −1, 1)` (DEAM 1…9) | [−1.5, 1.5] |
/// | 66 | `1.5 · clamp((arousal − 5) / 4, −1, 1)` | [−1.5, 1.5] |
///
/// The constants are fixed (no library statistics), so vectors are stable across rescans and comparable between
/// libraries. Rationale: probabilities are all ≥ 0, so without centring every cosine would be close to 1; the
/// multilabel sigmoids are small (rare tags), so they are centred on a log scale; the 56-tag block is scaled by
/// √(9/56) ≈ 0.4 so it weighs about as much as the 9 binary heads, and valence/arousal (the most direct mood
/// coordinates, only 2 dims) by 1.5.
abstract final class MoodVector {
  /// Binary heads by manifest id and positive class label.
  static const List<BinaryHead> binaryHeads = [
    (head: 'mood_happy', positive: 'happy'),
    (head: 'mood_sad', positive: 'sad'),
    (head: 'mood_relaxed', positive: 'relaxed'),
    (head: 'mood_aggressive', positive: 'aggressive'),
    (head: 'mood_party', positive: 'party'),
    (head: 'danceability', positive: 'danceable'),
    (head: 'mood_acoustic', positive: 'acoustic'),
    (head: 'mood_electronic', positive: 'electronic'),
    (head: 'voice_instrumental', positive: 'voice'),
  ];

  /// Manifest id of the multilabel mood/theme head.
  static const String themeHead = 'mtg_jamendo_moodtheme';
  static const int themeCount = 56;

  /// Offset of the mood/theme block.
  static const int themeOffset = 9;
  static const int rawLength = themeOffset + themeCount;
  static const int valenceIndex = rawLength;
  static const int arousalIndex = rawLength + 1;
  static const int length = rawLength + 2;

  static const double themeWeight = 0.4;
  static const double themeLogSpan = 1.5;
  static const double avWeight = 1.5;

  /// Heads whose positive probability means "music is clearly present" (see [musicality]).
  static const List<int> musicalityIndices = [4, 5, 7, 3]; // party, danceable, electronic, aggressive

  /// Index of a binary head's positive probability in the raw/normalized vector.
  static int indexOf(String head) {
    for (var i = 0; i < binaryHeads.length; i++) {
      if (binaryHeads[i].head == head) return i;
    }
    throw ArgumentError.value(head, 'head', 'not a binary mood head');
  }

  /// Valence or arousal on the DEAM 1…9 scale → [−1, 1].
  static double av01(double v) => ((v - 5) / 4).clamp(-1.0, 1.0);

  /// Normalized mood vector ([length]) from raw head probabilities ([rawLength]) and DEAM valence/arousal (1…9).
  static Float32List normalize(List<double> raw, double valence, double arousal) {
    if (raw.length != rawLength) throw ArgumentError('expected $rawLength head probabilities, got ${raw.length}');
    final out = Float32List(length);
    for (var i = 0; i < themeOffset; i++) {
      out[i] = 2 * raw[i] - 1;
    }
    for (var i = themeOffset; i < rawLength; i++) {
      final p = math.max(raw[i], 1e-6);
      out[i] = themeWeight * (math.log(themeCount * p) / math.ln10 / themeLogSpan).clamp(-1.0, 1.0);
    }
    out[valenceIndex] = avWeight * av01(valence);
    out[arousalIndex] = avWeight * av01(arousal);
    return out;
  }

  /// P(voice) of the voice_instrumental head (audiobook classifier `TrackExtras.voiceScore`).
  static double voiceScore(List<double> raw) => raw[8];

  /// "Musicality" in [0, 1] (`TrackExtras.musicality`): `max(P(party), P(danceable), P(electronic),
  /// P(aggressive))`. Speech scores low on all four, while almost any music is high on at least one; acoustic and
  /// mood heads are not used because calm speech and calm music look alike to them.
  static double musicality(List<double> raw) {
    var m = 0.0;
    for (final i in musicalityIndices) {
      m = math.max(m, raw[i]);
    }
    return m;
  }

  /// "Voice without music" in [0, 1]: `voiceScore · (1 − musicality)`.
  static double voiceWithoutMusic(List<double> raw) => voiceScore(raw) * (1 - musicality(raw));
}
