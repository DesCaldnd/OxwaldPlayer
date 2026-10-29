import 'dart:math' as math;
import 'dart:typed_data';

/// Linear projection `y = W·(x − mean)` learned by PCA (§7.1 step 6: the
/// 1280-d EffNet embedding → 64-d «style» vector).
///
/// [fit] is deterministic: it uses the covariance matrix (or the Gram matrix
/// when there are fewer samples than dimensions), block power (subspace)
/// iteration from a fixed start, a Rayleigh–Ritz step solved by Jacobi
/// rotations, and a sign convention (the largest-magnitude coordinate of each
/// component is positive).
class Pca {
  Pca({required this.mean, required this.components, required this.eigenvalues, this.explainedVariance = double.nan})
    : inputDims = mean.length,
      outputDims = eigenvalues.length {
    if (components.length != inputDims * outputDims) {
      throw ArgumentError('components must be ${outputDims}x$inputDims');
    }
  }

  final int inputDims, outputDims;

  /// Mean of the sample, [inputDims].
  final Float64List mean;

  /// Row-major `outputDims × inputDims`, orthonormal rows, by decreasing variance.
  final Float64List components;

  /// Variance along each component, decreasing.
  final Float64List eigenvalues;

  /// Component [i] as a vector.
  Float64List component(int i) => Float64List.sublistView(components, i * inputDims, (i + 1) * inputDims);

  /// Projects [x] (length [inputDims]).
  Float32List project(List<double> x) {
    if (x.length != inputDims) throw ArgumentError('expected $inputDims dims, got ${x.length}');
    final out = Float32List(outputDims);
    for (var c = 0; c < outputDims; c++) {
      var s = 0.0;
      final o = c * inputDims;
      for (var i = 0; i < inputDims; i++) {
        s += components[o + i] * (x[i] - mean[i]);
      }
      out[c] = s;
    }
    return out;
  }

  /// Share of the total sample variance captured by the components (0..1);
  /// set by [fit], NaN for a hand-built projection.
  final double explainedVariance;

  /// Fits [k] components on [samples] (each of equal length `d`).
  ///
  /// When there are more than [maxSamples] samples, a subset is drawn with
  /// [random] (or evenly spaced when [random] is null), keeping the cost
  /// bounded for a whole library. [iterations] of subspace iteration are
  /// run (more = more precise for close eigenvalues).
  static Pca fit(List<List<double>> samples, int k, {int maxSamples = 2000, int iterations = 30, math.Random? random}) {
    if (samples.isEmpty) throw ArgumentError('no samples');
    final d = samples.first.length;
    for (final s in samples) {
      if (s.length != d) throw ArgumentError('samples differ in length');
    }
    if (k <= 0 || k > d) throw RangeError.range(k, 1, d, 'k');
    final rows = _subsample(samples, maxSamples, random);
    final n = rows.length;
    final mean = Float64List(d);
    for (final r in rows) {
      for (var i = 0; i < d; i++) {
        mean[i] += r[i];
      }
    }
    for (var i = 0; i < d; i++) {
      mean[i] /= n;
    }
    // Centered data, row-major n × d.
    final x = Float64List(n * d);
    for (var r = 0; r < n; r++) {
      for (var i = 0; i < d; i++) {
        x[r * d + i] = rows[r][i] - mean[i];
      }
    }
    final denom = n > 1 ? n - 1 : 1;
    final useGram = n < d;
    final m = useGram ? n : d;
    final mat = useGram ? _gram(x, n, d) : _covariance(x, n, d);
    for (var i = 0; i < mat.length; i++) {
      mat[i] /= denom;
    }
    var trace = 0.0;
    for (var i = 0; i < m; i++) {
      trace += mat[i * m + i];
    }
    final kk = math.min(k, m);
    final eig = symmetricTopEigen(mat, m, kk, iterations: iterations);
    final comps = Float64List(k * d);
    final values = Float64List(k);
    var valid = 0;
    for (var c = 0; c < kk; c++) {
      final lambda = math.max(0.0, eig.values[c]);
      // Gram eigenvectors with ~0 eigenvalue lie outside the sample span.
      if (useGram && lambda <= 1e-12 * trace) break;
      values[c] = lambda;
      valid++;
      if (useGram) {
        // v = Xᵀu / ‖Xᵀu‖.
        final v = Float64List(d);
        for (var r = 0; r < n; r++) {
          final u = eig.vectors[c * m + r];
          if (u == 0) continue;
          for (var i = 0; i < d; i++) {
            v[i] += u * x[r * d + i];
          }
        }
        _normalize(v);
        comps.setRange(c * d, (c + 1) * d, v);
      } else {
        comps.setRange(c * d, (c + 1) * d, Float64List.sublistView(eig.vectors, c * m, (c + 1) * m));
      }
    }
    // Components beyond the sample rank (only with the Gram path): complete
    // the basis deterministically with zero-variance orthonormal directions.
    _completeBasis(comps, valid, k, d);
    for (var c = 0; c < k; c++) {
      _fixSign(comps, c * d, d);
    }
    var captured = 0.0;
    for (final v in values) {
      captured += v;
    }
    return Pca(
      mean: mean,
      components: comps,
      eigenvalues: values,
      explainedVariance: trace > 0 ? (captured / trace).clamp(0.0, 1.0) : 0,
    );
  }

  static List<List<double>> _subsample(List<List<double>> s, int maxSamples, math.Random? random) {
    if (maxSamples <= 0 || s.length <= maxSamples) return s;
    if (random == null) {
      return [for (var i = 0; i < maxSamples; i++) s[(i * s.length) ~/ maxSamples]];
    }
    final idx = List<int>.generate(s.length, (i) => i);
    for (var i = 0; i < maxSamples; i++) {
      final j = i + random.nextInt(s.length - i);
      final t = idx[i];
      idx[i] = idx[j];
      idx[j] = t;
    }
    final pick = idx.sublist(0, maxSamples)..sort();
    return [for (final i in pick) s[i]];
  }

  static Float64List _covariance(Float64List x, int n, int d) {
    // Transpose so each feature column is contiguous, then C_ij = <col_i, col_j>.
    final t = Float64List(d * n);
    for (var r = 0; r < n; r++) {
      for (var i = 0; i < d; i++) {
        t[i * n + r] = x[r * d + i];
      }
    }
    final c = Float64List(d * d);
    for (var i = 0; i < d; i++) {
      for (var j = i; j < d; j++) {
        final v = _dot(t, i * n, t, j * n, n);
        c[i * d + j] = v;
        c[j * d + i] = v;
      }
    }
    return c;
  }

  static Float64List _gram(Float64List x, int n, int d) {
    final g = Float64List(n * n);
    for (var a = 0; a < n; a++) {
      for (var b = a; b < n; b++) {
        final s = _dot(x, a * d, x, b * d, d);
        g[a * n + b] = s;
        g[b * n + a] = s;
      }
    }
    return g;
  }

  static void _completeBasis(Float64List comps, int from, int k, int d) {
    var e = 0;
    for (var c = from; c < k; c++) {
      while (true) {
        final v = Float64List(d)..[e++] = 1;
        for (var p = 0; p < c; p++) {
          var dot = 0.0;
          for (var i = 0; i < d; i++) {
            dot += v[i] * comps[p * d + i];
          }
          for (var i = 0; i < d; i++) {
            v[i] -= dot * comps[p * d + i];
          }
        }
        if (_normalize(v) > 1e-6) {
          comps.setRange(c * d, (c + 1) * d, v);
          break;
        }
      }
    }
  }

  static void _fixSign(Float64List v, int off, int d) {
    var best = 0.0;
    for (var i = 0; i < d; i++) {
      if (v[off + i].abs() > best.abs() + 1e-12) best = v[off + i];
    }
    if (best < 0) {
      for (var i = 0; i < d; i++) {
        v[off + i] = -v[off + i];
      }
    }
  }
}

/// Eigen decomposition result: [values] decreasing, [vectors] row-major
/// (`k × m`), orthonormal rows.
class Eigen {
  const Eigen(this.values, this.vectors);
  final Float64List values;
  final Float64List vectors;
}

/// Top-[k] eigenpairs of the symmetric `m × m` matrix [a] (row-major) by
/// subspace iteration with Rayleigh–Ritz (Jacobi on the projected `k × k`
/// matrix). Deterministic start; for `k == m` this is exact up to round-off.
Eigen symmetricTopEigen(Float64List a, int m, int k, {int iterations = 60}) {
  if (k <= 0 || k > m) throw RangeError.range(k, 1, m, 'k');
  // Oversample the subspace a little: faster, more robust convergence.
  final p = math.min<int>(m, k + math.min<int>(8, k));
  // Start: deterministic pseudo-random matrix (fixed LCG), orthonormalized.
  var q = Float64List(p * m);
  var seed = 0x2545F491;
  for (var i = 0; i < q.length; i++) {
    seed = (seed * 1103515245 + 12345) & 0x7fffffff;
    q[i] = seed / 0x7fffffff - 0.5;
  }
  _orthonormalize(q, p, m);
  for (var it = 0; it < iterations; it++) {
    q = _mulRows(a, q, p, m);
    _orthonormalize(q, p, m);
  }
  // Rayleigh–Ritz: T = Q A Qᵀ (p × p).
  final aq = _mulRows(a, q, p, m);
  final t = Float64List(p * p);
  for (var i = 0; i < p; i++) {
    for (var j = i; j < p; j++) {
      var s = 0.0;
      for (var x = 0; x < m; x++) {
        s += q[i * m + x] * aq[j * m + x];
      }
      t[i * p + j] = s;
      t[j * p + i] = s;
    }
  }
  final small = jacobiEigen(t, p);
  final values = Float64List(k);
  final vectors = Float64List(k * m);
  for (var c = 0; c < k; c++) {
    values[c] = small.values[c];
    for (var j = 0; j < p; j++) {
      final w = small.vectors[c * p + j];
      for (var x = 0; x < m; x++) {
        vectors[c * m + x] += w * q[j * m + x];
      }
    }
  }
  return Eigen(values, vectors);
}

/// Full eigen decomposition of a small symmetric matrix by cyclic Jacobi
/// rotations; eigenvalues decreasing.
Eigen jacobiEigen(Float64List input, int n, {int maxSweeps = 100}) {
  final a = Float64List.fromList(input);
  final v = Float64List(n * n);
  for (var i = 0; i < n; i++) {
    v[i * n + i] = 1;
  }
  for (var sweep = 0; sweep < maxSweeps; sweep++) {
    var off = 0.0, diag = 0.0;
    for (var i = 0; i < n; i++) {
      diag += a[i * n + i] * a[i * n + i];
      for (var j = i + 1; j < n; j++) {
        off += a[i * n + j] * a[i * n + j];
      }
    }
    if (off <= 1e-30 * (diag + 1e-300)) break;
    for (var pp = 0; pp < n; pp++) {
      for (var qq = pp + 1; qq < n; qq++) {
        final apq = a[pp * n + qq];
        if (apq == 0) continue;
        final app = a[pp * n + pp], aqq = a[qq * n + qq];
        final theta = (aqq - app) / (2 * apq);
        final tt = (theta >= 0 ? 1 : -1) / (theta.abs() + math.sqrt(theta * theta + 1));
        final c = 1 / math.sqrt(tt * tt + 1), s = tt * c;
        for (var r = 0; r < n; r++) {
          final arp = a[r * n + pp], arq = a[r * n + qq];
          a[r * n + pp] = c * arp - s * arq;
          a[r * n + qq] = s * arp + c * arq;
        }
        for (var r = 0; r < n; r++) {
          final apr = a[pp * n + r], aqr = a[qq * n + r];
          a[pp * n + r] = c * apr - s * aqr;
          a[qq * n + r] = s * apr + c * aqr;
        }
        for (var r = 0; r < n; r++) {
          final vrp = v[r * n + pp], vrq = v[r * n + qq];
          v[r * n + pp] = c * vrp - s * vrq;
          v[r * n + qq] = s * vrp + c * vrq;
        }
      }
    }
  }
  final order = List<int>.generate(n, (i) => i)
    ..sort((x, y) {
      final c = a[y * n + y].compareTo(a[x * n + x]);
      return c != 0 ? c : x.compareTo(y);
    });
  final values = Float64List(n);
  final vectors = Float64List(n * n);
  for (var c = 0; c < n; c++) {
    final col = order[c];
    values[c] = a[col * n + col];
    for (var r = 0; r < n; r++) {
      vectors[c * n + r] = v[r * n + col];
    }
  }
  return Eigen(values, vectors);
}

/// Rows of `Q·Aᵀ` = `(A·qᵢ)` for each row qᵢ of [q] (A symmetric).
Float64List _mulRows(Float64List a, Float64List q, int p, int m) {
  final out = Float64List(p * m);
  // Row i of A stays in cache while it is dotted with every q_r.
  for (var i = 0; i < m; i++) {
    final ao = i * m;
    for (var r = 0; r < p; r++) {
      out[r * m + i] = _dot(a, ao, q, r * m, m);
    }
  }
  return out;
}

/// Modified Gram–Schmidt on the rows; a degenerate row is replaced by a unit
/// vector orthogonal to the previous ones.
void _orthonormalize(Float64List q, int p, int m) {
  var fallback = 0;
  for (var r = 0; r < p; r++) {
    var attempts = 0;
    while (true) {
      for (var prev = 0; prev < r; prev++) {
        var dot = 0.0;
        for (var i = 0; i < m; i++) {
          dot += q[r * m + i] * q[prev * m + i];
        }
        for (var i = 0; i < m; i++) {
          q[r * m + i] -= dot * q[prev * m + i];
        }
      }
      var n = 0.0;
      for (var i = 0; i < m; i++) {
        n += q[r * m + i] * q[r * m + i];
      }
      n = math.sqrt(n);
      if (n > 1e-12 || attempts++ > m) {
        if (n > 0) {
          for (var i = 0; i < m; i++) {
            q[r * m + i] /= n;
          }
        }
        break;
      }
      for (var i = 0; i < m; i++) {
        q[r * m + i] = 0;
      }
      q[r * m + (fallback++ % m)] = 1;
    }
  }
}

double _normalize(Float64List v) {
  var n = 0.0;
  for (final x in v) {
    n += x * x;
  }
  n = math.sqrt(n);
  if (n > 0) {
    for (var i = 0; i < v.length; i++) {
      v[i] /= n;
    }
  }
  return n;
}

/// `Σ a[ao + j]·b[bo + j]` for j < n, 4-way unrolled.
double _dot(Float64List a, int ao, Float64List b, int bo, int n) {
  var s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
  var j = 0;
  for (; j + 3 < n; j += 4) {
    s0 += a[ao + j] * b[bo + j];
    s1 += a[ao + j + 1] * b[bo + j + 1];
    s2 += a[ao + j + 2] * b[bo + j + 2];
    s3 += a[ao + j + 3] * b[bo + j + 3];
  }
  for (; j < n; j++) {
    s0 += a[ao + j] * b[bo + j];
  }
  return (s0 + s1) + (s2 + s3);
}
