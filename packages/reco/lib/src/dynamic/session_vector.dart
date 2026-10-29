import 'dart:typed_data';

import 'package:oxwald_core/oxwald_core.dart';

import '../vectors.dart';

/// Session vector (§8.1): the average of the (L2-normalized) embeddings of
/// tracks counted-listened in this session. [sessionEvents] are the play
/// events of the current session; uncounted plays and tracks without
/// [vectors] are skipped. Null when nothing contributes.
TrackVectors? sessionVectorOf(Iterable<PlayEvent> sessionEvents, Map<int, TrackVectors> vectors) => meanTrackVectors([
  for (final e in sessionEvents)
    if (e.counted) ?vectors[e.trackId],
]);

/// Equal-weight mean of [items]: mood and style are L2-normalized before
/// averaging (zero vectors contribute nothing to them), valence/arousal are
/// plain means. Null for an empty input.
TrackVectors? meanTrackVectors(Iterable<TrackVectors> items) {
  final list = items.toList();
  if (list.isEmpty) return null;
  Float32List mean(Float32List Function(TrackVectors) part) {
    final acc = Float64List(part(list.first).length);
    for (final v in list) {
      final p = part(v);
      final n = norm(p);
      if (n == 0) continue;
      for (var i = 0; i < acc.length && i < p.length; i++) {
        acc[i] += p[i] / n;
      }
    }
    return Float32List.fromList([for (final x in acc) x / list.length]);
  }

  var val = 0.0, aro = 0.0;
  for (final v in list) {
    val += v.valence;
    aro += v.arousal;
  }
  return TrackVectors(
    mood: mean((v) => v.mood),
    style: mean((v) => v.style),
    valence: val / list.length,
    arousal: aro / list.length,
  );
}
