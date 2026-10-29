import 'dart:math' as math;
import 'dart:typed_data';

import 'package:oxwald_ml/oxwald_ml.dart';
import 'package:test/test.dart';

void main() {
  List<List<double>> samples(int n, int d, {int seed = 3}) {
    final r = math.Random(seed);
    // Low-rank structure plus noise, so the top components are well separated.
    final basis = [for (var k = 0; k < 6; k++) List<double>.generate(d, (_) => r.nextDouble() * 2 - 1)];
    return [
      for (var i = 0; i < n; i++)
        List<double>.generate(d, (j) {
          var v = 0.01 * (r.nextDouble() - 0.5);
          for (var k = 0; k < 6; k++) {
            v += basis[k][j] * math.sin(i * (k + 1) * 0.7) * (6 - k);
          }
          return v;
        }),
    ];
  }

  test('fits 1280 → 64 on library backbones and is deterministic', () {
    final s = samples(120, 1280);
    final p = StyleProjector.fitFromBackbones(s);
    expect(p.inputDims, 1280);
    expect(p.outputDims, StyleProjector.defaultDims);
    final y = p.project(s.first);
    expect(y, hasLength(64));
    expect(p.pca.explainedVariance, greaterThan(0.99));
    expect(StyleProjector.fitFromBackbones(s).project(s[5]), p.project(s[5]));
  });

  test('serializes exactly', () {
    final s = samples(30, 40);
    final p = StyleProjector.fitFromBackbones(s, dims: 5, random: math.Random(1), maxSamples: 20, iterations: 10);
    final bytes = p.toBytes();
    expect(bytes.length, 24 + 8 * (40 + 5 + 5 * 40));
    final q = StyleProjector.fromBytes(bytes);
    expect(q.inputDims, 40);
    expect(q.outputDims, 5);
    expect(q.pca.explainedVariance, p.pca.explainedVariance);
    expect(q.project(s[3]), p.project(s[3]));
    expect(q.pca.eigenvalues, p.pca.eigenvalues);
  });

  test('rejects bad input', () {
    expect(() => StyleProjector.fitFromBackbones([List.filled(4, 0.0)]), throwsArgumentError);
    final good = StyleProjector.fitFromBackbones(samples(6, 10), dims: 2).toBytes();
    expect(() => StyleProjector.fromBytes(Uint8List(10)), throwsFormatException);
    expect(() => StyleProjector.fromBytes(Uint8List.fromList(good)..[0] = 0), throwsFormatException);
    expect(() => StyleProjector.fromBytes(Uint8List.fromList(good)..[4] = 9), throwsFormatException);
    expect(() => StyleProjector.fromBytes(Uint8List.sublistView(good, 0, good.length - 8)), throwsFormatException);
    expect(() => StyleProjector.fromBytes(Uint8List.fromList(good)..[12] = 20), throwsFormatException); // k > d
  });
}
