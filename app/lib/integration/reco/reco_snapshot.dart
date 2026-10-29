import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:oxwald_context/oxwald_context.dart' show ContextFeatures;
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_ml/oxwald_ml.dart';
import 'package:oxwald_reco/oxwald_reco.dart';

import '../analysis/analysis_store.dart';
import '../analysis/fm_retrain.dart' show FmTrackEncoder;
import 'context_scoring.dart';
import 'liked_at.dart';

/// Which `ctx(c)` implementation a snapshot uses.
enum ContextScorerKind {
  /// Trained factorization machine (§8.4).
  fm,

  /// Context-profile lift (§7.5) built from the play events.
  lift,
}

/// Everything the recommender needs, loaded from the database at one moment. Immutable: the [recommender] is built
/// once from it and never changes; a changed library produces a new snapshot.
class RecoSnapshot {
  RecoSnapshot._({
    required this.recommender,
    required this.scorerKind,
    required this.builtAt,
    required this.trackCount,
    required this.vectorCount,
    required this.eventCount,
    required this.recentEvents,
    required ContextModel? model,
  }) : _model = model;

  final Recommender recommender;
  final ContextScorerKind scorerKind;
  final int builtAt;
  final int trackCount, vectorCount, eventCount;

  /// Events of the last [RecoSnapshotBuilder.recentWindow] (for the «recently played» exclusion).
  final List<PlayEvent> recentEvents;
  final ContextModel? _model;

  Map<int, TrackVectors> get vectors => recommender.vectors;

  /// Releases the native FM of this snapshot; call after the snapshot has been replaced.
  void dispose() => _model?.dispose();
}

/// Loads a [RecoSnapshot]: music tracks (present, not hidden), embeddings (+ style), play events, ratings and the
/// context model (settings `analysis.ctx_model`, falling back to the lift scorer).
class RecoSnapshotBuilder {
  RecoSnapshotBuilder({
    required this.db,
    this.isolateThreshold = 5000,
    this.preferNative = true,
    this.recentWindow = const Duration(hours: 2),
    this.config = const RecoConfig(),
    Future<Map<int, TrackVectors>> Function(List<EmbeddingBlobs> rows, Uint8List? projector)? decode,
  }) : _decode = decode;

  final OxwaldDatabase db;

  /// More tracks than this decode their embeddings in a background isolate.
  final int isolateThreshold;

  /// Passed to `ContextModel.fromBytes`.
  final bool preferNative;
  final Duration recentWindow;

  /// Base config; `moodWeight` and the `w3` rule are set per snapshot.
  final RecoConfig config;
  final Future<Map<int, TrackVectors>> Function(List<EmbeddingBlobs> rows, Uint8List? projector)? _decode;

  AnalysisStore get _store => AnalysisStore(db);

  Future<RecoSnapshot> build({
    required NoveltyBandit bandit,
    double moodWeight = defaultMoodWeight,
    math.Random? random,
  }) async {
    final now = db.clock.nowMs();
    final tracks = await db.tracksDao.all(const TrackFilter(kind: TrackKind.music));
    final events = await db.playEventsDao.eventsBetween(0, now + 1);
    final ratings = {
      for (final s in await db.statsDao.allStats())
        if (s.rating != Rating.none) s.trackId: s.rating,
    };
    // Like times (PlaylistService / rating listener), so the taste vector decays likes by age; unknown → now.
    final stored = await LikedAtStore(db).load();
    final likedAt = {
      for (final e in ratings.entries)
        if (e.value == Rating.like) e.key: stored[e.key] ?? now,
    };

    // The model version of the vectors: the PCA's (the FM was trained with it), else the newest analysed one.
    final store = _store;
    final pcaMetaRaw = await db.settingsDao.getString(AnalysisStore.pcaMetaKey);
    var ver = _pcaVer(pcaMetaRaw);
    ver ??=
        (await db.customSelect('SELECT model_ver FROM embedding ORDER BY analyzed_at DESC LIMIT 1').getSingleOrNull())
            ?.read<String>('model_ver');
    StyleProjector? projector;
    if (ver != null) {
      final pca = await store.loadPca(ver);
      if (pca != null) {
        try {
          projector = StyleProjector.fromBytes(pca.bytes);
        } on FormatException {
          projector = null;
        }
      }
    }
    final rows = ver == null ? const <EmbeddingRow>[] : await db.embeddingsDao.all(modelVer: ver);
    final ids = {for (final t in tracks) t.id};
    final blobs = [
      for (final r in rows)
        if (ids.contains(r.trackId))
          EmbeddingBlobs(
            r.trackId,
            r.mood,
            r.style,
            // The backbone is only needed to project a missing style.
            r.style.isEmpty && projector != null ? r.backbone : Uint8List(0),
            r.valence,
            r.arousal,
          ),
    ];
    final projectorBytes = projector?.toBytes();
    final decode = _decode;
    final vectors = decode != null
        ? await decode(blobs, projectorBytes)
        : blobs.length > isolateThreshold || tracks.length > isolateThreshold
        ? await Isolate.run(() => decodeEmbeddings(blobs, projectorBytes))
        : decodeEmbeddings(blobs, projectorBytes);

    final (model, encoder) = await _loadModel(store, projector, ver);
    ContextScorer? scorer;
    var weights = config.weights;
    var kind = ContextScorerKind.lift;
    if (model != null && encoder != null) {
      scorer = FmContextScorer(model: model, encoder: encoder, vectors: vectors);
      weights = TrainedOnWeights(model.trainedOnEvents, weights);
      kind = ContextScorerKind.fm;
    }
    final recommender = Recommender(
      tracks: tracks,
      vectors: vectors,
      clock: db.clock,
      random: random ?? math.Random(),
      events: events,
      ratings: ratings,
      likedAt: likedAt,
      config: RecoConfig(
        weights: weights,
        moodWeight: moodWeight,
        mmrLambda: config.mmrLambda,
        maxPerArtistInWindow: config.maxPerArtistInWindow,
        artistWindow: config.artistWindow,
        familiarListens: config.familiarListens,
        longNotHeard: config.longNotHeard,
        freshDays: config.freshDays,
        tasteHalfLife: config.tasteHalfLife,
        likeWeight: config.likeWeight,
        recentFull: config.recentFull,
        recentZero: config.recentZero,
        skipWindow: config.skipWindow,
        quickSkipMs: config.quickSkipMs,
        shortlist: config.shortlist,
        contextNeighbours: config.contextNeighbours,
      ),
      contextScorer: scorer,
      bandit: bandit,
    );
    final from = now - recentWindow.inMilliseconds;
    return RecoSnapshot._(
      recommender: recommender,
      scorerKind: kind,
      builtAt: now,
      trackCount: tracks.length,
      vectorCount: vectors.length,
      eventCount: events.length,
      recentEvents: [
        for (final e in events)
          if (e.startedAt >= from) e,
      ],
      model: model,
    );
  }

  static String? _pcaVer(String? raw) {
    if (raw == null) return null;
    try {
      return PcaMeta.fromJson(jsonDecode(raw) as Map<String, Object?>).modelVer;
    } on Object {
      return null;
    }
  }

  /// The stored FM when it is usable with the current projection; otherwise `(null, null)` and the lift scorer
  /// takes over (no model, untrained, built for another model version / context layout / track encoder).
  Future<(ContextModel?, FmTrackEncoder?)> _loadModel(
    AnalysisStore store,
    StyleProjector? projector,
    String? ver,
  ) async {
    if (projector == null) return (null, null);
    final bytes = await store.loadContextModelBytes();
    if (bytes == null) return (null, null);
    final meta = await store.contextModelMeta();
    if (meta != null &&
        ((meta['modelVer'] != null && meta['modelVer'] != ver) ||
            (meta['contextLayout'] != null && meta['contextLayout'] != ContextFeatures.version))) {
      return (null, null);
    }
    ContextModel? model;
    try {
      model = ContextModel.fromBytes(bytes, preferNative: preferNative);
      final encoder = FmTrackEncoder(projector);
      if (model.trainedOnEvents <= 0 ||
          model.layout.contextDims != ContextFeatures.length ||
          model.layout.trackDims != encoder.dims) {
        model.dispose();
        return (null, null);
      }
      return (model, encoder);
    } on Object {
      model?.dispose();
      return (null, null);
    }
  }
}

/// The columns of one `embedding` row needed to build [TrackVectors] (plain data, sendable to an isolate).
class EmbeddingBlobs {
  const EmbeddingBlobs(this.trackId, this.mood, this.style, this.backbone, this.valence, this.arousal);

  final int trackId;
  final Uint8List mood, style, backbone;
  final double valence, arousal;
}

/// Decodes [rows] into recommender vectors: normalized mood vector, style from the stored blob or projected from the
/// backbone with [projectorBytes] ([StyleProjector.toBytes]); rows that cannot be decoded or hold NaN / Inf are skipped. Top-level and
/// free of captured state, so it can run in an isolate.
Map<int, TrackVectors> decodeEmbeddings(List<EmbeddingBlobs> rows, Uint8List? projectorBytes) {
  final projector = projectorBytes == null ? null : StyleProjector.fromBytes(projectorBytes);
  final out = <int, TrackVectors>{};
  for (final r in rows) {
    try {
      final style = r.style.isNotEmpty
          ? Float16.decode(r.style)
          : (projector != null && r.backbone.isNotEmpty
                ? projector.project(Float16.decode(r.backbone))
                : Float32List(0));
      final v = TrackVectors(
        mood: MoodVector.normalize(Float16.decode(r.mood), r.valence, r.arousal),
        style: style,
        valence: r.valence,
        arousal: r.arousal,
      );
      if (v.isFinite) out[r.trackId] = v; // NaN / Inf rows (bad analyses) must not poison similarity
    } on Object {
      continue;
    }
  }
  // VectorIndex needs one dimensionality: tracks without a style (analysed before the projection existed) get a zero
  // style, which has cosine 0 with everything, i.e. their similarity is mood-only.
  var styleDims = 0;
  for (final v in out.values) {
    styleDims = math.max(styleDims, v.style.length);
  }
  for (final e in out.entries.toList()) {
    final v = e.value;
    if (v.style.length != styleDims) {
      out[e.key] = TrackVectors(mood: v.mood, style: Float32List(styleDims), valence: v.valence, arousal: v.arousal);
    }
  }
  return out;
}
