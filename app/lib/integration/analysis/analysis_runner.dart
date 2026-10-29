import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Variable;
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_library/oxwald_library.dart';
import 'package:oxwald_ml/oxwald_ml.dart';

import 'analysis_models.dart';
import 'analysis_store.dart';

/// What the runner needs from [MoodEmbedder] (a final class, faked in tests).
abstract interface class TrackAnalyzer {
  /// Value of `embedding.model_ver` for results of this analyzer.
  String get modelVer;

  /// Loads the models; may throw (missing asset…).
  Future<void> init();

  /// Never throws (see [MoodEmbedder.embed]).
  Future<EmbedResult> embed(String path, int durationMs);
}

class MoodTrackAnalyzer implements TrackAnalyzer {
  MoodTrackAnalyzer(this.embedder);

  final MoodEmbedder embedder;

  @override
  String get modelVer => embedder.modelVer;

  @override
  Future<void> init() => embedder.init();

  @override
  Future<EmbedResult> embed(String path, int durationMs) => embedder.embed(path, durationMs);
}

/// Thresholds of the analysis stack (spec §7.2).
class AnalysisConfig {
  const AnalysisConfig({
    this.minTracksForPca = 200,
    this.pcaGrowth = 1.2,
    this.pcaMaxSamples = 1000,
    this.pcaIterations = 15,
    this.maxAttempts = 3,
    this.backfillChunk = 100,
  });

  /// Fit the style projection once this many tracks are analysed.
  final int minTracksForPca;

  /// Refit when the analysed count reached `fittedOn × pcaGrowth` (≥ 20 % growth).
  final double pcaGrowth;
  final int pcaMaxSamples, pcaIterations;

  /// A track that failed this many times is skipped until the model version changes.
  final int maxAttempts;
  final int backfillChunk;
}

/// Fits a PCA on [backbones] and returns `StyleProjector.toBytes()`; runs off the UI isolate in production.
typedef ProjectorFitter = Future<Uint8List> Function(List<Float32List> backbones, int maxSamples, int iterations);

Future<Uint8List> fitProjectorInIsolate(List<Float32List> backbones, int maxSamples, int iterations) => Isolate.run(
  () => StyleProjector.fitFromBackbones(backbones, maxSamples: maxSamples, iterations: iterations).toBytes(),
);

/// Voice/musicality of every analysed track for the book classifier (`LibraryIndexer.extras`, the +2 voice signal).
ExtrasProvider embeddingExtras(OxwaldDatabase db) => (tracks) async {
  final rows = await db.customSelect('SELECT track_id, mood FROM embedding').get();
  final out = <int, TrackExtras>{};
  for (final r in rows) {
    final raw = Float16.decode(r.read<Uint8List>('mood'));
    if (raw.length != MoodVector.rawLength) continue;
    out[r.read<int>('track_id')] = TrackExtras(
      voiceScore: MoodVector.voiceScore(raw),
      musicality: MoodVector.musicality(raw),
    );
  }
  return out;
};

/// Spec §7.2 background analysis: embeds pending music tracks one at a time, stores float16 blobs, fits and applies
/// the style PCA and feeds the audiobook classifier. Resumable (pending = no embedding of the current model
/// version), cancellable between tracks, and a bad file only bumps its failure counter.
class AnalysisRunner {
  AnalysisRunner({
    required this.db,
    required this.analyzer,
    AnalysisStore? store,
    this.fitter = fitProjectorInIsolate,
    Future<void> Function()? reindex,
    this.config = const AnalysisConfig(),
    this.log,
    int Function()? microsClock,
  }) : store = store ?? AnalysisStore(db),
       _reindex = reindex ?? (() async => void await LibraryIndexer(db, extras: embeddingExtras(db)).reindex()),
       _micros = microsClock ?? _systemMicros;

  final OxwaldDatabase db;
  final TrackAnalyzer analyzer;
  final AnalysisStore store;
  final ProjectorFitter fitter;
  final AnalysisConfig config;
  final void Function(String line)? log;
  final Future<void> Function() _reindex;
  final int Function() _micros;

  static final Stopwatch _watch = Stopwatch()..start();
  static int _systemMicros() => _watch.elapsedMicroseconds;

  final _progress = StreamController<AnalysisRunProgress>.broadcast();
  Future<AnalysisRunStats>? _current;
  bool _cancelled = false;
  AnalysisRunProgress? _last;

  /// Progress of the running (or last) run.
  Stream<AnalysisRunProgress> get progress => _progress.stream;
  AnalysisRunProgress? get lastProgress => _last;
  bool get isRunning => _current != null;

  /// Stops after the current track; the run then returns with `cancelled: true`.
  void cancel() => _cancelled = true;

  Future<void> dispose() async {
    cancel();
    await _current;
    await _progress.close();
  }

  /// Runs the analysis; a second call while running joins the running one.
  Future<AnalysisRunStats> run() => _current ??= _run().whenComplete(() => _current = null);

  void _emit(AnalysisRunProgress p) {
    _last = p;
    if (!_progress.isClosed) _progress.add(p);
  }

  Future<int> analyzedCount(String modelVer) async {
    final r = await db
        .customSelect(
          'SELECT COUNT(*) AS c FROM embedding e JOIN track t ON t.id = e.track_id '
          'WHERE e.model_ver = ? AND t.kind = \'music\' AND t.hidden = 0 AND t.missing_since IS NULL',
          variables: [Variable<String>(modelVer)],
        )
        .getSingle();
    return r.read<int>('c');
  }

  Future<AnalysisRunStats> _run() async {
    _cancelled = false;
    final startedAt = db.clock.nowMs();
    final t0 = _micros();
    int elapsedMs() => (_micros() - t0) ~/ 1000;

    AnalysisRunStats finish({
      required int processed,
      required int failed,
      required int skippedBroken,
      required int remaining,
      required int analyzedTotal,
      required int analyzeMicros,
      bool projectorFitted = false,
      bool reindexed = false,
      String? error,
    }) {
      final stats = AnalysisRunStats(
        startedAt: startedAt,
        durationMs: elapsedMs(),
        processed: processed,
        failed: failed,
        skippedBroken: skippedBroken,
        remaining: remaining,
        analyzedTotal: analyzedTotal,
        avgTrackMs: processed == 0 ? null : analyzeMicros / processed / 1000,
        cancelled: _cancelled,
        projectorFitted: projectorFitted,
        reindexed: reindexed,
        error: error,
      );
      log?.call(
        'analysis: ${stats.processed} ok, ${stats.failed} failed, '
        'avg ${stats.avgTrackMs?.toStringAsFixed(0) ?? '-'} ms/track, ${stats.durationMs} ms total'
        '${error == null ? '' : ', error: $error'}',
      );
      return stats;
    }

    try {
      await analyzer.init();
    } catch (e) {
      final s = finish(
        processed: 0,
        failed: 0,
        skippedBroken: 0,
        remaining: 0,
        analyzedTotal: 0,
        analyzeMicros: 0,
        error: 'init: $e',
      );
      await _safeSave(s);
      _emit(AnalysisRunProgress(done: 0, total: 0, phase: AnalysisPhase.done));
      return s;
    }

    final modelVer = analyzer.modelVer;
    var processed = 0, failed = 0, analyzeMicros = 0, skippedBroken = 0;
    var remaining = 0, analyzedTotal = 0;
    var fitted = false, reindexed = false;
    String? error;
    final failures = await store.loadFailures(modelVer);
    try {
      var projector = await _loadProjector(modelVer);
      final analyzedBefore = await analyzedCount(modelVer);
      final pending = await db.embeddingsDao.pendingTrackIds(modelVer);
      final queue = <int>[];
      for (final id in pending) {
        if ((failures[id] ?? 0) >= config.maxAttempts) {
          skippedBroken++;
        } else {
          queue.add(id);
        }
      }
      final total = analyzedBefore + queue.length;
      var done = analyzedBefore;
      var failedHere = 0;
      _emit(AnalysisRunProgress(done: done, total: total));

      for (final id in queue) {
        if (_cancelled) break;
        final Track? track;
        try {
          track = await db.tracksDao.byId(id);
        } catch (_) {
          continue;
        }
        if (track == null) continue;
        _emit(
          AnalysisRunProgress(
            done: done,
            total: total,
            failed: failedHere,
            currentTrackId: id,
            currentTitle: track.title,
            avgTrackMs: processed == 0 ? null : analyzeMicros / processed / 1000,
          ),
        );
        final tick = _micros();
        var ok = false;
        try {
          final res = await analyzer.embed(track.path, track.durationMs);
          if (res is EmbedSuccess) {
            await _store(id, res.embedding, projector, modelVer);
            ok = true;
          } else {
            log?.call('analysis: track $id failed: $res');
          }
        } catch (e) {
          log?.call('analysis: track $id threw: $e');
        }
        if (ok) {
          analyzeMicros += _micros() - tick;
          processed++;
          done++;
          failures.remove(id);
        } else {
          failed++;
          failedHere++;
          failures[id] = (failures[id] ?? 0) + 1;
        }
      }
      remaining = queue.length - processed + skippedBroken; // failed and untouched tracks stay pending
      try {
        await store.saveFailures(modelVer, failures);
      } catch (_) {}

      analyzedTotal = await analyzedCount(modelVer);
      if (!_cancelled) {
        // 1. style projection: fit when enough tracks are analysed and none exists / the library grew ≥ 20 %.
        final meta = (await store.loadPca(modelVer))?.meta;
        if (shouldFitProjector(analyzedTotal, meta?.fittedOnCount, config)) {
          _emit(AnalysisRunProgress(done: done, total: total, failed: failedHere, phase: AnalysisPhase.fittingStyle));
          final bytes = await _fit(modelVer);
          if (bytes != null) {
            final m = PcaMeta(modelVer: modelVer, fittedOnCount: analyzedTotal, fittedAt: db.clock.nowMs());
            await store.savePca(bytes, m);
            projector = StyleProjector.fromBytes(bytes);
            await _backfill(projector, modelVer, done, total, failedHere);
            await store.markPcaBackfilled(m);
            fitted = true;
          }
        } else if (meta != null && !meta.backfilled && projector != null) {
          // An earlier run was stopped between saving the PCA and re-projecting the styles.
          await _backfill(projector, modelVer, done, total, failedHere);
          await store.markPcaBackfilled(meta);
        }
        // 2. audiobook classifier gets voice/musicality from the new embeddings.
        if (processed > 0) {
          _emit(AnalysisRunProgress(done: done, total: total, failed: failedHere, phase: AnalysisPhase.indexing));
          await _reindex();
          reindexed = true;
        }
      }
    } catch (e, st) {
      error = '$e';
      log?.call('analysis: run aborted: $e\n$st');
    }
    final stats = finish(
      processed: processed,
      failed: failed,
      skippedBroken: skippedBroken,
      remaining: remaining,
      analyzedTotal: analyzedTotal,
      analyzeMicros: analyzeMicros,
      projectorFitted: fitted,
      reindexed: reindexed,
      error: error,
    );
    await _safeSave(stats);
    _emit(
      AnalysisRunProgress(
        done: analyzedTotal,
        total: analyzedTotal + stats.remaining,
        failed: failed,
        phase: AnalysisPhase.done,
        avgTrackMs: stats.avgTrackMs,
      ),
    );
    return stats;
  }

  Future<void> _safeSave(AnalysisRunStats s) async {
    try {
      await store.saveLastRun(s);
    } catch (_) {}
  }

  Future<StyleProjector?> _loadProjector(String modelVer) async {
    final p = await store.loadPca(modelVer);
    if (p == null) return null;
    try {
      return StyleProjector.fromBytes(p.bytes);
    } on FormatException {
      return null;
    }
  }

  Future<void> _store(int trackId, TrackEmbedding e, StyleProjector? projector, String modelVer) async {
    final b = (projector == null ? e : e.withStyle(projector)).toBlobs();
    await db.embeddingsDao.put(
      EmbeddingRow(
        trackId: trackId,
        backbone: b.backbone,
        mood: b.mood,
        style: b.style,
        valence: e.valence,
        arousal: e.arousal,
        modelVer: modelVer,
        analyzedAt: db.clock.nowMs(),
      ),
    );
  }

  Future<List<int>> _embeddingIds(String modelVer) async {
    final rows = await db
        .customSelect(
          'SELECT track_id FROM embedding WHERE model_ver = ? ORDER BY track_id',
          variables: [Variable<String>(modelVer)],
        )
        .get();
    return [for (final r in rows) r.read<int>('track_id')];
  }

  /// PCA bytes fitted on an evenly spaced sample of at most [AnalysisConfig.pcaMaxSamples] stored backbones.
  Future<Uint8List?> _fit(String modelVer) async {
    final ids = await _embeddingIds(modelVer);
    final n = ids.length;
    final take = n <= config.pcaMaxSamples ? n : config.pcaMaxSamples;
    final samples = <Float32List>[];
    for (var i = 0; i < take; i++) {
      final row = await db.embeddingsDao.get(ids[(i * n) ~/ take]);
      if (row != null) samples.add(Float16.decode(row.backbone));
    }
    if (samples.length < 2) return null;
    return fitter(samples, config.pcaMaxSamples, config.pcaIterations);
  }

  Future<void> _backfill(StyleProjector projector, String modelVer, int done, int total, int failed) async {
    _emit(AnalysisRunProgress(done: done, total: total, failed: failed, phase: AnalysisPhase.backfillingStyle));
    final ids = await _embeddingIds(modelVer);
    for (var i = 0; i < ids.length; i += config.backfillChunk) {
      final part = ids.sublist(i, i + config.backfillChunk > ids.length ? ids.length : i + config.backfillChunk);
      await db.transaction(() async {
        for (final id in part) {
          final row = await db.embeddingsDao.get(id);
          if (row == null) continue;
          final style = Float16.encode(projector.project(Float16.decode(row.backbone)));
          await db.embeddingsDao.put(row.copyWith(style: style));
        }
      });
    }
  }
}

/// True when the style projection must be (re)fitted: [analyzed] reached [AnalysisConfig.minTracksForPca] and either
/// none exists ([fittedOn] null) or the library grew by [AnalysisConfig.pcaGrowth] since the last fit.
bool shouldFitProjector(int analyzed, int? fittedOn, AnalysisConfig config) {
  if (analyzed < config.minTracksForPca) return false;
  if (fittedOn == null) return true;
  return analyzed >= fittedOn * config.pcaGrowth;
}
