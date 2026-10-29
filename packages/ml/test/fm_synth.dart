import 'dart:math' as math;

import 'package:oxwald_ml/oxwald_ml.dart';

/// One synthetic play event.
typedef SynthEvent = ({List<double> context, List<double> track, double label, int trackId});

/// Context: dayPart one-hot (0..3), hour sin/cos (4, 5), place one-hot (32..38) of a 44-dim vector; track: 32 dims
/// N(0, 0.5²). Finished iff `(dayPart ∈ {day, evening} ? e0 : −e0) + hourSin · e1 > 0` — only context × track
/// interactions carry signal (like native/tests/fm_synth.h). [noise] flips labels with that probability.
List<SynthEvent> synthEvents(int n, int seed, {double noise = 0, int tracks = 200}) {
  final rng = math.Random(seed);
  double gauss() => math.sqrt(-2 * math.log(rng.nextDouble() + 1e-12)) * math.cos(2 * math.pi * rng.nextDouble());
  final out = <SynthEvent>[];
  for (var r = 0; r < n; r++) {
    final part = rng.nextInt(4);
    final hour = rng.nextDouble() * 24;
    final ctx = List<double>.filled(44, 0);
    ctx[part] = 1;
    ctx[4] = math.sin(2 * math.pi * hour / 24);
    ctx[5] = math.cos(2 * math.pi * hour / 24);
    ctx[32 + rng.nextInt(7)] = 1;
    final track = [for (var d = 0; d < 32; d++) 0.5 * gauss()];
    final z = (part >= 2 ? track[0] : -track[0]) + ctx[4] * track[1];
    var label = z > 0;
    if (noise > 0 && rng.nextDouble() < noise) label = !label;
    out.add((context: ctx, track: track, label: label ? 1.0 : 0.0, trackId: rng.nextInt(tracks)));
  }
  return out;
}

FmBatch synthBatch(List<SynthEvent> events, {FmFeatureLayout layout = const FmFeatureLayout()}) {
  final b = FmBatchBuilder();
  for (final e in events) {
    b.add(layout.encode(e.context, e.track, trackId: e.trackId), label: e.label);
  }
  return b.build();
}

double maxAbsDiff(List<double> a, List<double> b) {
  var m = 0.0;
  for (var i = 0; i < a.length; i++) {
    m = math.max(m, (a[i] - b[i]).abs());
  }
  return m;
}
