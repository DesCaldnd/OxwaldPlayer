import 'dart:typed_data';

import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_library/oxwald_library.dart';

/// Mood features for the «По настроению» autoplaylists.
abstract interface class MoodProfileSource {
  /// Track id → mood profile, for analyzed tracks.
  Future<Map<int, MoodProfile>> load();
}

/// Where the positive-class probability of each binary head sits in the
/// decoded `embedding.mood` vector. The ml package owns that layout; a null
/// index means the head is not stored.
class MoodHeadLayout {
  const MoodHeadLayout({this.relaxed, this.sad, this.happy, this.aggressive, this.party});

  final int? relaxed;
  final int? sad;
  final int? happy;
  final int? aggressive;
  final int? party;
}

/// [MoodProfileSource] over the `embedding` table: valence/arousal come from
/// their columns, head probabilities from the float16 mood blob via
/// [layout] (no layout → valence/arousal only).
class EmbeddingMoodSource implements MoodProfileSource {
  EmbeddingMoodSource(this.db, {this.layout, this.modelVer});

  final OxwaldDatabase db;
  final MoodHeadLayout? layout;

  /// Only embeddings of this model version; null = any.
  final String? modelVer;

  @override
  Future<Map<int, MoodProfile>> load() async {
    final out = <int, MoodProfile>{};
    for (final r in await db.embeddingsDao.all(modelVer: modelVer)) {
      final l = layout;
      if (l == null) {
        out[r.trackId] = MoodProfile(valence: r.valence, arousal: r.arousal);
        continue;
      }
      final v = decodeFloat16Le(r.mood);
      double? at(int? i) => i != null && i >= 0 && i < v.length ? v[i] : null;
      out[r.trackId] = MoodProfile(
        valence: r.valence,
        arousal: r.arousal,
        relaxed: at(l.relaxed),
        sad: at(l.sad),
        happy: at(l.happy),
        aggressive: at(l.aggressive),
        party: at(l.party),
      );
    }
    return out;
  }
}

/// Decodes a little-endian IEEE 754 half-precision blob (a trailing odd byte
/// is ignored).
Float32List decodeFloat16Le(Uint8List bytes) {
  final n = bytes.length ~/ 2;
  final out = Float32List(n);
  for (var i = 0; i < n; i++) {
    out[i] = halfToDouble(bytes[2 * i] | bytes[2 * i + 1] << 8);
  }
  return out;
}

/// One float16 bit pattern → double.
double halfToDouble(int h) {
  final sign = (h & 0x8000) != 0 ? -1.0 : 1.0;
  final exp = (h >> 10) & 0x1F;
  final frac = h & 0x3FF;
  if (exp == 0) return sign * frac * 5.960464477539063e-8; // subnormal: frac · 2^-24
  if (exp == 0x1F) return frac == 0 ? sign * double.infinity : double.nan;
  return sign * (1 + frac / 1024) * _pow2(exp - 15);
}

double _pow2(int e) => e >= 0 ? (1 << e).toDouble() : 1 / (1 << -e);
