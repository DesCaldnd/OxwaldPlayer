import 'dart:math' as math;
import 'dart:typed_data';

import 'dart_fm.dart' show SplitMix64;
import 'factorization_machine.dart';

/// Feature layout of a `ctx(c)` sample (§8.4):
///
/// | indices                                   | block                                                   |
/// |-------------------------------------------|---------------------------------------------------------|
/// | `0 .. contextDims-1`                      | context vector (`ContextFeatures.encode`, layout v2: 44) |
/// | `contextDims .. +trackDims-1`             | track style/mood embedding (reduced, dense, e.g. 32)    |
/// | `contextDims+trackDims .. +trackBuckets-1`| optional one-hot hashed track id bucket                  |
///
/// Zero entries are dropped (sparse rows). Inputs should be scaled for plain SGD: the context vector already is
/// (one-hots and sin/cos), the track embedding should have a per-dimension std of roughly 0.5 or less (e.g. PCA
/// components divided by their total std).
final class FmFeatureLayout {
  const FmFeatureLayout({this.contextDims = defaultContextDims, this.trackDims = 32, this.trackBuckets = 0})
    : assert(contextDims >= 0 && trackDims >= 0 && trackBuckets >= 0);

  /// `ContextFeatures.length` of layout v2 (packages/context).
  static const int defaultContextDims = 44;

  final int contextDims, trackDims, trackBuckets;

  int get nFeatures => contextDims + trackDims + trackBuckets;

  int get trackOffset => contextDims;

  int get bucketOffset => contextDims + trackDims;

  /// Bucket of [trackId] in `[0, trackBuckets)` (splitmix64 hash).
  int bucketOf(int trackId) => (SplitMix64(trackId).next() >>> 1) % trackBuckets;

  /// Sparse row of one (context, track) pair; [trackId] is used only when [trackBuckets] > 0.
  FmRow encode(List<double> context, List<double> track, {int? trackId}) {
    if (context.length != contextDims) {
      throw ArgumentError.value(context.length, 'context.length', 'must be $contextDims');
    }
    if (track.length != trackDims) throw ArgumentError.value(track.length, 'track.length', 'must be $trackDims');
    final idx = <int>[], val = <double>[];
    for (var i = 0; i < contextDims; i++) {
      if (context[i] != 0) {
        idx.add(i);
        val.add(context[i]);
      }
    }
    for (var i = 0; i < trackDims; i++) {
      if (track[i] != 0) {
        idx.add(contextDims + i);
        val.add(track[i]);
      }
    }
    if (trackBuckets > 0 && trackId != null) {
      idx.add(bucketOffset + bucketOf(trackId));
      val.add(1);
    }
    return FmRow.of(idx, val);
  }

  @override
  bool operator ==(Object other) =>
      other is FmFeatureLayout &&
      other.contextDims == contextDims &&
      other.trackDims == trackDims &&
      other.trackBuckets == trackBuckets;

  @override
  int get hashCode => Object.hash(contextDims, trackDims, trackBuckets);
}

/// Result of [FmTrainer.train]. AUCs are `NaN` when a split lacks one of the classes; metrics of an empty split
/// are `NaN`.
final class FmTrainingReport {
  const FmTrainingReport({
    required this.trainRows,
    required this.validationRows,
    required this.epochLosses,
    required this.trainLogLoss,
    required this.trainAuc,
    required this.validationLogLoss,
    required this.validationAuc,
  });

  final int trainRows, validationRows;

  /// Progressive (training-time) weighted log-loss per epoch, with class-balancing weights if enabled.
  final List<double> epochLosses;

  /// After training, with the samples' own weights (no class balancing).
  final double trainLogLoss, trainAuc, validationLogLoss, validationAuc;

  @override
  String toString() =>
      'FmTrainingReport(train $trainRows: logloss ${trainLogLoss.toStringAsFixed(4)}, '
      'AUC ${trainAuc.toStringAsFixed(4)}; validation $validationRows: '
      'logloss ${validationLogLoss.toStringAsFixed(4)}, AUC ${validationAuc.toStringAsFixed(4)})';
}

/// Collects play events — (context vector, track vector, finished?, weight) — into FM samples and trains a model
/// with a deterministic train/validation split. Labels: finished = 1, quick skip = 0 (soft labels allowed).
final class FmTrainer {
  FmTrainer(this.layout, {this.balanceClasses = false, this.validationFraction = 0.2, this.seed = 0})
    : assert(validationFraction >= 0 && validationFraction < 1);

  final FmFeatureLayout layout;

  /// Reweight the training split so both classes have the same total weight (total weight preserved).
  final bool balanceClasses;

  /// Share of samples held out for validation (0 = train on everything).
  final double validationFraction;

  /// Seed of the split shuffle (the SGD shuffle uses the model's hyperparameter seed).
  final int seed;

  final _builder = FmBatchBuilder();
  int _positives = 0;

  int get length => _builder.length;

  /// Samples with label >= 0.5.
  int get positives => _positives;

  /// Adds one event; [label] is 1 for "finished", 0 for "quick skip".
  void add(List<double> context, List<double> track, {required double label, double weight = 1, int? trackId}) {
    final row = layout.encode(context, track, trackId: trackId);
    if (!(label >= 0 && label <= 1)) throw ArgumentError.value(label, 'label', 'must be in [0, 1]');
    if (!(weight.isFinite && weight >= 0)) throw ArgumentError.value(weight, 'weight', 'must be finite >= 0');
    _builder.add(row, label: label, weight: weight);
    if (label >= 0.5) _positives++;
  }

  /// All samples in insertion order.
  FmBatch build() => _builder.build();

  /// Deterministic split: a seeded shuffle, the first `round(n · validationFraction)` samples are validation (both
  /// keep insertion order). Training weights are class-balanced when [balanceClasses].
  ({FmBatch train, FmBatch validation}) split() {
    final s = _split();
    return (train: s.train, validation: s.validation);
  }

  ({FmBatch train, FmBatch validation, Float32List trainOwnWeights}) _split() {
    final all = build();
    final order = List<int>.generate(all.length, (i) => i)..shuffle(math.Random(seed));
    final nVal = (all.length * validationFraction).round();
    final valIdx = order.sublist(0, nVal)..sort();
    final trainIdx = order.sublist(nVal)..sort();
    final own = Float32List.fromList([for (final r in trainIdx) all.weights[r]]);
    Float32List? balanced;
    if (balanceClasses) {
      var pos = 0.0, neg = 0.0;
      for (final r in trainIdx) {
        if (all.labels[r] >= 0.5) {
          pos += all.weights[r];
        } else {
          neg += all.weights[r];
        }
      }
      if (pos > 0 && neg > 0) {
        final total = pos + neg;
        balanced = Float32List(trainIdx.length);
        for (var q = 0; q < trainIdx.length; q++) {
          final r = trainIdx[q];
          balanced[q] = all.weights[r] * total / (2 * (all.labels[r] >= 0.5 ? pos : neg));
        }
      }
    }
    return (train: all.select(trainIdx, weights: balanced), validation: all.select(valIdx), trainOwnWeights: own);
  }

  /// Splits, trains [fm] (`fm.hyperParams.epochs` epochs) and evaluates both splits (training split with the
  /// samples' own weights, i.e. without class balancing). Throws [FmDivergedException] like
  /// [FactorizationMachine.train].
  FmTrainingReport train(FactorizationMachine fm) {
    if (fm.nFeatures != layout.nFeatures) {
      throw ArgumentError('model has ${fm.nFeatures} features, layout ${layout.nFeatures}');
    }
    final s = _split();
    final losses = fm.train(s.train);
    final pTrain = fm.predict(s.train);
    final pVal = fm.predict(s.validation);
    return FmTrainingReport(
      trainRows: s.train.length,
      validationRows: s.validation.length,
      epochLosses: losses,
      trainLogLoss: logLoss(pTrain, s.train.labels, s.trainOwnWeights),
      trainAuc: rocAuc(pTrain, s.train.labels),
      validationLogLoss: logLoss(pVal, s.validation.labels, s.validation.weights),
      validationAuc: rocAuc(pVal, s.validation.labels),
    );
  }
}

/// Weighted mean log-loss of probabilities [p] (clamped to `[1e-15, 1 − 1e-15]`); `NaN` for zero total weight.
double logLoss(List<double> p, List<double> labels, [List<double>? weights]) {
  if (p.length != labels.length || (weights != null && weights.length != p.length)) {
    throw ArgumentError('length mismatch');
  }
  var loss = 0.0, total = 0.0;
  for (var i = 0; i < p.length; i++) {
    final w = weights == null ? 1.0 : weights[i];
    final q = p[i].clamp(1e-15, 1 - 1e-15);
    loss -= w * (labels[i] * math.log(q) + (1 - labels[i]) * math.log(1 - q));
    total += w;
  }
  return total > 0 ? loss / total : double.nan;
}

/// ROC AUC (labels >= 0.5 are positive; tied scores count 1/2); `NaN` when a class is missing.
double rocAuc(List<double> scores, List<double> labels) {
  if (scores.length != labels.length) throw ArgumentError('length mismatch');
  final o = List<int>.generate(scores.length, (i) => i)..sort((a, b) => scores[a].compareTo(scores[b]));
  var rankSum = 0.0, pos = 0;
  var i = 0;
  while (i < o.length) {
    var j = i;
    while (j < o.length && scores[o[j]] == scores[o[i]]) {
      j++;
    }
    final avg = 0.5 * (i + j + 1);
    for (var q = i; q < j; q++) {
      if (labels[o[q]] >= 0.5) {
        rankSum += avg;
        pos++;
      }
    }
    i = j;
  }
  final neg = o.length - pos;
  if (pos == 0 || neg == 0) return double.nan;
  return (rankSum - pos * (pos + 1) / 2) / (pos * neg);
}
