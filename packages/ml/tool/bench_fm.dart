// FM training benchmark (host): 50k samples (realistic sparse context + 32-dim track embedding + track bucket),
// rank 16, 5 epochs, native vs pure Dart.  Run from packages/ml: dart run tool/bench_fm.dart [rows] [epochs]
// ignore_for_file: avoid_print
import 'dart:math' as math;

import 'package:oxwald_ml/oxwald_ml.dart';

void main(List<String> args) {
  final rows = args.isNotEmpty ? int.parse(args[0]) : 50000;
  final epochs = args.length > 1 ? int.parse(args[1]) : 5;
  const layout = FmFeatureLayout(trackBuckets: 1024);
  final rng = math.Random(1);
  double gauss() => math.sqrt(-2 * math.log(rng.nextDouble() + 1e-12)) * math.cos(2 * math.pi * rng.nextDouble());
  final b = FmBatchBuilder();
  for (var r = 0; r < rows; r++) {
    // 8 active one-hots + 4 cyclic values, as ContextFeatures.encode produces.
    final ctx = List<double>.filled(44, 0);
    final part = rng.nextInt(4), hour = rng.nextDouble() * 24, doy = rng.nextDouble() * 365;
    for (final i in [
      part,
      6 + rng.nextInt(4),
      10 + rng.nextInt(4),
      16 + rng.nextInt(7),
      23 + rng.nextInt(6),
      29 + rng.nextInt(3),
      32 + rng.nextInt(7),
      39 + rng.nextInt(5),
    ]) {
      ctx[i] = 1;
    }
    ctx[4] = math.sin(2 * math.pi * hour / 24);
    ctx[5] = math.cos(2 * math.pi * hour / 24);
    ctx[14] = math.sin(2 * math.pi * doy / 365);
    ctx[15] = math.cos(2 * math.pi * doy / 365);
    final track = [for (var d = 0; d < 32; d++) 0.5 * gauss()];
    var z = (part >= 2 ? track[0] : -track[0]) + ctx[4] * track[1];
    if (rng.nextDouble() < 0.1) z = -z;
    b.add(layout.encode(ctx, track, trackId: rng.nextInt(5000)), label: z > 0 ? 1 : 0);
  }
  final batch = b.build();
  print('$rows rows, nnz/row ${(batch.indices.length / rows).toStringAsFixed(1)}, rank 16, $epochs epochs');
  for (final preferNative in [true, false]) {
    final fm = FactorizationMachine.create(layout.nFeatures, seed: 1, preferNative: preferNative)
      ..hyperParams = FmHyperParams(epochs: epochs, seed: 1);
    final sw = Stopwatch()..start();
    final losses = fm.train(batch);
    final trainMs = sw.elapsedMilliseconds;
    sw.reset();
    final p = fm.predict(batch);
    final predMs = sw.elapsedMilliseconds;
    print(
      '${fm.backend.padRight(6)}: train $trainMs ms, predict $predMs ms, loss ${losses.first.toStringAsFixed(4)}'
      ' -> ${losses.last.toStringAsFixed(4)}, train AUC ${rocAuc(p, batch.labels).toStringAsFixed(4)}',
    );
    fm.dispose();
  }
}
