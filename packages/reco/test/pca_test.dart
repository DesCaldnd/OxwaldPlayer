import 'dart:math' as math;
import 'dart:typed_data';

import 'package:oxwald_reco/oxwald_reco.dart';
import 'package:test/test.dart';

/// Random orthonormal basis (rows) of R^d.
List<Float64List> randomBasis(math.Random r, int d) {
  final out = <Float64List>[];
  while (out.length < d) {
    final v = Float64List.fromList([for (var i = 0; i < d; i++) r.nextDouble() * 2 - 1]);
    for (final b in out) {
      var dot = 0.0;
      for (var i = 0; i < d; i++) {
        dot += v[i] * b[i];
      }
      for (var i = 0; i < d; i++) {
        v[i] -= dot * b[i];
      }
    }
    final n = norm(v);
    for (var i = 0; i < d; i++) {
      v[i] /= n;
    }
    out.add(v);
  }
  return out;
}

double gauss(math.Random r) => math.sqrt(-2 * math.log(1 - r.nextDouble())) * math.cos(2 * math.pi * r.nextDouble());

/// Samples `mean + Σ sd_i·z_i·axis_i`.
List<List<double>> synth(math.Random r, List<Float64List> axes, List<double> sds, int n, List<double> mean) {
  final d = mean.length;
  return [
    for (var s = 0; s < n; s++)
      () {
        final x = List<double>.of(mean);
        for (var a = 0; a < sds.length; a++) {
          final z = gauss(r) * sds[a];
          for (var i = 0; i < d; i++) {
            x[i] += z * axes[a][i];
          }
        }
        return x;
      }(),
  ];
}

double absCos(List<double> a, List<double> b) => cosine(a, b).abs();

void main() {
  test('recovers known principal axes and variances (covariance path)', () {
    final r = math.Random(42);
    const d = 24;
    final axes = randomBasis(r, d);
    final sds = [10.0, 6.0, 3.0, 1.0, ...List.filled(d - 4, 0.1)];
    final mean = [for (var i = 0; i < d; i++) i.toDouble()];
    final data = synth(r, axes, sds, 3000, mean);
    final pca = Pca.fit(data, 4);
    expect(pca.inputDims, d);
    expect(pca.outputDims, 4);
    for (var c = 0; c < 4; c++) {
      expect(absCos(pca.component(c), axes[c]), greaterThan(0.995), reason: 'component $c');
      expect(pca.eigenvalues[c], closeTo(sds[c] * sds[c], sds[c] * sds[c] * 0.1));
    }
    for (var i = 0; i < d; i++) {
      expect(pca.mean[i], closeTo(mean[i], 0.6));
    }
    expect(pca.explainedVariance, greaterThan(0.98));
    // Orthonormal rows; sign convention: largest |coord| positive.
    for (var a = 0; a < 4; a++) {
      final ca = pca.component(a);
      expect(norm(ca), closeTo(1, 1e-9));
      var best = 0.0;
      for (final x in ca) {
        if (x.abs() > best.abs()) best = x;
      }
      expect(best, greaterThan(0));
      for (var b = a + 1; b < 4; b++) {
        expect(cosine(ca, pca.component(b)).abs(), lessThan(1e-8));
      }
    }
    // Projection: the mean maps to 0, a step along axis 0 to (±step, 0, …).
    expect(pca.project(pca.mean).every((x) => x.abs() < 1e-4), isTrue);
    final p = pca.project([for (var i = 0; i < d; i++) pca.mean[i] + 2 * pca.component(0)[i]]);
    expect(p[0], closeTo(2, 1e-4));
    expect(p[1].abs(), lessThan(1e-4));
    expect(() => pca.project([1, 2]), throwsArgumentError);
  });

  test('Gram path (fewer samples than dims) finds the same axes', () {
    final r = math.Random(7);
    const d = 200;
    final axes = randomBasis(r, d).sublist(0, 3);
    final data = synth(r, axes, [8, 4, 2], 60, List.filled(d, 0.5));
    final pca = Pca.fit(data, 3);
    for (var c = 0; c < 3; c++) {
      expect(absCos(pca.component(c), axes[c]), greaterThan(0.97), reason: 'component $c');
    }
    expect(pca.explainedVariance, closeTo(1, 1e-6));
  });

  test('k above the sample rank completes an orthonormal basis', () {
    final data = <List<double>>[
      [1.0, 0, 0, 0, 0],
      [-1.0, 0, 0, 0, 0],
      [0.0, 2, 0, 0, 0],
    ];
    final pca = Pca.fit(data, 5);
    expect(pca.eigenvalues[0], greaterThan(0));
    expect(pca.eigenvalues.sublist(2).every((v) => v.abs() < 1e-9), isTrue);
    for (var a = 0; a < 5; a++) {
      expect(norm(pca.component(a)), closeTo(1, 1e-9));
      for (var b = a + 1; b < 5; b++) {
        expect(cosine(pca.component(a), pca.component(b)).abs(), lessThan(1e-8));
      }
    }
  });

  test('deterministic, and subsampling is bounded', () {
    final r = math.Random(1);
    final axes = randomBasis(r, 10);
    final data = synth(r, axes, [5, 2, 1, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5], 500, List.filled(10, 0));
    final a = Pca.fit(data, 3);
    final b = Pca.fit(data, 3);
    expect(a.components, b.components);
    final s1 = Pca.fit(data, 3, maxSamples: 100, random: math.Random(3));
    final s2 = Pca.fit(data, 3, maxSamples: 100, random: math.Random(3));
    expect(s1.components, s2.components);
    expect(absCos(s1.component(0), axes[0]), greaterThan(0.97));
    final even = Pca.fit(data, 3, maxSamples: 100);
    expect(absCos(even.component(0), axes[0]), greaterThan(0.97));
  });

  test('constant data: zero variance, explained 0', () {
    final pca = Pca.fit([
      [1.0, 1],
      [1.0, 1],
    ], 1);
    expect(pca.explainedVariance, 0);
    expect(pca.eigenvalues[0], 0);
    final single = Pca.fit([
      [3.0, 4],
    ], 2);
    expect(single.mean, [3, 4]);
  });

  test('argument checks', () {
    expect(() => Pca.fit([], 1), throwsArgumentError);
    expect(
      () => Pca.fit([
        [1.0],
        [1.0, 2],
      ], 1),
      throwsArgumentError,
    );
    expect(
      () => Pca.fit([
        [1.0, 2],
      ], 3),
      throwsRangeError,
    );
    expect(
      () => Pca(mean: Float64List(3), components: Float64List(5), eigenvalues: Float64List(2)),
      throwsArgumentError,
    );
    expect(Pca(mean: Float64List(2), components: Float64List(2), eigenvalues: Float64List(1)).explainedVariance, isNaN);
    expect(() => symmetricTopEigen(Float64List(4), 2, 3), throwsRangeError);
  });

  test('jacobiEigen on a known matrix', () {
    // [[2,1],[1,2]] → 3 (1,1)/√2, 1 (1,−1)/√2.
    final e = jacobiEigen(Float64List.fromList([2, 1, 1, 2]), 2);
    expect(e.values[0], closeTo(3, 1e-12));
    expect(e.values[1], closeTo(1, 1e-12));
    expect(e.vectors[0].abs(), closeTo(math.sqrt1_2, 1e-12));
    final diag = jacobiEigen(Float64List.fromList([1, 0, 0, 5]), 2);
    expect(diag.values, [5, 1]);
  });

  test('symmetricTopEigen full rank equals Jacobi', () {
    final r = math.Random(11);
    const m = 6;
    final a = Float64List(m * m);
    for (var i = 0; i < m; i++) {
      for (var j = i; j < m; j++) {
        final v = r.nextDouble();
        a[i * m + j] = v;
        a[j * m + i] = v;
      }
    }
    final top = symmetricTopEigen(a, m, m, iterations: 200);
    final full = jacobiEigen(a, m);
    for (var i = 0; i < m; i++) {
      expect(top.values[i], closeTo(full.values[i], 1e-8));
    }
  });
}
