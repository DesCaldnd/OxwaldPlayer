import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/integration/analysis/analysis_controller.dart';
import 'package:oxwald_app/integration/analysis/analysis_log.dart';
import 'package:oxwald_app/integration/analysis/analysis_models.dart';
import 'package:oxwald_app/integration/analysis/analysis_runner.dart';
import 'package:oxwald_app/integration/analysis/analysis_scheduler.dart';
import 'package:oxwald_app/integration/analysis/analysis_store.dart';
import 'package:oxwald_app/integration/analysis/paths.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_ml/oxwald_ml.dart';
import 'package:oxwald_platform/oxwald_platform.dart' show PcmDecodeException;

import 'analysis_fakes.dart';
import 'analysis_scheduler_test.dart' show FakePort;

class DiagAnalyzer extends FakeAnalyzer implements AnalyzerDiagnostics {
  Completer<void>? initGate;
  void Function(String)? listener;
  Duration? embedDelay;

  @override
  set onEvent(void Function(String message)? l) => listener = l;

  @override
  String describe() => 'EP: test; mel: dart';

  @override
  Future<void> init() async {
    listener?.call('loading effnet');
    await super.init();
    if (initGate != null) await initGate!.future;
  }

  @override
  Future<EmbedResult> embed(String path, int durationMs) async {
    if (embedDelay != null) await Future<void>.delayed(embedDelay!);
    return super.embed(path, durationMs);
  }
}

void main() {
  late OxwaldDatabase db;
  late DiagAnalyzer analyzer;
  late AnalysisLog journal;

  setUp(() {
    db = openMemoryDb();
    analyzer = DiagAnalyzer();
    journal = AnalysisLog(db, source: 'worker.now');
  });
  tearDown(() => db.close());

  AnalysisRunner runner({AnalysisConfig config = const AnalysisConfig()}) => AnalysisRunner(
    db: db,
    analyzer: analyzer,
    journal: journal,
    config: config,
    reindex: () async {},
    fitter: (b, m, i) async => Uint8List(0),
  );

  group('journal of a run', () {
    test('records start, models (with backend and model events), queue, tracks and the summary', () async {
      await addTracks(db, 5);
      await runner().run();
      final e = await journal.entries();
      expect(
        e.map((x) => x.kind),
        containsAllInOrder(['job_start', 'model', 'models', 'queue', 'track_ok', 'job_end']),
      );
      expect(e.firstWhere((x) => x.kind == 'models').message, allOf(contains('loaded in'), contains('EP: test')));
      expect(e.firstWhere((x) => x.kind == 'queue').message, contains('5 to analyse'));
      expect(e.where((x) => x.kind == 'track_ok'), hasLength(3), reason: 'the first three successes are logged');
      expect(e.last.message, allOf(startsWith('completed: 5 ok, 0 failed'), contains('5 analysed in total')));
    });

    test('a failing track is logged with id, title, path and the reason', () async {
      await addTracks(db, 3);
      analyzer.failing.add('/m/1.mp3');
      await runner().run();
      final fail = (await journal.entries()).singleWhere((x) => x.kind == 'track_fail');
      expect(fail.message, allOf(contains('/m/1.mp3'), contains('Title of /m/1.mp3'), contains('no fragment')));
      expect(fail.message, contains('attempt 1'));
    });

    test('an exception of the analyzer is logged as the reason', () async {
      await addTracks(db, 2);
      analyzer.throwing.add('/m/0.mp3');
      await runner().run();
      expect((await journal.entries()).firstWhere((x) => x.kind == 'track_fail').message, contains('threw: Bad state'));
    });

    test('model loading failure is logged with the cause and ends the run', () async {
      await addTracks(db, 2);
      analyzer.initError = StateError('asset missing');
      final stats = await runner().run();
      expect(stats.error, startsWith('init'));
      final e = await journal.entries();
      expect(e.firstWhere((x) => x.kind == 'init_failed').message, contains('asset missing'));
      expect(e.last.kind, 'job_end');
      expect(e.last.message, startsWith('error:'));
    });

    test('model loading that never finishes times out instead of hanging', () async {
      await addTracks(db, 2);
      analyzer.initGate = Completer<void>();
      final stats = await runner(config: const AnalysisConfig(initTimeout: Duration(milliseconds: 50))).run();
      expect(stats.error, contains('TimeoutException'));
      expect((await journal.entries()).firstWhere((x) => x.kind == 'init_failed').message, contains('model loading'));
    });

    test('a track that never finishes times out and counts as a failure', () async {
      await addTracks(db, 1);
      analyzer.embedDelay = const Duration(seconds: 5);
      final stats = await runner(config: const AnalysisConfig(trackTimeout: Duration(milliseconds: 30))).run();
      expect(stats.failed, 1);
      expect((await journal.entries()).firstWhere((x) => x.kind == 'track_fail').message, contains('TimeoutException'));
    });

    test('a stuck stage is reported by the heartbeat', () async {
      await addTracks(db, 1);
      analyzer.initGate = Completer<void>();
      final run = runner(
        config: const AnalysisConfig(stageHeartbeat: Duration(milliseconds: 20), initTimeout: Duration(seconds: 5)),
      ).run();
      await Future<void>.delayed(const Duration(milliseconds: 120));
      analyzer.initGate!.complete();
      await run;
      final stuck = (await journal.entries()).where((x) => x.kind == 'stuck?').toList();
      expect(stuck, isNotEmpty);
      expect(stuck.first.message, contains('loading models'));
    });

    test('the first progress event has no total yet (indeterminate notification while models load)', () async {
      await addTracks(db, 2);
      final r = runner();
      final events = <AnalysisRunProgress>[];
      final sub = r.progress.listen(events.add);
      await r.run();
      await pumpEventQueue();
      await sub.cancel();
      expect(events.first.total, 0);
      expect(events.any((e) => e.total == 2), isTrue);
    });
  });

  group('systemic failures', () {
    test('a run where the first tracks all fail stops early and does not use up the tracks attempts', () async {
      await addTracks(db, 40);
      for (var i = 0; i < 40; i++) {
        analyzer.failing.add('/m/$i.mp3');
      }
      final stats = await runner().run();
      expect(analyzer.calls, hasLength(6), reason: 'stopped after abortAfterConsecutiveFailures');
      expect(stats.error, startsWith('systemic'));
      expect(stats.debugLine, contains('ошибка: systemic'));
      expect((await journal.entries()).map((e) => e.kind), contains('abort'));

      // The attempts were given back: after the cause is fixed everything is analysed in the next run.
      expect(await AnalysisStore(db).loadFailures(analyzer.modelVer), isEmpty);
      analyzer.failing.clear();
      analyzer.calls.clear();
      final next = await runner().run();
      expect(next.processed, 40);
      expect(next.skippedBroken, 0);
    });

    test('non-finite model output of one album is a data problem: the run goes on', () async {
      await addTracks(db, 20, prefix: '/m/Disturbed/');
      analyzer.hook = (path, d, call) async => call <= 12
          ? EmbedFailure(
              'non-finite model output (arousal_valence_deam.arousal: 3 of 3 values)',
              const [],
              error: const NonFiniteOutputException('arousal_valence_deam.arousal', 3, 3),
              decodedFormats: const ['96000 Hz, 2 ch, PCM_24BIT_PACKED'],
            )
          : EmbedSuccess(fakeEmbedding(path.hashCode, modelVer: analyzer.modelVer), const [], const []);
      final stats = await runner().run();
      expect(stats.error, isNull);
      expect(analyzer.calls, hasLength(20));
      expect(stats.failed, 12);
      expect(stats.processed, 8);
      final fails = (await journal.entries()).where((e) => e.kind == 'track_fail');
      expect(fails.first.message, contains('96000 Hz, 2 ch, PCM_24BIT_PACKED'));
      expect(fails.first.message, contains('non-finite model output'));
    });

    test('six per-file decode errors in one folder are not systemic, across three folders they are', () async {
      EmbedResult decodeFail(String path) => EmbedFailure('no fragment could be decoded', [
        FragmentFailure(const AudioFragment(0, 10), PcmDecodeException(path, 'decode_failed', 'x')),
      ]);
      await addTracks(db, 10, prefix: '/m/album/');
      analyzer.hook = (p, d, c) async => decodeFail(p);
      final stats = await runner().run();
      expect(stats.error, isNull, reason: 'one folder only: a bad album, not a dead decoder');
      expect(analyzer.calls, hasLength(10));
    });

    test('six decode errors spread over three folders are systemic', () async {
      EmbedResult decodeFail(String path) => EmbedFailure('no fragment could be decoded', [
        FragmentFailure(const AudioFragment(0, 10), PcmDecodeException(path, 'decode_failed', 'x')),
      ]);
      analyzer.hook = (p, d, c) async => decodeFail(p);
      for (final dir in ['a', 'b', 'c']) {
        await addTracks(db, 3, prefix: '/m/$dir/');
      }
      final stats = await runner(config: const AnalysisConfig(abortAfterConsecutiveFailures: 6)).run();
      expect(stats.error, startsWith('systemic'));
      expect(analyzer.calls, hasLength(7), reason: 'streak of 6 spans 2 folders; the 7th reaches the third');
    });

    test('failures after a success are file problems: the run goes on and the counters stay', () async {
      await addTracks(db, 12);
      for (var i = 1; i < 12; i++) {
        analyzer.failing.add('/m/$i.mp3');
      }
      final stats = await runner().run();
      expect(stats.error, isNull);
      expect(stats.processed, 1);
      expect(stats.failed, 11);
      expect((await AnalysisStore(db).loadFailures(analyzer.modelVer)), hasLength(11));
    });
  });

  group('run now scheduling', () {
    test('replaces a queued (stale) job, leaves a running one alone', () async {
      final port = FakePort();
      final s = AnalysisScheduler(port);
      port.states[AnalysisTasks.nowUnique] = JobState.enqueued;
      await s.runNow();
      expect(port.oneOff[AnalysisTasks.nowUnique]!.$4, isTrue, reason: 'replace, not keep');

      port.oneOff.clear();
      port.states[AnalysisTasks.nowUnique] = JobState.running;
      await s.runNow();
      expect(port.oneOff, isEmpty);
      expect(await s.nowState(), JobState.running);
    });
  });

  group('controller fallback and diagnostics', () {
    late FakePort port;
    late MlAnalysisController c;
    var runnersCreated = 0;

    MlAnalysisController make({
      FakePort? p,
      bool withRunner = true,
      Duration timeout = const Duration(milliseconds: 80),
    }) {
      port = p ?? FakePort();
      return MlAnalysisController(
        db: db,
        scheduler: AnalysisScheduler(port),
        modelVer: () async => 'ver-1',
        onlyCharging: () async => false,
        pollEvery: const Duration(milliseconds: 20),
        workerStartTimeout: timeout,
        createRunner: withRunner
            ? () async {
                runnersCreated++;
                return AnalysisRunner(
                  db: db,
                  analyzer: analyzer,
                  journal: AnalysisLog(db),
                  reindex: () async {},
                  fitter: (b, m, i) async => Uint8List(0),
                );
              }
            : null,
      );
    }

    setUp(() => runnersCreated = 0);
    tearDown(() => c.dispose());

    Future<void> until(bool Function() test) async {
      for (var i = 0; i < 200 && !test(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    }

    test('a job that cannot be scheduled is replaced by an in-app run that analyses the library', () async {
      c = make(p: _SchedulingFails());
      await addTracks(db, 3);
      final states = <bool>[];
      final sub = c.watch().listen((s) => states.add(s.running));
      await c.runNow();
      await until(() => !c.running);
      await sub.cancel();
      expect(runnersCreated, 1);
      expect((await c.refresh()).done, 3);
      expect(states, contains(true));
      final kinds = (await AnalysisLog(db).entries()).map((e) => e.kind);
      expect(kinds, containsAllInOrder(['run_now', 'schedule_failed', 'fallback', 'job_start', 'job_end']));
      expect(await c.debugLine(), startsWith('Анализ: 3 треков'));
    });

    test('a worker that never announces itself is cancelled and the app analyses instead', () async {
      c = make();
      await addTracks(db, 2);
      await c.runNow();
      expect(port.oneOff[AnalysisTasks.nowUnique], isNotNull);
      await until(() => runnersCreated == 1 && !c.running);
      expect(port.cancelled, [AnalysisTasks.nowUnique]);
      expect((await c.refresh()).done, 2);
      final e = await AnalysisLog(db).entries();
      expect(e.map((x) => x.kind), containsAll(['watchdog', 'fallback']));
      expect(e.firstWhere((x) => x.kind == 'watchdog').message, contains('state: none'));
    });

    test('a worker that announced itself is left alone', () async {
      c = make();
      await addTracks(db, 2);
      port.states[AnalysisTasks.nowUnique] = JobState.running;
      await c.runNow();
      await AnalysisLog(db, source: 'worker.now').add('worker_start', 'x');
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(runnersCreated, 0);
      expect(port.cancelled, isEmpty);
      expect(c.running, isTrue);
    });

    test('worker progress reports also count as a sign of life', () async {
      c = make();
      await addTracks(db, 2);
      port.states[AnalysisTasks.nowUnique] = JobState.running;
      await c.runNow();
      port.listener!(AnalysisTasks.nowUnique, const AnalysisRunProgress(done: 0, total: 2).toJson());
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(runnersCreated, 0);
    });

    test('no runner configured: the failure is logged and the state is not left running', () async {
      c = make(p: _SchedulingFails(), withRunner: false);
      await c.runNow();
      expect(c.running, isFalse);
      expect((await AnalysisLog(db).entries()).map((e) => e.kind), contains('fallback_unavailable'));
    });

    test('a failing in-app runner is logged and ends the running state', () async {
      c = MlAnalysisController(
        db: db,
        scheduler: AnalysisScheduler(_SchedulingFails()),
        modelVer: () async => 'ver-1',
        onlyCharging: () async => false,
        createRunner: () async => throw StateError('no models'),
      );
      await c.runNow();
      expect(c.running, isFalse);
      expect((await AnalysisLog(db).text()), contains('fallback_error: in-app analysis failed: Bad state: no models'));
    });

    test('logText / clearLog expose the journal to the settings screen', () async {
      c = make();
      await AnalysisLog(db).add('job_start', 'x');
      expect(await c.logText(), contains('job_start: x'));
      await c.clearLog();
      expect(await c.logText(), '');
    });

    test('foreign writes (another connection) are detected through data_version', () async {
      // Two connections on one file: the second plays the WorkManager isolate.
      final dir = await _tempDir();
      final a = OxwaldDatabase(_file(dir));
      final b = OxwaldDatabase(_file(dir));
      addTearDown(a.close);
      addTearDown(b.close);
      await addTracks(a, 2);
      final ctl = MlAnalysisController(
        db: a,
        scheduler: AnalysisScheduler(FakePort()),
        modelVer: () async => 'ver-1',
        onlyCharging: () async => false,
      );
      c = ctl;
      expect(await ctl.checkExternalWrites(), isFalse, reason: 'first call only records the version');
      expect(await ctl.checkExternalWrites(), isFalse);
      await addTracks(a, 1);
      expect(await ctl.checkExternalWrites(), isFalse, reason: 'own commits do not count');
      final streamed = <int>[];
      final sub = a.embeddingsDao.watchAnalyzedIds().listen((ids) => streamed.add(ids.length));
      await pumpEventQueue();
      final id = (await b.tracksDao.all()).first.id;
      final blobs = fakeEmbedding(1).toBlobs();
      await b.embeddingsDao.put(
        EmbeddingRow(
          trackId: id,
          backbone: blobs.backbone,
          mood: blobs.mood,
          style: blobs.style,
          valence: 5,
          arousal: 5,
          modelVer: 'ver-1',
          analyzedAt: 1,
        ),
      );
      expect(await ctl.checkExternalWrites(), isTrue);
      await pumpEventQueue();
      expect(streamed.last, 1, reason: 'drift streams were told about the foreign write');
      expect((await ctl.refresh()).done, 1);
      await sub.cancel();
    });
  });
}

class _SchedulingFails extends FakePort {
  @override
  Future<void> registerOneOff(
    String uniqueName,
    String taskName, {
    JobConstraints constraints = runNowConstraints,
    ForegroundNotice? notice,
    bool replace = false,
  }) async => throw StateError('requires FOREGROUND_SERVICE_DATA_SYNC');
}

Future<Directory> _tempDir() async {
  final dir = await Directory.systemTemp.createTemp('oxw_diag');
  addTearDown(() => dir.delete(recursive: true));
  return dir;
}

NativeDatabase _file(Directory dir) => NativeDatabase(File('${dir.path}/db.sqlite'));
