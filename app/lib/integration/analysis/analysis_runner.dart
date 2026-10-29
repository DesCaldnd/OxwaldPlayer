import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Variable;
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_library/oxwald_library.dart';
import 'package:oxwald_ml/oxwald_ml.dart';

import 'analysis_log.dart';
import 'analysis_models.dart';
import 'analysis_store.dart';
import 'onnx_inference_port.dart';

/// What the runner needs from [MoodEmbedder] (a final class, faked in tests).
abstract interface class TrackAnalyzer {
  /// Value of `embedding.model_ver` for results of this analyzer.
  String get modelVer;

  /// Loads the models; may throw (missing asset…).
  Future<void> init();

  /// Never throws (see [MoodEmbedder.embed]).
  Future<EmbedResult> embed(String path, int durationMs);
}

/// Optional extra of a [TrackAnalyzer]: one line about the backend for the analysis log (execution providers,
/// mel front-end).
abstract interface class AnalyzerDiagnostics {
  String describe();

  /// Receives progress messages while the models load.
  set onEvent(void Function(String message)? listener);
}

class MoodTrackAnalyzer implements TrackAnalyzer, AnalyzerDiagnostics {
  MoodTrackAnalyzer(this.embedder);

  final MoodEmbedder embedder;

  @override
  set onEvent(void Function(String message)? listener) {
    final inference = embedder.inference;
    if (inference is OnnxInferencePort) inference.onEvent = listener;
  }

  @override
  String describe() {
    final inference = embedder.inference;
    final providers = inference is OnnxInferencePort ? inference.describeProviders() : inference.runtimeType;
    return 'EP: $providers; mel: ${embedder.melBackend}';
  }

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
    this.abortAfterConsecutiveFailures = 6,
    this.systemicFolders = 3,
    this.initTimeout = const Duration(minutes: 4),
    this.trackTimeout = const Duration(seconds: 90),
    this.stageHeartbeat = const Duration(seconds: 15),
  });

  /// Longest the model loading may take / one track may take / between «still in stage X» log lines.
  final Duration initTimeout, trackTimeout, stageHeartbeat;

  /// Fit the style projection once this many tracks are analysed.
  final int minTracksForPca;

  /// Refit when the analysed count reached `fittedOn × pcaGrowth` (≥ 20 % growth).
  final double pcaGrowth;
  final int pcaMaxSamples, pcaIterations;

  /// A track that failed this many times is skipped until the model version changes.
  final int maxAttempts;
  final int backfillChunk;

  /// A run that has not analysed a single track yet and fails this many tracks in a row is stopped: the cause is the
  /// environment (decoder, inference), not the files, so it must neither burn through the whole library nor count
  /// against the tracks' [maxAttempts] (which would exclude them for good).
  final int abortAfterConsecutiveFailures;

  /// ... and the failures span at least this many folders (or share one non-file cause, see `_looksSystemic`).
  final int systemicFolders;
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
    this.journal,
    int Function()? microsClock,
  }) : store = store ?? AnalysisStore(db),
       _reindex = reindex ?? (() => _libraryReindex(db)),
       _micros = microsClock ?? _systemMicros;

  final OxwaldDatabase db;
  final TrackAnalyzer analyzer;
  final AnalysisStore store;
  final ProjectorFitter fitter;
  final AnalysisConfig config;
  final void Function(String line)? log;

  /// Durable event log (see [AnalysisLog]); events are also sent to [log].
  final AnalysisLog? journal;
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

  Future<int> analyzedCount(String modelVer) => store.analyzedCount(modelVer);

  Future<void> _note(String kind, String message) async {
    log?.call('analysis[$kind]: $message');
    await journal?.add(kind, message);
  }

  static String _secs(num ms) => '${(ms / 1000).toStringAsFixed(2)} s';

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

    String stopReason(AnalysisRunStats s) => s.error != null
        ? (s.error!.startsWith('systemic') ? 'systemic failure' : 'error')
        : (s.cancelled ? 'cancelled' : 'completed');

    Future<void> noteFinish(AnalysisRunStats s) => _note(
      'job_end',
      '${stopReason(s)}: ${s.processed} ok, ${s.failed} failed, ${s.skippedBroken} skipped (too many failures), '
          '${s.remaining} left, ${s.analyzedTotal} analysed in total, '
          'avg ${s.avgTrackMs == null ? '-' : _secs(s.avgTrackMs!)}/track, total ${_secs(s.durationMs)}'
          '${s.projectorFitted ? ', style projector fitted' : ''}${s.reindexed ? ', library reindexed' : ''}'
          '${s.error == null ? '' : ', error: ${s.error}'}',
    );

    final stageWatch = Stopwatch()..start();
    var stage = 'starting';
    void enter(String name) {
      stage = name;
      stageWatch
        ..reset()
        ..start();
    }

    // «Still in stage X» every few seconds: a stuck native call shows up in the log even though nothing ever returns.
    final heartbeat = Timer.periodic(config.stageHeartbeat, (_) {
      unawaited(_note('stuck?', 'still in stage «$stage» after ${_secs(stageWatch.elapsedMilliseconds)}'));
    });
    try {
      return await _runStages(enter, finish, stopReason, noteFinish);
    } finally {
      heartbeat.cancel();
    }
  }

  Future<AnalysisRunStats> _runStages(
    void Function(String) enter,
    AnalysisRunStats Function({
      required int processed,
      required int failed,
      required int skippedBroken,
      required int remaining,
      required int analyzedTotal,
      required int analyzeMicros,
      bool projectorFitted,
      bool reindexed,
      String? error,
    })
    finish,
    String Function(AnalysisRunStats) stopReason,
    Future<void> Function(AnalysisRunStats) noteFinish,
  ) async {
    await _note('job_start', 'model set ${analyzer.modelVer}');
    // The notification shows an indeterminate bar until the total is known.
    _emit(AnalysisRunProgress(done: 0, total: 0));
    enter('loading models');
    final initWatch = Stopwatch()..start();
    try {
      final a0 = analyzer;
      if (a0 is AnalyzerDiagnostics) (a0 as AnalyzerDiagnostics).onEvent = (m) => unawaited(_note('model', m));
      await analyzer.init().timeout(
        config.initTimeout,
        onTimeout: () => throw TimeoutException('model loading', config.initTimeout),
      );
      final a = analyzer;
      final backend = a is AnalyzerDiagnostics ? (a as AnalyzerDiagnostics).describe() : null;
      await _note('models', 'loaded in ${_secs(initWatch.elapsedMilliseconds)}${backend == null ? '' : '; $backend'}');
    } catch (e, st) {
      await _note(
        'init_failed',
        'models could not be loaded after ${_secs(initWatch.elapsedMilliseconds)}: $e\n'
            '${_head(st)}',
      );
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
      await noteFinish(s);
      _emit(AnalysisRunProgress(done: 0, total: 0, phase: AnalysisPhase.done));
      return s;
    }

    final modelVer = analyzer.modelVer;
    enter('reading the queue');
    var processed = 0, failed = 0, analyzeMicros = 0, skippedBroken = 0;
    var remaining = 0, analyzedTotal = 0;
    var fitted = false, reindexed = false;
    String? error;
    final failures = await _loadFailures(modelVer);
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
      await _note(
        'queue',
        '${queue.length} to analyse, $analyzedBefore already analysed, $skippedBroken skipped (failed '
            '${config.maxAttempts}+ times)',
      );
      _emit(AnalysisRunProgress(done: done, total: total));

      // Consecutive failures since the last success (see AnalysisConfig.abortAfterConsecutiveFailures).
      final streak = <int>[];
      final streakFolders = <String>{};
      final streakCauses = <String>{};
      String? lastReason;
      var failureLogs = 0;
      for (final id in queue) {
        if (_cancelled) break;
        final Track? track;
        try {
          track = await db.tracksDao.byId(id);
        } catch (e) {
          await _note('track_skip', '#$id could not be read from the database: $e');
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
        enter('track #$id');
        final tick = _micros();
        var ok = false;
        var dataError = false;
        String cause = 'threw';
        String? reason;
        EmbedTimings timings = EmbedTimings.none;
        try {
          final res = await analyzer
              .embed(track.path, track.durationMs)
              .timeout(config.trackTimeout, onTimeout: () => throw TimeoutException('track #$id', config.trackTimeout));
          timings = res.timings;
          if (res is EmbedSuccess) {
            await _store(id, res.embedding, projector, modelVer);
            ok = true;
          } else {
            reason = '$res';
            if (res is EmbedFailure) {
              dataError = res.isDataError;
              cause = '${res.cause.runtimeType}';
              if (res.fragmentFailures.length > 1) {
                reason = '$reason (+${res.fragmentFailures.length - 1} more fragments)';
              }
            }
          }
        } catch (e) {
          reason = 'threw: $e';
          cause = '${e.runtimeType}';
        }
        final ms = (_micros() - tick) / 1000;
        if (ok) {
          analyzeMicros += _micros() - tick;
          processed++;
          done++;
          failures.remove(id);
          streak.clear();
          streakFolders.clear();
          streakCauses.clear();
          if (processed <= 3 || processed % 25 == 0) {
            await _note('track_ok', '#$id «${track.title}» ${_secs(ms)} ($timings), $processed ok so far');
          }
        } else {
          failed++;
          failedHere++;
          failures[id] = (failures[id] ?? 0) + 1;
          // A per-file data problem (NaN model output…) says nothing about the environment: it neither counts
          // towards nor resets the «systemic» streak.
          if (!dataError) {
            streak.add(id);
            streakFolders.add(_folderOf(track.path));
            streakCauses.add(cause);
          }
          lastReason = reason;
          // The first failures of a run are logged in full, later ones are sampled (a dead decoder fails them all).
          if (++failureLogs <= 20 || failureLogs % 10 == 0) {
            await _note(
              'track_fail',
              '#$id «${track.title}» ${track.path}: $reason ($timings, attempt ${failures[id]})',
            );
          }
          if (processed == 0 &&
              streak.length >= config.abortAfterConsecutiveFailures &&
              _looksSystemic(streakFolders, streakCauses)) {
            // Environment problem, not bad files: give the tracks their attempts back and stop.
            for (final s in streak) {
              final left = (failures[s] ?? 1) - 1;
              if (left <= 0) {
                failures.remove(s);
              } else {
                failures[s] = left;
              }
            }
            error = 'systemic: ${streak.length} tracks in a row failed, none succeeded; last: $lastReason';
            await _note('abort', error);
            break;
          }
        }
      }
      enter('saving results');
      remaining = queue.length - processed + skippedBroken; // failed and untouched tracks stay pending
      try {
        await store.saveFailures(modelVer, failures);
      } catch (e) {
        await _note('warn', 'failure counters were not saved: $e');
      }

      analyzedTotal = await analyzedCount(modelVer);
      enter('style projection and reindex');
      if (!_cancelled && error == null) {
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
      await _note('error', 'run aborted: $e\n${_head(st)}');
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
    await noteFinish(stats);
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

  /// Folder part of [path] (everything before the last `/`).
  static String _folderOf(String path) {
    final i = path.lastIndexOf('/');
    return i <= 0 ? '' : path.substring(0, i);
  }

  /// A failure streak points at the environment (decoder, inference) rather than at files when it spans at least
  /// [AnalysisConfig.systemicFolders] different folders (one album of odd files must not stop the run), or when all
  /// failures have one and the same cause that is not a per-file decode error.
  bool _looksSystemic(Set<String> folders, Set<String> causes) =>
      folders.length >= config.systemicFolders || (causes.length == 1 && causes.single != 'PcmDecodeException');

  /// First lines of a stack trace (the log keeps events short).
  static String _head(StackTrace st, [int lines = 5]) => st.toString().trim().split('\n').take(lines).join('\n');

  Future<Map<int, int>> _loadFailures(String modelVer) async {
    try {
      return await store.loadFailures(modelVer);
    } catch (e) {
      await _note('warn', 'failure counters could not be read: $e');
      return {};
    }
  }

  Future<void> _safeSave(AnalysisRunStats s) async {
    try {
      await store.saveLastRun(s);
    } catch (e) {
      await _note('warn', 'last run was not saved: $e');
    }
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

Future<void> _libraryReindex(OxwaldDatabase db) async {
  await LibraryIndexer(db, extras: embeddingExtras(db)).reindex();
}

/// True when the style projection must be (re)fitted: [analyzed] reached [AnalysisConfig.minTracksForPca] and either
/// none exists ([fittedOn] null) or the library grew by [AnalysisConfig.pcaGrowth] since the last fit.
bool shouldFitProjector(int analyzed, int? fittedOn, AnalysisConfig config) {
  if (analyzed < config.minTracksForPca) return false;
  if (fittedOn == null) return true;
  return analyzed >= fittedOn * config.pcaGrowth;
}
