import 'dart:math' as math;
import 'dart:typed_data';

import 'package:oxwald_context/oxwald_context.dart' show ContextFeatures;
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_ml/oxwald_ml.dart';

import 'analysis_store.dart';

/// Reduction of a track to the 32 dense inputs of the FM `ctx(c)` (spec §8.4, packages/ml README «Feature layout»).
///
/// The track block is the first [dims] components of the 64-d PCA style vector (`embedding.style`), whitened and
/// shrunk: `x_i = scale · y_i / sqrt(λ_i)` clamped to ±[clip]. Whitening keeps the weak low-variance components
/// visible to plain SGD, and `scale = 0.3` gives every input a standard deviation of 0.3 (≤ the 0.5 the FM README
/// asks for) so `Σ x²` per sample is about 3 (≤ 20). The recommender must score with the same encoder.
class FmTrackEncoder {
  FmTrackEncoder(this.projector, {this.dims = 32, this.scale = 0.3, this.clip = 1.5}) {
    if (dims > projector.outputDims) throw ArgumentError('projector has only ${projector.outputDims} components');
    final eig = projector.pca.eigenvalues;
    _invStd = Float64List(dims);
    for (var i = 0; i < dims; i++) {
      _invStd[i] = eig[i] > 1e-12 ? 1 / math.sqrt(eig[i]) : 0;
    }
  }

  final StyleProjector projector;
  final int dims;
  final double scale, clip;
  late final Float64List _invStd;

  /// From a stored style vector (64-d, `embedding.style`).
  List<double> fromStyle(List<double> style) {
    if (style.length < dims) throw ArgumentError('style has ${style.length} dims, need $dims');
    return [for (var i = 0; i < dims; i++) (style[i] * _invStd[i] * scale).clamp(-clip, clip)];
  }

  /// From the 1280-d backbone (projects first).
  List<double> fromBackbone(List<double> backbone) => fromStyle(projector.project(backbone));
}

/// One labelled play: `ctx(c)` features, track features, 1 = finished / 0 = quick skip.
class FmSample {
  const FmSample(this.trackId, this.context, this.track, this.label);

  final int trackId;
  final List<double> context, track;
  final double label;
}

/// Label of a play event: finished (counted listen) = 1, quick skip = 0, anything else (paused early, stopped…) is
/// not a signal.
double? fmLabel(PlayEvent e) {
  if (e.counted) return 1;
  if (e.quickSkip) return 0;
  return null;
}

/// Samples from [events]: only events with a stored context and a label, [trackVector] returns the reduced vector of
/// a track (null = not analysed → event skipped).
List<FmSample> buildFmSamples(Iterable<PlayEvent> events, List<double>? Function(int trackId) trackVector) {
  final out = <FmSample>[];
  for (final e in events) {
    final label = fmLabel(e);
    final ctx = e.context;
    if (label == null || ctx == null) continue;
    final v = trackVector(e.trackId);
    if (v == null) continue;
    out.add(FmSample(e.trackId, ContextFeatures.encode(ctx), v, label));
  }
  return out;
}

class FmRetrainConfig {
  const FmRetrainConfig({
    this.minSamples = 100,
    this.minPerClass = 5,
    this.lookback = const Duration(days: 365),
    this.maxEvents = 50000,
  });

  final int minSamples, minPerClass;
  final Duration lookback;
  final int maxEvents;
}

enum FmRetrainStatus { trained, notEnoughData, noProjector, diverged }

class FmRetrainResult {
  const FmRetrainResult(this.status, {this.samples = 0, this.positives = 0, this.report});

  final FmRetrainStatus status;
  final int samples, positives;
  final FmTrainingReport? report;

  @override
  String toString() => 'FmRetrainResult(${status.name}, $samples samples, $positives finished, $report)';
}

/// Daily `ctx(c)` retrain (spec §8.4): play events → samples → fresh [ContextModel] → bytes in settings
/// (`analysis.ctx_model`, restore with [AnalysisStore.loadContextModelBytes] + `ContextModel.fromBytes`).
class FmRetrainJob {
  FmRetrainJob({
    required this.db,
    AnalysisStore? store,
    this.config = const FmRetrainConfig(),
    this.preferNative = true,
    this.modelVer,
    this.hyperParams = const FmHyperParams(),
  }) : store = store ?? AnalysisStore(db);

  final OxwaldDatabase db;
  final AnalysisStore store;
  final FmRetrainConfig config;
  final bool preferNative;
  final FmHyperParams hyperParams;

  /// Model version whose PCA to use; when null the PCA of the newest stored embedding row is used.
  final String? modelVer;

  Future<FmRetrainResult> run() async {
    final ver = modelVer ?? await _newestModelVer();
    final pca = ver == null ? null : await store.loadPca(ver);
    if (pca == null) return const FmRetrainResult(FmRetrainStatus.noProjector);
    final encoder = FmTrackEncoder(StyleProjector.fromBytes(pca.bytes));

    final now = db.clock.nowMs();
    var events = await db.playEventsDao.eventsBetween(now - config.lookback.inMilliseconds, now + 1);
    if (events.length > config.maxEvents) events = events.sublist(events.length - config.maxEvents);

    final cache = <int, List<double>?>{};
    final byTrack = <int, EmbeddingRow?>{};
    for (final id in {for (final e in events) e.trackId}) {
      byTrack[id] = await db.embeddingsDao.get(id);
    }
    List<double>? vectorOf(int id) => cache.putIfAbsent(id, () {
      final row = byTrack[id];
      if (row == null || row.modelVer != ver) return null;
      final style = row.style.isNotEmpty
          ? Float16.decode(row.style)
          : encoder.projector.project(Float16.decode(row.backbone));
      return encoder.fromStyle(style);
    });

    final samples = buildFmSamples(events, vectorOf);
    final positives = samples.where((s) => s.label >= 0.5).length;
    final negatives = samples.length - positives;
    if (samples.length < config.minSamples || positives < config.minPerClass || negatives < config.minPerClass) {
      return FmRetrainResult(FmRetrainStatus.notEnoughData, samples: samples.length, positives: positives);
    }

    final model = ContextModel.create(preferNative: preferNative, hyperParams: hyperParams);
    try {
      final trainer = model.newTrainer();
      for (final s in samples) {
        trainer.add(s.context, s.track, label: s.label, trackId: s.trackId);
      }
      final FmTrainingReport report;
      try {
        report = model.retrain(trainer);
      } on FmDivergedException {
        return FmRetrainResult(FmRetrainStatus.diverged, samples: samples.length, positives: positives);
      }
      await store.saveContextModel(model.toBytes(), {
        'trainedAt': now,
        'events': samples.length,
        'finished': positives,
        'contextLayout': ContextFeatures.version,
        'trackEncoder': 'style32-whitened-0.3',
        'modelVer': ver,
        'validationAuc': report.validationAuc.isFinite ? report.validationAuc : null,
        'validationLogLoss': report.validationLogLoss.isFinite ? report.validationLogLoss : null,
      });
      return FmRetrainResult(FmRetrainStatus.trained, samples: samples.length, positives: positives, report: report);
    } finally {
      model.dispose();
    }
  }

  Future<String?> _newestModelVer() async {
    final r = await db
        .customSelect('SELECT model_ver FROM embedding ORDER BY analyzed_at DESC LIMIT 1')
        .getSingleOrNull();
    return r?.read<String>('model_ver');
  }
}
