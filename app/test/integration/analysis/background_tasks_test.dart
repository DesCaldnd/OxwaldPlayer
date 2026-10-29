import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/bootstrap/app_services.dart' as bootstrap;
import 'package:oxwald_app/integration/analysis/analysis_log.dart';
import 'package:oxwald_app/integration/analysis/analysis_models.dart';
import 'package:oxwald_app/integration/analysis/analysis_runner.dart';
import 'package:oxwald_app/integration/analysis/analysis_store.dart';
import 'package:oxwald_app/integration/analysis/background_tasks.dart';
import 'package:oxwald_app/integration/analysis/paths.dart';
import 'package:oxwald_app/integration/analysis/progress_notifier.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_ml/oxwald_ml.dart';

import 'analysis_fakes.dart';

class FakeEnv implements TaskEnvironment {
  FakeEnv(this.file, this.analyzer);

  final File file;
  final FakeAnalyzer analyzer;
  final progress = <AnalysisRunProgress>[];
  final logs = <String>[];
  var finishedCalls = 0;
  var opened = 0;
  Object? openError;
  Object? analyzerError;
  Object? progressError;
  var now = 0;

  @override
  Future<OxwaldDatabase> openDatabase() async {
    opened++;
    if (openError != null) throw openError!;
    return OxwaldDatabase(NativeDatabase(file));
  }

  @override
  Future<TrackAnalyzer> createAnalyzer() async {
    if (analyzerError != null) throw analyzerError!;
    return analyzer;
  }

  @override
  Future<void> reportProgress(AnalysisRunProgress p) async {
    progress.add(p);
    if (progressError != null) throw progressError!;
  }

  @override
  Future<void> finished() async => finishedCalls++;

  @override
  void log(String line) => logs.add(line);

  @override
  int nowMs() => now;
}

void main() {
  late Directory dir;
  late File file;
  late FakeAnalyzer analyzer;
  late FakeEnv env;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('oxw_bg');
    file = File('${dir.path}/$kDatabaseFileName');
    analyzer = FakeAnalyzer();
    env = FakeEnv(file, analyzer);
    final db = OxwaldDatabase(NativeDatabase(file));
    await addTracks(db, 3);
    await db.close();
  });
  tearDown(() => dir.delete(recursive: true));

  Future<T> withDb<T>(Future<T> Function(OxwaldDatabase db) f) async {
    final db = OxwaldDatabase(NativeDatabase(file));
    try {
      return await f(db);
    } finally {
      await db.close();
    }
  }

  test('the background isolate opens the same database file as the app', () {
    expect(kDatabaseFileName, bootstrap.databaseFileName);
  });

  test('task names are distinct', () {
    final names = {AnalysisTasks.periodic, AnalysisTasks.now, AnalysisTasks.fmRetrain};
    expect(names, hasLength(3));
  });

  for (final task in [AnalysisTasks.periodic, AnalysisTasks.now]) {
    test('$task analyses the pending tracks, reports progress and cleans up', () async {
      final ok = await runBackgroundTask(task, env, progressInterval: Duration.zero);

      expect(ok, isTrue);
      expect(analyzer.calls, hasLength(3));
      expect(env.progress.last.phase, AnalysisPhase.done);
      expect(env.progress.last.done, 3);
      expect(env.progress.where((p) => p.phase == AnalysisPhase.analyzing), isNotEmpty);
      expect(env.finishedCalls, 1);
      final stats = await withDb((db) => AnalysisStore(db).lastRun());
      expect(stats!.processed, 3);
      expect(await withDb((db) => db.embeddingsDao.all()), hasLength(3));
    });
  }

  test('progress is throttled while analysing but the last update always goes out', () async {
    env.now = 0;
    await runBackgroundTask(AnalysisTasks.now, env, progressInterval: const Duration(hours: 1));
    final analysing = env.progress.where((p) => p.phase == AnalysisPhase.analyzing).length;
    expect(analysing, 1, reason: 'only the first update inside the interval');
    expect(env.progress.last.phase, AnalysisPhase.done);
  });

  test('ProgressThrottle lets one update per interval through', () {
    var t = 0;
    final th = ProgressThrottle(const Duration(milliseconds: 1000), () => t);
    expect(th.ready(), isTrue);
    t = 500;
    expect(th.ready(), isFalse);
    t = 1000;
    expect(th.ready(), isTrue);
    t = 1999;
    expect(th.ready(), isFalse);
  });

  test('a failing progress sink does not break the run', () async {
    env.progressError = StateError('no plugin');
    final ok = await runBackgroundTask(AnalysisTasks.now, env, progressInterval: Duration.zero);
    expect(ok, isTrue);
    expect(env.logs.any((l) => l.contains('progress:')), isTrue);
    expect(await withDb((db) => db.embeddingsDao.all()), hasLength(3));
  });

  test('models that cannot be loaded ask WorkManager for a retry', () async {
    analyzer.initError = StateError('asset missing');
    expect(await runBackgroundTask(AnalysisTasks.periodic, env), isFalse);
    expect(env.finishedCalls, 1);
  });

  test('«run now» never asks for a retry: a retry would hide the failure in an invisible queued job', () async {
    analyzer.initError = StateError('asset missing');
    expect(await runBackgroundTask(AnalysisTasks.now, env), isTrue);
    env.analyzerError = StateError('no models');
    expect(await runBackgroundTask(AnalysisTasks.now, env), isTrue);
    final log = await withDb((db) => AnalysisLog(db).entries());
    expect(log.map((e) => e.kind), containsAll(['init_failed', 'worker_error', 'worker_end']));
    expect(log.where((e) => e.kind == 'worker_end').last.message, contains('crashed'));
    expect(log.first.source, 'worker.now');
  });

  test('the worker leaves its trail in the analysis log: start, models, tracks, end', () async {
    await runBackgroundTask(AnalysisTasks.periodic, env, progressInterval: Duration.zero);
    final log = await withDb((db) => AnalysisLog(db).entries());
    expect(
      log.map((e) => e.kind),
      containsAllInOrder(['worker_start', 'job_start', 'models', 'queue', 'job_end', 'worker_end']),
    );
    expect(log.first.source, 'worker.periodic');
    expect(log.first.message, contains(AnalysisTasks.periodic));
    expect(log.last.message, contains('success'));
  });

  test('onWorkerStopped records why WorkManager stopped the worker and cancels the run', () async {
    final started = Completer<void>();
    final release = Completer<void>();
    analyzer.hook = (path, d, call) async {
      if (call == 1) {
        started.complete();
        await release.future;
      }
      return EmbedSuccess(fakeEmbedding(call), const [], const []);
    };
    final run = runBackgroundTask(AnalysisTasks.now, env, progressInterval: Duration.zero);
    await started.future;
    await onWorkerStopped(AnalysisTasks.now, 'timeout');
    release.complete();
    await run;
    final log = await withDb((db) => AnalysisLog(db).entries());
    expect(log.firstWhere((e) => e.kind == 'worker_stopped').message, contains('timeout'));
    expect((await withDb((db) => AnalysisStore(db).lastRun()))!.cancelled, isTrue);
    await onWorkerStopped(AnalysisTasks.now, 'again'); // no run: harmless
  });

  test('environment failures ask for a retry and are logged', () async {
    env.analyzerError = StateError('no models');
    expect(await runBackgroundTask(AnalysisTasks.periodic, env), isFalse);
    expect(env.logs.single, contains('background analysis failed'));

    env.openError = StateError('db locked');
    expect(await runBackgroundTask(AnalysisTasks.fmRetrain, env), isFalse);
    expect(env.logs.last, contains('fm retrain failed'));
  });

  test('a partly failing run still succeeds (failures are retried by later runs)', () async {
    analyzer.failing.add('/m/1.mp3');
    expect(await runBackgroundTask(AnalysisTasks.periodic, env), isTrue);
    final stats = await withDb((db) => AnalysisStore(db).lastRun());
    expect(stats!.failed, 1);
  });

  test('onTaskStopped: cancelActiveAnalysis ends the run after the current track; the rest resumes later', () async {
    final started = Completer<void>();
    final release = Completer<void>();
    analyzer.hook = (path, d, call) async {
      if (call == 1) {
        started.complete();
        await release.future;
      }
      return EmbedSuccess(fakeEmbedding(call), const [], const []);
    };
    final run = runBackgroundTask(AnalysisTasks.now, env, progressInterval: Duration.zero);
    await started.future;
    cancelActiveAnalysis();
    release.complete();
    expect(await run, isTrue);

    final stats = await withDb((db) => AnalysisStore(db).lastRun());
    expect(stats!.cancelled, isTrue);
    expect(stats.processed, 1);
    expect(stats.remaining, 2);

    analyzer.hook = null;
    await runBackgroundTask(AnalysisTasks.periodic, env);
    expect(await withDb((db) => db.embeddingsDao.all()), hasLength(3));
  });

  test('cancelActiveAnalysis without a run is a no-op', () {
    cancelActiveAnalysis();
  });

  test('the FM retrain task runs the job (no projection yet -> nothing trained) and closes the database', () async {
    expect(await runBackgroundTask(AnalysisTasks.fmRetrain, env), isTrue);
    expect(env.logs.single, contains('noProjector'));
    expect(env.opened, 1);
  });

  test('unknown tasks are ignored', () async {
    expect(await runBackgroundTask('mystery', env), isTrue);
    expect(env.opened, 0);
    expect(env.logs.single, contains('unknown task'));
  });
}
