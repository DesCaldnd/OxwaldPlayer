import 'dart:typed_data';

import 'factorization_machine.dart';
import 'fm_trainer.dart';

/// The `ctx(c)` model of §8.4: a rank-16 [FactorizationMachine] over [FmFeatureLayout] (context × track embedding
/// interactions) predicting the probability that the user finishes a track in the current context.
///
/// Retrained from scratch once a day (on charging) from play events via [retrain]; [trainedOnEvents] lets the
/// recommender scale the weight of `ctx` (w3 ≈ 0 below ~300 events). An untrained model scores 0.5.
final class ContextModel {
  ContextModel(this._fm, {this.layout = const FmFeatureLayout(), this.initScale = 0.05, int trainedOnEvents = 0})
    : _trainedOnEvents = trainedOnEvents {
    if (_fm.nFeatures != layout.nFeatures) {
      throw ArgumentError('model has ${_fm.nFeatures} features, layout ${layout.nFeatures}');
    }
    if (trainedOnEvents < 0) throw ArgumentError.value(trainedOnEvents, 'trainedOnEvents', 'must be >= 0');
  }

  /// Fresh untrained model.
  factory ContextModel.create({
    FmFeatureLayout layout = const FmFeatureLayout(),
    int rank = defaultRank,
    double initScale = 0.05,
    FmHyperParams hyperParams = const FmHyperParams(),
    bool preferNative = true,
  }) => ContextModel(
    FactorizationMachine.create(
      layout.nFeatures,
      rank: rank,
      initScale: initScale,
      seed: hyperParams.seed,
      hyperParams: hyperParams,
      preferNative: preferNative,
    ),
    layout: layout,
    initScale: initScale,
  );

  /// Restores [toBytes]; throws [FormatException] when malformed.
  factory ContextModel.fromBytes(Uint8List bytes, {bool preferNative = true}) {
    if (bytes.length < headerBytes) throw const FormatException('context model: too short');
    for (var i = 0; i < 4; i++) {
      if (bytes[i] != _magic[i]) throw const FormatException('context model: bad magic');
    }
    final d = ByteData.sublistView(bytes);
    const le = Endian.little;
    final version = d.getUint32(4, le);
    if (version != formatVersion) throw FormatException('context model: unsupported version $version');
    final contextDims = d.getInt32(8, le), trackDims = d.getInt32(12, le), buckets = d.getInt32(16, le);
    final events = d.getInt64(24, le);
    final initScale = d.getFloat64(32, le);
    if (contextDims < 0 || trackDims < 0 || buckets < 0 || events < 0 || !(initScale.isFinite && initScale >= 0)) {
      throw const FormatException('context model: bad header');
    }
    final fm = FactorizationMachine.deserialize(Uint8List.sublistView(bytes, headerBytes), preferNative: preferNative);
    final layout = FmFeatureLayout(contextDims: contextDims, trackDims: trackDims, trackBuckets: buckets);
    if (fm.nFeatures != layout.nFeatures) {
      fm.dispose();
      throw const FormatException('context model: layout does not match the FM');
    }
    return ContextModel(fm, layout: layout, initScale: initScale, trainedOnEvents: events);
  }

  static const int defaultRank = 16;
  static const int formatVersion = 1;

  /// "OXCM", u32 version, i32 contextDims, i32 trackDims, i32 trackBuckets, u32 reserved, i64 trainedOnEvents,
  /// f64 initScale; followed by the FM bytes.
  static const int headerBytes = 40;
  static const List<int> _magic = [0x4F, 0x58, 0x43, 0x4D];

  final FmFeatureLayout layout;

  /// Factor init scale used by [retrain] for the fresh model.
  final double initScale;

  FactorizationMachine _fm;
  int _trainedOnEvents;

  FactorizationMachine get fm => _fm;

  /// Events the current parameters were trained on (0 = untrained).
  int get trainedOnEvents => _trainedOnEvents;

  /// New trainer with this model's layout.
  FmTrainer newTrainer({bool balanceClasses = false, double validationFraction = 0.2, int seed = 0}) =>
      FmTrainer(layout, balanceClasses: balanceClasses, validationFraction: validationFraction, seed: seed);

  /// Probability of finishing a track with [trackVector] in [contextVector] (`ContextFeatures.encode`); 0.5 when
  /// untrained. [trackId] feeds the hashed bucket feature when the layout has one.
  double ctxScore(List<double> trackVector, List<double> contextVector, {int? trackId}) {
    if (_trainedOnEvents == 0) return 0.5;
    return _fm.predictRow(layout.encode(contextVector, trackVector, trackId: trackId));
  }

  /// [ctxScore] of many tracks in one context (one native call).
  Float64List ctxScores(List<List<double>> trackVectors, List<double> contextVector, {List<int>? trackIds}) {
    if (trackIds != null && trackIds.length != trackVectors.length) throw ArgumentError('trackIds length mismatch');
    if (_trainedOnEvents == 0) return Float64List(trackVectors.length)..fillRange(0, trackVectors.length, 0.5);
    final b = FmBatchBuilder();
    for (var i = 0; i < trackVectors.length; i++) {
      b.add(layout.encode(contextVector, trackVectors[i], trackId: trackIds?[i]));
    }
    return _fm.predict(b.build());
  }

  /// Retrains from scratch on [trainer]'s events: a fresh FM (same rank, backend and hyperparameters, so the result
  /// is deterministic) replaces the current one only if training succeeds. Throws [FmDivergedException] (the
  /// current model is kept).
  FmTrainingReport retrain(FmTrainer trainer) {
    if (trainer.layout != layout) throw ArgumentError('trainer layout differs from the model layout');
    final h = _fm.hyperParams;
    final fresh = FactorizationMachine.create(
      layout.nFeatures,
      rank: _fm.rank,
      initScale: initScale,
      seed: h.seed,
      hyperParams: h,
      preferNative: _fm.backend == 'native',
    );
    final FmTrainingReport report;
    try {
      report = trainer.train(fresh);
    } on Object {
      fresh.dispose();
      rethrow;
    }
    _fm.dispose();
    _fm = fresh;
    _trainedOnEvents = trainer.length;
    return report;
  }

  Uint8List toBytes() {
    final fmBytes = _fm.serialize();
    final out = Uint8List(headerBytes + fmBytes.length)
      ..setAll(0, _magic)
      ..setAll(headerBytes, fmBytes);
    const le = Endian.little;
    ByteData.sublistView(out)
      ..setUint32(4, formatVersion, le)
      ..setInt32(8, layout.contextDims, le)
      ..setInt32(12, layout.trackDims, le)
      ..setInt32(16, layout.trackBuckets, le)
      ..setInt64(24, _trainedOnEvents, le)
      ..setFloat64(32, initScale, le);
    return out;
  }

  void dispose() => _fm.dispose();
}
