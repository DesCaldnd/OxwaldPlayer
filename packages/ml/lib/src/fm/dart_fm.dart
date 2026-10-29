import 'dart:typed_data';

import 'factorization_machine.dart';

/// Pure-Dart [FactorizationMachine]: the reference implementation of `native/src/fm.cpp`, operation by operation
/// (same PRNG, shuffle, accumulation order and update order), so after training with the same seed and batch it
/// matches [NativeFm] to ~1e-12 (only `exp`/`log` may differ in the last bit). Used as the fallback when
/// `liboxw_native` is unavailable (several times slower) and to cross-check the native code in tests.
final class DartFm implements FactorizationMachine {
  DartFm(this.nFeatures, {this.rank = 16, double initScale = 0.05, int seed = 0})
    : _hyper = FmHyperParams(seed: seed),
      _params = Float64List(_checkedNumParams(nFeatures, rank, initScale)) {
    final rng = SplitMix64(seed);
    for (var i = 1 + nFeatures; i < _params.length; i++) {
      _params[i] = (2.0 * rng.uniform() - 1.0) * initScale;
    }
  }

  /// Model from [FactorizationMachine.serialize]d bytes; throws [FormatException] when malformed.
  factory DartFm.deserialize(Uint8List bytes) {
    final h = FmHeader.parse(bytes);
    final fm = DartFm(h.nFeatures, rank: h.rank, initScale: 0)
      .._hyper = h.hyperParams
      .._trainedRows = h.trainedRows;
    fm._params.setAll(0, h.params);
    return fm;
  }

  static int _checkedNumParams(int nFeatures, int rank, double initScale) {
    FmFormat.checkShape(nFeatures, rank, initScale);
    return FmFormat.numParams(nFeatures, rank);
  }

  @override
  final int nFeatures;
  @override
  final int rank;
  FmHyperParams _hyper;
  final Float64List _params;
  int _trainedRows = 0;

  @override
  String get backend => 'dart';

  @override
  int get trainedRows => _trainedRows;

  @override
  FmHyperParams get hyperParams => _hyper;

  @override
  set hyperParams(FmHyperParams value) {
    value.validate();
    _hyper = value;
  }

  @override
  Float64List get params => Float64List.fromList(_params);

  @override
  set params(Float64List value) {
    if (value.length != _params.length) {
      throw ArgumentError.value(value.length, 'params.length', 'must be ${_params.length}');
    }
    for (final p in value) {
      if (!p.isFinite) throw ArgumentError.value(p, 'params', 'must be finite');
    }
    _params.setAll(0, value);
  }

  void _checkIndices(FmBatch batch) {
    if (batch.minFeatures > nFeatures) {
      throw ArgumentError('feature index ${batch.minFeatures - 1} out of range (nFeatures $nFeatures)');
    }
  }

  /// `y(x)` of the nonzeros `[b, e)` of ([idx], [val]); fills [sums] with `S_f` when given.
  double _logit(Int32List idx, Float32List val, int b, int e, Float64List s, Float64List q) {
    final k = rank, n = nFeatures, p = _params;
    for (var f = 0; f < k; f++) {
      s[f] = 0.0;
      q[f] = 0.0;
    }
    var y = p[0];
    for (var j = b; j < e; j++) {
      final x = val[j];
      final i = idx[j];
      y += p[1 + i] * x;
      final vi = 1 + n + i * k;
      for (var f = 0; f < k; f++) {
        final t = p[vi + f] * x;
        s[f] += t;
        q[f] += t * t;
      }
    }
    var inter = 0.0;
    for (var f = 0; f < k; f++) {
      inter += s[f] * s[f] - q[f];
    }
    return y + 0.5 * inter;
  }

  @override
  List<double> train(FmBatch batch) {
    _checkIndices(batch);
    final epochs = _hyper.epochs;
    final n = batch.length, k = rank, p = _params;
    final rowPtr = batch.rowPtr, idx = batch.indices, val = batch.values;
    final labels = batch.labels, weights = batch.weights;
    final backup = Float64List.fromList(p);
    final order = Int64List(n);
    for (var r = 0; r < n; r++) {
      order[r] = r;
    }
    final s = Float64List(k), q = Float64List(k);
    final losses = List<double>.filled(epochs, 0);
    final rng = SplitMix64(_hyper.seed);
    for (var ep = 0; ep < epochs; ep++) {
      for (var i = n - 1; i > 0; i--) {
        final j = (rng.next() >>> 11) % (i + 1);
        final t = order[i];
        order[i] = order[j];
        order[j] = t;
      }
      var loss = 0.0, total = 0.0;
      for (var o = 0; o < n; o++) {
        final r = order[o];
        final b = rowPtr[r], e = rowPtr[r + 1];
        final sw = weights[r];
        final t = labels[r];
        final y = _logit(idx, val, b, e, s, q);
        loss += sw * fmLogLoss(y, t);
        total += sw;
        _step(idx, val, b, e, sw * (fmSigmoid(y) - t), sw, s);
      }
      losses[ep] = total > 0 ? loss / total : 0.0;
    }
    for (final v in p) {
      if (!v.isFinite) {
        p.setAll(0, backup);
        throw const FmDivergedException();
      }
    }
    _trainedRows += n;
    return losses;
  }

  /// SGD update for one sample with loss gradient [g] (w.r.t. the logit), weight [sw] and factor sums [s]
  /// (a separate method so the JIT optimizes it as a normal function rather than via OSR).
  void _step(Int32List idx, Float32List val, int b, int e, double g, double sw, Float64List s) {
    final lr = _hyper.learningRate, l2W = _hyper.l2W * sw, l2V = _hyper.l2V * sw;
    final k = rank, nf = nFeatures, p = _params;
    p[0] -= lr * g;
    for (var j = b; j < e; j++) {
      final i = idx[j];
      final x = val[j];
      final gx = g * x;
      p[1 + i] -= lr * (gx + l2W * p[1 + i]);
      final vi = 1 + nf + i * k;
      for (var f = 0; f < k; f++) {
        final vf = p[vi + f];
        p[vi + f] = vf - lr * (gx * (s[f] - vf * x) + l2V * vf);
      }
    }
  }

  @override
  Float64List predict(FmBatch batch) {
    _checkIndices(batch);
    final out = Float64List(batch.length);
    final s = Float64List(rank), q = Float64List(rank);
    for (var r = 0; r < batch.length; r++) {
      out[r] = fmSigmoid(_logit(batch.indices, batch.values, batch.rowPtr[r], batch.rowPtr[r + 1], s, q));
    }
    return out;
  }

  @override
  double logit(FmRow row) {
    for (final i in row.indices) {
      if (i < 0 || i >= nFeatures) throw ArgumentError.value(i, 'index', 'out of range (nFeatures $nFeatures)');
    }
    for (final x in row.values) {
      if (!x.isFinite) throw ArgumentError.value(x, 'value', 'must be finite');
    }
    return _logit(row.indices, row.values, 0, row.length, Float64List(rank), Float64List(rank));
  }

  @override
  double predictRow(FmRow row) => fmSigmoid(logit(row));

  @override
  Uint8List serialize() => FmHeader.write(nFeatures, rank, _hyper, _trainedRows, _params);

  @override
  void dispose() {}
}

/// splitmix64 (Steele et al.), identical to the C++ generator (64-bit wrapping int arithmetic of the Dart VM).
final class SplitMix64 {
  SplitMix64(this.state);

  int state;

  int next() {
    state += 0x9E3779B97F4A7C15;
    var z = state;
    z = (z ^ (z >>> 30)) * 0xBF58476D1CE4E5B9;
    z = (z ^ (z >>> 27)) * 0x94D049BB133111EB;
    return z ^ (z >>> 31);
  }

  /// Uniform in [0, 1) with 53 random bits.
  double uniform() => (next() >>> 11) * (1.0 / 9007199254740992.0);
}

/// Parsed / written serialized model (format in `oxw_native.h`).
final class FmHeader {
  FmHeader._(this.nFeatures, this.rank, this.hyperParams, this.trainedRows, this.params);

  /// Parses and validates like `oxw_fm_deserialize`; throws [FormatException].
  factory FmHeader.parse(Uint8List bytes) {
    if (bytes.length < FmFormat.headerBytes) throw const FormatException('FM model: too short');
    for (var i = 0; i < 4; i++) {
      if (bytes[i] != FmFormat.magic[i]) throw const FormatException('FM model: bad magic');
    }
    final d = ByteData.sublistView(bytes);
    const le = Endian.little;
    final version = d.getUint32(4, le);
    if (version != FmFormat.version) throw FormatException('FM model: unsupported version $version');
    final n = d.getInt32(8, le), k = d.getInt32(12, le);
    final hyper = FmHyperParams(
      learningRate: d.getFloat64(16, le),
      l2W: d.getFloat64(24, le),
      l2V: d.getFloat64(32, le),
      epochs: d.getInt32(40, le),
      seed: d.getUint64(48, le),
    );
    final trained = d.getUint64(56, le);
    try {
      FmFormat.checkShape(n, k, 0);
      hyper.validate();
    } on ArgumentError catch (e) {
      throw FormatException('FM model: ${e.message}');
    }
    if (trained < 0 || trained > (1 << 62)) throw const FormatException('FM model: bad trained row count');
    final count = FmFormat.numParams(n, k);
    if (bytes.length != FmFormat.headerBytes + 8 * count) throw const FormatException('FM model: size mismatch');
    final params = Float64List(count);
    for (var i = 0; i < count; i++) {
      final v = d.getFloat64(FmFormat.headerBytes + 8 * i, le);
      if (!v.isFinite) throw const FormatException('FM model: non-finite parameter');
      params[i] = v;
    }
    return FmHeader._(n, k, hyper, trained, params);
  }

  final int nFeatures, rank;
  final FmHyperParams hyperParams;
  final int trainedRows;
  final Float64List params;

  static Uint8List write(int n, int k, FmHyperParams h, int trainedRows, Float64List params) {
    final out = Uint8List(FmFormat.headerBytes + 8 * params.length);
    out.setAll(0, FmFormat.magic);
    const le = Endian.little;
    final d = ByteData.sublistView(out)
      ..setUint32(4, FmFormat.version, le)
      ..setInt32(8, n, le)
      ..setInt32(12, k, le)
      ..setFloat64(16, h.learningRate, le)
      ..setFloat64(24, h.l2W, le)
      ..setFloat64(32, h.l2V, le)
      ..setInt32(40, h.epochs, le)
      ..setUint64(48, h.seed, le)
      ..setUint64(56, trainedRows, le);
    for (var i = 0; i < params.length; i++) {
      d.setFloat64(FmFormat.headerBytes + 8 * i, params[i], le);
    }
    return out;
  }
}
