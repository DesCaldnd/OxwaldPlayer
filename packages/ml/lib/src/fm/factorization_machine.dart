import 'dart:math' as math;
import 'dart:typed_data';

import 'dart_fm.dart';
import 'native_fm.dart';

/// SGD hyperparameters of a [FactorizationMachine] (same defaults and limits as `oxw_fm_set_hyperparams`).
final class FmHyperParams {
  const FmHyperParams({this.learningRate = 0.01, this.l2W = 1e-4, this.l2V = 1e-4, this.epochs = 5, this.seed = 0});

  /// Constant SGD step (> 0).
  final double learningRate;

  /// L2 of the linear weights / of the factors (>= 0), applied lazily to present features.
  final double l2W, l2V;

  /// Passes over the batch per [FactorizationMachine.train] call (0..10000).
  final int epochs;

  /// Seed of the per-call Fisher–Yates shuffle (64 bits, as a Dart int).
  final int seed;

  /// Max [epochs].
  static const int maxEpochs = 10000;

  /// Throws [ArgumentError] when out of range.
  void validate() {
    if (!(learningRate.isFinite && learningRate > 0)) {
      throw ArgumentError.value(learningRate, 'learningRate', 'must be finite > 0');
    }
    if (!(l2W.isFinite && l2W >= 0)) throw ArgumentError.value(l2W, 'l2W', 'must be finite >= 0');
    if (!(l2V.isFinite && l2V >= 0)) throw ArgumentError.value(l2V, 'l2V', 'must be finite >= 0');
    if (epochs < 0 || epochs > maxEpochs) throw ArgumentError.value(epochs, 'epochs', 'must be in 0..$maxEpochs');
  }

  FmHyperParams copyWith({double? learningRate, double? l2W, double? l2V, int? epochs, int? seed}) => FmHyperParams(
    learningRate: learningRate ?? this.learningRate,
    l2W: l2W ?? this.l2W,
    l2V: l2V ?? this.l2V,
    epochs: epochs ?? this.epochs,
    seed: seed ?? this.seed,
  );

  @override
  bool operator ==(Object other) =>
      other is FmHyperParams &&
      other.learningRate == learningRate &&
      other.l2W == l2W &&
      other.l2V == l2V &&
      other.epochs == epochs &&
      other.seed == seed;

  @override
  int get hashCode => Object.hash(learningRate, l2W, l2V, epochs, seed);

  @override
  String toString() => 'FmHyperParams(lr: $learningRate, l2W: $l2W, l2V: $l2V, epochs: $epochs, seed: $seed)';
}

/// One sparse sample: feature [indices] (unique, in `[0, nFeatures)`) with their [values] (float32).
final class FmRow {
  FmRow(this.indices, this.values) {
    if (indices.length != values.length) {
      throw ArgumentError('indices (${indices.length}) and values (${values.length}) differ in length');
    }
  }

  /// From parallel lists (values are rounded to float32).
  factory FmRow.of(List<int> indices, List<double> values) =>
      FmRow(Int32List.fromList(indices), Float32List.fromList(values));

  final Int32List indices;
  final Float32List values;

  int get length => indices.length;
}

/// A batch of CSR rows with labels and sample weights — exactly the arrays `oxw_fm_train` takes.
///
/// Row `r` spans `rowPtr[r] .. rowPtr[r + 1] - 1` of [indices] / [values]. Labels are in [0, 1] (soft labels
/// allowed), weights are finite and >= 0. Structure is validated on construction; feature indices are checked
/// against the model when it is used.
final class FmBatch {
  FmBatch(this.rowPtr, this.indices, this.values, this.labels, this.weights) {
    final n = labels.length;
    if (rowPtr.length != n + 1 || weights.length != n) {
      throw ArgumentError('rowPtr needs ${n + 1} entries and weights $n (have ${rowPtr.length}, ${weights.length})');
    }
    if (rowPtr[0] != 0) throw ArgumentError.value(rowPtr[0], 'rowPtr[0]', 'must be 0');
    for (var r = 0; r < n; r++) {
      if (rowPtr[r + 1] < rowPtr[r]) throw ArgumentError('rowPtr decreases at row $r');
      if (!(labels[r] >= 0 && labels[r] <= 1)) throw ArgumentError.value(labels[r], 'labels[$r]', 'must be in [0, 1]');
      if (!(weights[r].isFinite && weights[r] >= 0)) {
        throw ArgumentError.value(weights[r], 'weights[$r]', 'must be finite >= 0');
      }
    }
    if (indices.length != rowPtr[n] || values.length != rowPtr[n]) {
      throw ArgumentError('indices / values need ${rowPtr[n]} entries (have ${indices.length}, ${values.length})');
    }
    for (var j = 0; j < values.length; j++) {
      if (!values[j].isFinite) throw ArgumentError.value(values[j], 'values[$j]', 'must be finite');
      if (indices[j] < 0) throw ArgumentError.value(indices[j], 'indices[$j]', 'must be >= 0');
    }
  }

  /// Rows without labels (for prediction).
  factory FmBatch.unlabeled(List<FmRow> rows) => (FmBatchBuilder()..addAll(rows)).build();

  final Int64List rowPtr;
  final Int32List indices;
  final Float32List values;
  final Float32List labels;
  final Float32List weights;

  int get length => labels.length;

  bool get isEmpty => labels.isEmpty;

  /// Row [r] (a view, no copy).
  FmRow row(int r) {
    final b = rowPtr[r], e = rowPtr[r + 1];
    return FmRow(Int32List.sublistView(indices, b, e), Float32List.sublistView(values, b, e));
  }

  /// Largest feature index + 1 (0 for no nonzeros).
  int get minFeatures {
    var m = -1;
    for (final i in indices) {
      if (i > m) m = i;
    }
    return m + 1;
  }

  /// Rows [order] in that order (copy), e.g. a train/validation split.
  FmBatch select(List<int> order, {Float32List? weights}) {
    final b = FmBatchBuilder();
    for (var q = 0; q < order.length; q++) {
      final r = order[q];
      b.add(row(r), label: labels[r], weight: weights == null ? this.weights[r] : weights[q]);
    }
    return b.build();
  }
}

/// Accumulates rows into an [FmBatch].
final class FmBatchBuilder {
  final _rowPtr = <int>[0];
  final _indices = <int>[];
  final _values = <double>[];
  final _labels = <double>[];
  final _weights = <double>[];

  int get length => _labels.length;

  void add(FmRow row, {double label = 0, double weight = 1}) {
    _indices.addAll(row.indices);
    _values.addAll(row.values);
    _rowPtr.add(_indices.length);
    _labels.add(label);
    _weights.add(weight);
  }

  void addAll(Iterable<FmRow> rows) => rows.forEach(add);

  FmBatch build() => FmBatch(
    Int64List.fromList(_rowPtr),
    Int32List.fromList(_indices),
    Float32List.fromList(_values),
    Float32List.fromList(_labels),
    Float32List.fromList(_weights),
  );
}

/// Training produced non-finite parameters (learning rate too high for the input scale); the model was left as it
/// was before the call (`OXW_E_DIVERGED`).
final class FmDivergedException implements Exception {
  const FmDivergedException();

  @override
  String toString() => 'FmDivergedException: FM training diverged (lower the learning rate or scale the inputs)';
}

/// Degree-2 factorization machine predicting a probability (logistic link), trained with SGD — the model `ctx(c)`
/// of §8.4. Math, defaults, limits and the serialized format are those of `oxw_fm_*` in
/// `native/include/oxw_native.h`; [NativeFm] runs it in C++, [DartFm] is the bit-compatible pure-Dart reference.
///
/// Not safe for concurrent use; call [dispose] when done (a [NativeFm] is also freed by a finalizer).
abstract interface class FactorizationMachine {
  /// New model: `w0 = w = 0`, factors uniform in `[-initScale, initScale]` from splitmix64([seed]); hyperparameters
  /// default to [FmHyperParams] with `seed: seed`. Native when [preferNative] and the library is loadable.
  static FactorizationMachine create(
    int nFeatures, {
    int rank = 16,
    double initScale = 0.05,
    int seed = 0,
    FmHyperParams? hyperParams,
    bool preferNative = true,
  }) {
    final FactorizationMachine fm =
        (preferNative ? NativeFm.tryCreate(nFeatures, rank: rank, initScale: initScale, seed: seed) : null) ??
        DartFm(nFeatures, rank: rank, initScale: initScale, seed: seed);
    if (hyperParams != null) fm.hyperParams = hyperParams;
    return fm;
  }

  /// Model from [serialize]d bytes (either backend's); throws [FormatException] when malformed.
  static FactorizationMachine deserialize(Uint8List bytes, {bool preferNative = true}) =>
      (preferNative ? NativeFm.tryDeserialize(bytes) : null) ?? DartFm.deserialize(bytes);

  /// `native` or `dart`.
  String get backend;

  int get nFeatures;
  int get rank;

  /// Rows passed to successful [train] calls (each counted once, not per epoch).
  int get trainedRows;

  FmHyperParams get hyperParams;
  set hyperParams(FmHyperParams value);

  /// Trains `hyperParams.epochs` SGD passes over [batch] (shuffled with `hyperParams.seed` at every call) and
  /// returns the progressive weighted mean log-loss of every epoch. Throws [ArgumentError] for feature indices
  /// `>= nFeatures` and [FmDivergedException] if training diverged (the model is then unchanged).
  List<double> train(FmBatch batch);

  /// Probabilities of all rows of [batch] (labels and weights are ignored).
  Float64List predict(FmBatch batch);

  /// Raw score `y(x)` of one row.
  double logit(FmRow row);

  /// `sigmoid(logit(row))`.
  double predictRow(FmRow row);

  /// Copy of `[w0, w[n], V[n][k]]` (`1 + n + n·k` values).
  Float64List get params;

  /// Replaces all parameters (exact length, finite values).
  set params(Float64List value);

  /// Versioned little-endian bytes (format in `oxw_native.h`), loadable by both backends.
  Uint8List serialize();

  /// Frees native memory; the model must not be used afterwards.
  void dispose();
}

/// Constants and helpers of the shared model format / math.
abstract final class FmFormat {
  static const int version = 1;
  static const int headerBytes = 64;
  static const int maxFeatures = 1 << 24;
  static const int maxRank = 256;
  static const int maxParams = 1 << 28;
  static const List<int> magic = [0x4F, 0x58, 0x46, 0x4D]; // "OXFM"

  /// Validates model dimensions like `oxw_fm_create`.
  static void checkShape(int nFeatures, int rank, double initScale) {
    if (nFeatures < 1 || nFeatures > maxFeatures) {
      throw ArgumentError.value(nFeatures, 'nFeatures', 'must be in 1..$maxFeatures');
    }
    if (rank < 0 || rank > maxRank) throw ArgumentError.value(rank, 'rank', 'must be in 0..$maxRank');
    if ((1 + rank) * nFeatures + 1 > maxParams) throw ArgumentError('too many parameters (n $nFeatures, k $rank)');
    if (!(initScale.isFinite && initScale >= 0)) throw ArgumentError.value(initScale, 'initScale', 'must be >= 0');
  }

  static int numParams(int nFeatures, int rank) => 1 + nFeatures + nFeatures * rank;
}

/// Numerically stable logistic function (same branches as the C++ code).
double fmSigmoid(double y) {
  if (y >= 0) return 1.0 / (1.0 + math.exp(-y));
  final e = math.exp(y);
  return e / (1.0 + e);
}

/// `log(1 + x)` for `x >= 0`, accurate for tiny `x` (Goldberg's trick, as in the C++ code).
double fmLog1p(double x) {
  final u = 1.0 + x;
  if (u == 1.0) return x;
  return math.log(u) * x / (u - 1.0);
}

/// Log-loss of logit [y] for a (soft) label [t]: `max(y, 0) − t·y + log(1 + exp(−|y|))`.
double fmLogLoss(double y, double t) => (y > 0 ? y : 0.0) - t * y + fmLog1p(math.exp(-y.abs()));
