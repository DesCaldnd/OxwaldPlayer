import 'package:oxwald_context/oxwald_context.dart' show ContextFeatures;
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_ml/oxwald_ml.dart';
import 'package:oxwald_reco/oxwald_reco.dart';

import '../analysis/fm_retrain.dart' show FmTrackEncoder;

/// `ctx(c)` from the trained factorization machine (spec §8.4): the track block is the whitened PCA style vector
/// ([FmTrackEncoder], the same one the model was trained with), the context block is `ContextFeatures.encode`.
///
/// Tracks without a style vector (not analysed / no projection) score 0.5 (no information). Track features are
/// cached; the encoded context is cached for the last context seen.
class FmContextScorer implements ContextScorer {
  FmContextScorer({required this.model, required this.encoder, required Map<int, TrackVectors> vectors})
    : _vectors = vectors;

  final ContextModel model;
  final FmTrackEncoder encoder;
  final Map<int, TrackVectors> _vectors;
  final Map<int, List<double>?> _features = {};
  ListeningContext? _lastContext;
  List<double> _lastEncoded = const [];

  @override
  double finishProbability(int trackId, ListeningContext context) {
    final f = _features.putIfAbsent(trackId, () {
      final style = _vectors[trackId]?.style;
      return style == null || style.length < encoder.dims || style.every((x) => x == 0)
          ? null
          : encoder.fromStyle(style);
    });
    if (f == null) return 0.5;
    if (_lastContext != context) {
      _lastEncoded = ContextFeatures.encode(context);
      _lastContext = context;
    }
    final p = model.ctxScore(f, _lastEncoded, trackId: trackId);
    return p.isFinite ? p.clamp(0.0, 1.0) : 0.5;
  }
}

/// [RecoWeights] whose `w3` follows the number of events the FM was trained on rather than the number of events in
/// the snapshot (`Recommender` passes the latter to [contextWeight]): the model is retrained once a day, so the
/// weight must not grow with events it has not seen.
class TrainedOnWeights extends RecoWeights {
  TrainedOnWeights(this.trainedOnEvents, RecoWeights base)
    : super(
        sim: base.sim,
        taste: base.taste,
        contextMax: base.contextMax,
        like: base.like,
        recent: base.recent,
        skip: base.skip,
        fresh: base.fresh,
        contextMinEvents: base.contextMinEvents,
        contextTau: base.contextTau,
      );

  final int trainedOnEvents;

  @override
  double contextWeight(int playEvents) => super.contextWeight(trainedOnEvents);
}
