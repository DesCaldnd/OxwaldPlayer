import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/integration/analysis/analysis_models.dart';
import 'package:oxwald_app/integration/analysis/analysis_runner.dart';
import 'package:oxwald_app/integration/analysis/analysis_store.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_ml/oxwald_ml.dart';

import 'analysis_fakes.dart';

void main() {
  late OxwaldDatabase db;
  late FakeAnalyzer analyzer;
  late List<String> logs;
  late int reindexCalls;

  AnalysisRunner makeRunner({
    AnalysisConfig config = const AnalysisConfig(),
    ProjectorFitter? fitter,
    int Function()? micros,
  }) => AnalysisRunner(
    db: db,
    analyzer: analyzer,
    config: config,
    fitter: fitter ?? ((b, m, i) async => StyleProjector.fitFromBackbones(b, maxSamples: m, iterations: i).toBytes()),
    reindex: () async => reindexCalls++,
    log: logs.add,
    microsClock: micros,
  );

  setUp(() {
    db = openMemoryDb();
    analyzer = FakeAnalyzer();
    logs = [];
    reindexCalls = 0;
  });

  tearDown(() => db.close());

  group('pending selection', () {
    test('analyses only visible, present, non-DRM music tracks without an embedding of the model version', () async {
      final ids = await db.tracksDao.upsertAll([
        musicTrack('/a.mp3'),
        musicTrack('/b.mp3'),
        musicTrack('/book.mp3', kind: TrackKind.book),
        musicTrack('/hidden.mp3', hidden: true),
        musicTrack('/drm.m4p', drm: true),
        musicTrack('/gone.mp3'),
        musicTrack('/done.mp3'),
      ]);
      await db.tracksDao.markMissing([ids[5]], 5);
      final done = fakeEmbedding(1).toBlobs();
      await db.embeddingsDao.put(
        EmbeddingRow(
          trackId: ids[6],
          backbone: done.backbone,
          mood: done.mood,
          style: done.style,
          valence: 5,
          arousal: 5,
          modelVer: 'ver-1',
          analyzedAt: 1,
        ),
      );

      final stats = await makeRunner().run();

      expect(analyzer.calls, ['/a.mp3', '/b.mp3']);
      expect(stats.processed, 2);
      expect(stats.failed, 0);
      expect(stats.remaining, 0);
      expect(stats.analyzedTotal, 3);
      expect(stats.cancelled, isFalse);
      expect(stats.error, isNull);
    });

    test('stores blobs, valence and arousal', () async {
      final ids = await addTracks(db, 1);
      await makeRunner().run();

      final row = (await db.embeddingsDao.get(ids.single))!;
      final expected = fakeEmbedding('/m/0.mp3'.hashCode).toBlobs();
      expect(row.backbone, expected.backbone);
      expect(row.mood, expected.mood);
      expect(row.style, isEmpty, reason: 'no projection yet');
      expect(row.valence, 6.5);
      expect(row.arousal, 3.5);
      expect(row.modelVer, 'ver-1');
      expect(row.analyzedAt, db.clock.nowMs());
    });

    test('a new model version makes every track pending again and resets failure counts', () async {
      await addTracks(db, 3);
      analyzer.failing.add('/m/1.mp3');
      await makeRunner().run();
      expect(await db.embeddingsDao.pendingTrackIds('ver-1'), hasLength(1));

      analyzer
        ..modelVer = 'ver-2'
        ..failing.clear();
      final stats = await makeRunner().run();
      expect(stats.processed, 3);
      expect((await db.embeddingsDao.all(modelVer: 'ver-2')), hasLength(3));
    });

    test('tracks deleted between listing and analysis are skipped', () async {
      final ids = await addTracks(db, 2);
      analyzer.hook = (path, d, call) async {
        if (call == 1) await db.tracksDao.deleteByIds([ids[1]]);
        return EmbedSuccess(fakeEmbedding(call), const [], const []);
      };
      final stats = await makeRunner().run();
      expect(stats.processed, 1);
      expect(stats.remaining, 1);
    });
  });

  group('progress', () {
    test('reports done/total/current track and continues the counter of earlier runs', () async {
      await addTracks(db, 5);
      analyzer.hook = (path, d, call) async {
        if (call == 3) throw StateError('stop');
        return EmbedSuccess(fakeEmbedding(call), const [], const []);
      };
      final first = makeRunner();
      await first.run(); // call 3 throws -> failed; others fine, all 4 done
      analyzer.hook = null;

      // 4 analysed, one pending -> second run total = 4 + 1
      final events = <AnalysisRunProgress>[];
      final runner = makeRunner();
      final sub = runner.progress.listen(events.add);
      await runner.run();
      await pumpEventQueue();
      await sub.cancel();

      final analyzing = events.where((e) => e.phase == AnalysisPhase.analyzing && e.total > 0).toList();
      expect(analyzing.first.done, 4);
      expect(analyzing.first.total, 5);
      expect(analyzing.any((e) => e.currentTitle == 'Title of /m/2.mp3'), isTrue);
      expect(events.last.phase, AnalysisPhase.done);
      expect(events.last.done, 5);
      expect(events.last.total, 5);
      expect(runner.lastProgress, events.last);
    });

    test('emits every track of a run in order', () async {
      await addTracks(db, 3);
      final runner = makeRunner();
      final seen = <int>[];
      final sub = runner.progress.listen((p) {
        if (p.currentTrackId != null && p.phase == AnalysisPhase.analyzing) seen.add(p.done);
      });
      await runner.run();
      await pumpEventQueue();
      await sub.cancel();
      expect(seen, [0, 1, 2]);
    });
  });

  group('failures', () {
    test('a bad file does not stop the run; failures are counted and retried later, then given up', () async {
      await addTracks(db, 4);
      analyzer
        ..failing.add('/m/1.mp3')
        ..throwing.add('/m/2.mp3');

      var stats = await makeRunner().run();
      expect(stats.processed, 2);
      expect(stats.failed, 2);
      expect(stats.remaining, 2);
      expect(stats.reindexed, isTrue);
      expect(await AnalysisStore(db).loadFailures('ver-1'), {2: 1, 3: 1});

      stats = await makeRunner().run();
      expect(analyzer.calls.where((p) => p == '/m/1.mp3'), hasLength(2), reason: 'retried on the next run');
      expect(stats.failed, 2);
      stats = await makeRunner().run();
      expect(stats.failed, 2);
      expect(stats.skippedBroken, 0);

      final calls = analyzer.calls.length;
      stats = await makeRunner().run(); // attempts exhausted (3)
      expect(analyzer.calls.length, calls, reason: 'broken files are not attempted again');
      expect(stats.processed, 0);
      expect(stats.skippedBroken, 2);
      expect(stats.remaining, 2);
      expect(stats.reindexed, isFalse);
    });

    test('a file that works later clears its failure count', () async {
      await addTracks(db, 1);
      analyzer.failing.add('/m/0.mp3');
      await makeRunner().run();
      analyzer.failing.clear();
      final stats = await makeRunner().run();
      expect(stats.processed, 1);
      expect(await AnalysisStore(db).loadFailures('ver-1'), isEmpty);
    });

    test('a failing database write counts as a track failure', () async {
      final ids = await addTracks(db, 2);
      analyzer.hook = (path, d, call) async {
        if (call == 1) await db.tracksDao.deleteByIds([ids[0]]); // FK violation on put
        return EmbedSuccess(fakeEmbedding(call), const [], const []);
      };
      final stats = await makeRunner().run();
      expect(stats.failed, 1);
      expect(stats.processed, 1);
    });

    test('init failure ends the run with an error and stores it', () async {
      await addTracks(db, 2);
      analyzer.initError = StateError('model missing');
      final stats = await makeRunner().run();
      expect(stats.error, startsWith('init:'));
      expect(analyzer.calls, isEmpty);
      expect((await AnalysisStore(db).lastRun())!.error, stats.error);
    });
  });

  group('cancel and resume', () {
    test('cancel stops after the current track; the next run resumes the rest', () async {
      await addTracks(db, 5);
      late AnalysisRunner runner;
      analyzer.hook = (path, d, call) async {
        if (call == 2) runner.cancel();
        return EmbedSuccess(fakeEmbedding(call), const [], const []);
      };
      runner = makeRunner();
      var stats = await runner.run();
      expect(stats.cancelled, isTrue);
      expect(stats.processed, 2);
      expect(stats.remaining, 3);
      expect(stats.reindexed, isFalse, reason: 'cancelled runs skip the post steps');
      expect(reindexCalls, 0);
      expect(runner.isRunning, isFalse);

      analyzer.hook = null;
      analyzer.calls.clear();
      stats = await makeRunner().run();
      expect(analyzer.calls, ['/m/2.mp3', '/m/3.mp3', '/m/4.mp3']);
      expect(stats.cancelled, isFalse);
      expect(stats.analyzedTotal, 5);
      expect(reindexCalls, 1);
    });

    test('run() while running joins the running run', () async {
      await addTracks(db, 2);
      final gate = Completer<void>();
      analyzer.hook = (path, d, call) async {
        await gate.future;
        return EmbedSuccess(fakeEmbedding(call), const [], const []);
      };
      final runner = makeRunner();
      final a = runner.run();
      final b = runner.run();
      expect(identical(a, b), isTrue);
      expect(runner.isRunning, isTrue);
      gate.complete();
      await a;
      expect(analyzer.initCalls, 1);
    });

    test('dispose cancels a running run', () async {
      await addTracks(db, 3);
      late AnalysisRunner runner;
      analyzer.hook = (path, d, call) async {
        if (call == 1) unawaited(Future.microtask(() => runner.dispose()));
        return EmbedSuccess(fakeEmbedding(call), const [], const []);
      };
      runner = makeRunner();
      final stats = await runner.run();
      expect(stats.cancelled, isTrue);
      expect(stats.processed, lessThan(3));
    });
  });

  group('timing', () {
    test('average time per analysed track is measured, logged and persisted', () async {
      await addTracks(db, 4);
      var t = 0;
      analyzer.hook = (path, d, call) async {
        t += 1200000; // each track "takes" 1.2 s
        return EmbedSuccess(fakeEmbedding(call), const [], const []);
      };
      final stats = await makeRunner(micros: () => t).run();
      expect(stats.avgTrackMs, closeTo(1200, 0.001));
      expect(logs.any((l) => l.contains('avg 1200 ms/track')), isTrue);
      final saved = (await AnalysisStore(db).lastRun())!;
      expect(saved.avgTrackMs, closeTo(1200, 0.001));
      expect(saved.debugLine, 'Анализ: 4 треков, 1.20 с/трек, ошибок 0');
    });

    test('no average without successes', () async {
      await addTracks(db, 1);
      analyzer.failing.add('/m/0.mp3');
      final stats = await makeRunner().run();
      expect(stats.avgTrackMs, isNull);
      expect(stats.debugLine, contains('—'));
    });
  });

  group('style projection', () {
    const small = AnalysisConfig(minTracksForPca: 6, pcaMaxSamples: 8);

    test('thresholds: >= 200 tracks and none exists, or the library grew >= 20 %', () {
      const c = AnalysisConfig();
      expect(shouldFitProjector(199, null, c), isFalse);
      expect(shouldFitProjector(200, null, c), isTrue);
      expect(shouldFitProjector(5000, null, c), isTrue);
      expect(shouldFitProjector(200, 200, c), isFalse);
      expect(shouldFitProjector(239, 200, c), isFalse);
      expect(shouldFitProjector(240, 200, c), isTrue);
      expect(shouldFitProjector(299, 250, c), isFalse);
      expect(shouldFitProjector(300, 250, c), isTrue);
      expect(shouldFitProjector(150, 250, c), isFalse, reason: 'below the minimum');
    });

    test('is not fitted below the minimum', () async {
      await addTracks(db, 5);
      final stats = await makeRunner(config: small).run();
      expect(stats.projectorFitted, isFalse);
      expect(await AnalysisStore(db).loadPca('ver-1'), isNull);
    });

    test(
      'is fitted once enough tracks are analysed: stored in settings, styles backfilled, later tracks get styles',
      () async {
        await addTracks(db, 8);
        final fits = <int>[];
        Future<Uint8List> fitter(List<Float32List> b, int m, int i) async {
          fits.add(b.length);
          expect(m, 8);
          return StyleProjector.fitFromBackbones(b, maxSamples: m, iterations: i).toBytes();
        }

        final stats = await makeRunner(config: small, fitter: fitter).run();
        expect(stats.projectorFitted, isTrue);
        expect(fits, [8]);

        final stored = (await AnalysisStore(db).loadPca('ver-1'))!;
        expect(stored.meta.fittedOnCount, 8);
        expect(stored.meta.backfilled, isTrue);
        final projector = StyleProjector.fromBytes(stored.bytes);
        expect(projector.inputDims, 1280);

        for (final row in await db.embeddingsDao.all(modelVer: 'ver-1')) {
          expect(row.style, isNotEmpty);
          final style = Float16.decode(row.style);
          expect(style.length, projector.outputDims);
          final expected = projector.project(Float16.decode(row.backbone));
          for (var i = 0; i < expected.length; i++) {
            expect(style[i], closeTo(expected[i], 0.05 + expected[i].abs() * 0.01));
          }
        }

        // 1 new track: stored with a style right away, no refit (9 < 8 * 1.2)
        await db.tracksDao.upsertAll([musicTrack('/new.mp3')]);
        final again = await makeRunner(config: small, fitter: fitter).run();
        expect(again.projectorFitted, isFalse);
        expect(fits, [8]);
        final newRow = (await db.embeddingsDao.all(modelVer: 'ver-1')).firstWhere((r) => r.trackId == 9);
        expect(newRow.style, isNotEmpty);

        // two more -> 11 >= 9.6 -> refit
        await db.tracksDao.upsertAll([musicTrack('/n2.mp3'), musicTrack('/n3.mp3')]);
        final refit = await makeRunner(config: small, fitter: fitter).run();
        expect(refit.projectorFitted, isTrue);
        expect(fits, [8, 8]);
        expect((await AnalysisStore(db).loadPca('ver-1'))!.meta.fittedOnCount, 11);
      },
    );

    test('evenly spaced subsample of at most maxSamples backbones', () async {
      await addTracks(db, 20);
      int? samples;
      await makeRunner(
        config: const AnalysisConfig(minTracksForPca: 6, pcaMaxSamples: 10),
        fitter: (b, m, i) async {
          samples = b.length;
          return StyleProjector.fitFromBackbones(b, maxSamples: m, iterations: i).toBytes();
        },
      ).run();
      expect(samples, 10);
    });

    test('an interrupted backfill is completed by the next run', () async {
      await addTracks(db, 8);
      await makeRunner(config: small).run();
      final store = AnalysisStore(db);
      final pca = (await store.loadPca('ver-1'))!;
      // simulate: PCA saved but the process died before the styles were rewritten
      await store.savePca(pca.bytes, PcaMeta(modelVer: 'ver-1', fittedOnCount: 8, fittedAt: 1));
      for (final r in await db.embeddingsDao.all()) {
        await db.embeddingsDao.put(r.copyWith(style: Uint8List(0)));
      }

      final stats = await makeRunner(config: small).run();
      expect(stats.projectorFitted, isFalse);
      expect((await store.loadPca('ver-1'))!.meta.backfilled, isTrue);
      for (final row in await db.embeddingsDao.all()) {
        expect(row.style, isNotEmpty);
      }
    });

    test('a PCA of another model version or a corrupt one is ignored', () async {
      await addTracks(db, 2);
      final store = AnalysisStore(db);
      await store.savePca(Uint8List.fromList([1, 2, 3]), PcaMeta(modelVer: 'ver-1', fittedOnCount: 1, fittedAt: 1));
      await makeRunner(config: small).run(); // corrupt -> no projector, no crash
      expect((await db.embeddingsDao.all()).every((r) => r.style.isEmpty), isTrue);
      expect(await store.loadPca('other'), isNull);
    });

    test('the default fitter runs in an isolate', () async {
      final samples = [for (var s = 0; s < 6; s++) fakeEmbedding(s).backbone];
      final bytes = await fitProjectorInIsolate(samples, 1000, 3);
      expect(StyleProjector.fromBytes(bytes).inputDims, 1280);
    });
  });

  group('audiobook classifier extras', () {
    test('the library is re-indexed after a run that analysed tracks', () async {
      await addTracks(db, 2);
      final stats = await makeRunner().run();
      expect(stats.reindexed, isTrue);
      expect(reindexCalls, 1);
      final none = await makeRunner().run();
      expect(none.processed, 0);
      expect(none.reindexed, isFalse);
      expect(reindexCalls, 1);
    });

    test('embeddingExtras gives voiceScore and musicality of the stored mood vectors', () async {
      final ids = await addTracks(db, 2);
      analyzer.voiceByPath['/m/0.mp3'] = 0.97;
      await makeRunner().run();
      final extras = await embeddingExtras(db)(const []);
      expect(extras.keys, unorderedEquals(ids));
      expect(extras[ids[0]]!.voiceScore, closeTo(0.97, 0.001));
      expect(extras[ids[1]]!.voiceScore, closeTo(0.2, 0.001));
      expect(extras[ids[0]]!.musicality, closeTo(0.1, 0.001));
    });

    test('the default re-indexer feeds the extras to LibraryIndexer and survives an empty library', () async {
      await addTracks(db, 2);
      final runner = AnalysisRunner(db: db, analyzer: analyzer, fitter: fitProjectorInIsolate);
      final stats = await runner.run();
      expect(stats.reindexed, isTrue);
      expect(stats.error, isNull);
    });

    test('a long spoken-word track becomes a book once its voice score is known (+2 voice signal)', () async {
      final ids = await db.tracksDao.upsertAll([
        musicTrack('/x/lecture.mp3', durationMs: 25 * 60 * 1000),
        musicTrack('/x/long-song.mp3', durationMs: 25 * 60 * 1000),
      ]);
      analyzer.voiceByPath['/x/lecture.mp3'] = 0.95;
      analyzer.voiceByPath['/x/long-song.mp3'] = 0.1;
      expect((await db.tracksDao.byId(ids[0]))!.kind, TrackKind.music);

      final stats = await AnalysisRunner(db: db, analyzer: analyzer).run();

      expect(stats.reindexed, isTrue);
      expect((await db.tracksDao.byId(ids[0]))!.kind, TrackKind.book);
      expect((await db.tracksDao.byId(ids[1]))!.kind, TrackKind.music);
    });

    test('a failing re-index is reported in the stats, the embeddings stay', () async {
      await addTracks(db, 1);
      final runner = AnalysisRunner(db: db, analyzer: analyzer, reindex: () async => throw StateError('db busy'));
      final stats = await runner.run();
      expect(stats.error, contains('db busy'));
      expect(stats.processed, 1);
      expect(await db.embeddingsDao.all(), hasLength(1));
    });
  });

  test('stats and progress round-trip through JSON', () {
    const s = AnalysisRunStats(
      startedAt: 5,
      durationMs: 6,
      processed: 7,
      failed: 1,
      skippedBroken: 2,
      remaining: 3,
      analyzedTotal: 9,
      avgTrackMs: 1234.5,
      cancelled: true,
      projectorFitted: true,
      reindexed: true,
      error: 'x',
    );
    final r = AnalysisRunStats.decode(s.encode());
    expect(r.toJson(), s.toJson());
    expect(r.debugLine, 'Анализ: 7 треков, 1.23 с/трек, ошибок 1, прерван, ошибка: x');
    expect(s.toString(), s.debugLine);

    const p = AnalysisRunProgress(
      done: 3120,
      total: 4830,
      failed: 2,
      currentTrackId: 7,
      currentTitle: 'T',
      phase: AnalysisPhase.fittingStyle,
      avgTrackMs: 900,
    );
    final q = AnalysisRunProgress.fromJson(p.toJson());
    expect(q.toJson(), p.toJson());
    expect(q.finished, isFalse);
    expect(AnalysisRunProgress.fromJson(const {}).total, 0);
    expect(const AnalysisRunProgress(done: 1, total: 1, phase: AnalysisPhase.done).finished, isTrue);
    expect(p.toString(), contains('3120/4830'));
  });

  test('formatCount groups thousands with a no-break space', () {
    expect(formatCount(0), '0');
    expect(formatCount(999), '999');
    expect(formatCount(3120), '3 120');
    expect(formatCount(1234567), '1 234 567');
    expect(formatCount(-4830), '-4 830');
    expect(progressText(3120, 4830), '3 120 / 4 830');
  });

  test('FakeClock drives analyzedAt', () async {
    final clock = FakeClock(DateTime.utc(2030, 1, 1));
    final other = openMemoryDb(clock: clock);
    addTearDown(other.close);
    await addTracks(other, 1);
    await AnalysisRunner(db: other, analyzer: analyzer, reindex: () async {}).run();
    expect((await other.embeddingsDao.all()).single.analyzedAt, DateTime.utc(2030, 1, 1).millisecondsSinceEpoch);
  });
}
