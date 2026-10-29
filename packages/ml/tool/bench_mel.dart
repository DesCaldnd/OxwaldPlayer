// Benchmarks the log-mel front-end (native vs pure Dart) on 10 s of audio, plus resampling of a
// 10 s 44.1 kHz stereo fragment. Run from packages/ml after building the native library:
//   dart run tool/bench_mel.dart
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:oxwald_ml/oxwald_ml.dart';

double medianMs(void Function() fn, int runs) {
  fn(); // warm-up
  final t = <double>[];
  for (var i = 0; i < runs; i++) {
    final sw = Stopwatch()..start();
    fn();
    t.add(sw.elapsedMicroseconds / 1000);
  }
  t.sort();
  return t[t.length ~/ 2];
}

void main() {
  final rng = math.Random(1);
  final sig = Float32List.fromList([
    for (var i = 0; i < 160000; i++)
      0.3 * math.sin(2 * math.pi * 220 * i / 16000) + 0.05 * (rng.nextDouble() * 2 - 1),
  ]);
  final pcm = Float32List(441000 * 2);
  for (var i = 0; i < pcm.length; i++) {
    pcm[i] = sig[(i ~/ 2) * 16000 ~/ 44100];
  }
  final frontends = <MelFrontend>[?NativeMelFrontend.tryLoad(), const DartMelFrontend()];
  for (final fe in frontends) {
    final mel = medianMs(() => fe.logMel(sig), 30);
    final melOut = fe.logMel(sig);
    final patches = medianMs(() => fe.patches(melOut, PatchSpec.effnet), 30);
    final rs = medianMs(() => fe.toMono16k(pcm, sampleRate: 44100, channels: 2), 5);
    print(
      '${fe.backend.padRight(6)}: logMel 10 s (${melOut.length ~/ 96} frames) ${mel.toStringAsFixed(2)} ms | '
      'effnet patches ${patches.toStringAsFixed(2)} ms | resample 10 s 44.1k stereo ${rs.toStringAsFixed(1)} ms',
    );
  }
}
