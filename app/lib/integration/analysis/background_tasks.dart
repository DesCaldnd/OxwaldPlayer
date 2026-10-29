import 'dart:async';

import 'package:oxwald_data/oxwald_data.dart';

import 'analysis_log.dart';
import 'analysis_models.dart';
import 'analysis_runner.dart';
import 'fm_retrain.dart';
import 'paths.dart';
import 'progress_notifier.dart';

/// Everything a background task needs from the platform (production: [ProductionTaskEnvironment]).
abstract interface class TaskEnvironment {
  /// Opens the app database file in this isolate.
  Future<OxwaldDatabase> openDatabase();

  Future<TrackAnalyzer> createAnalyzer();

  /// Sends progress to the app (WorkManager progress) and to the notification.
  Future<void> reportProgress(AnalysisRunProgress p);

  /// The task is over: remove the progress notification.
  Future<void> finished();

  void log(String line);

  int nowMs();
}

/// Currently running analysis of this isolate, so `onTaskStopped` can cancel it.
AnalysisRunner? _activeRunner;
AnalysisLog? _activeJournal;

/// Called when WorkManager stops the worker (constraints lost, user cancelled, quota): the run ends after the
/// current track; the next run resumes from the remaining pending tracks.
void cancelActiveAnalysis() => _activeRunner?.cancel();

/// `onTaskStopped` of the WorkManager isolate: records why the OS stopped the worker in the analysis log (awaited, so
/// the entry is stored before the engine is torn down), then cancels the run.
Future<void> onWorkerStopped(String task, Object reason) async {
  await _activeJournal?.add('worker_stopped', 'WorkManager stopped $task: $reason');
  cancelActiveAnalysis();
}

/// Runs WorkManager task [task]. Returns false when the task should be retried with back-off (only the periodic job
/// when its models could not be loaded or it crashed), true otherwise (including a cancelled or partly failed run:
/// those resume on the next run). The «run now» job never asks for a retry: a retry would hide a failure behind an
/// invisible «enqueued» job (and `ExistingWorkPolicy.keep` would then swallow the next button press); its failure is
/// in the analysis log instead.
Future<bool> runBackgroundTask(
  String task,
  TaskEnvironment env, {
  Duration progressInterval = const Duration(seconds: 1),
}) async {
  switch (task) {
    case AnalysisTasks.periodic || AnalysisTasks.now:
      return _runAnalysis(task, env, progressInterval);
    case AnalysisTasks.fmRetrain:
      return _runFmRetrain(env);
    default:
      env.log('background: unknown task "$task"');
      return true;
  }
}

Future<bool> _runAnalysis(String task, TaskEnvironment env, Duration progressInterval) async {
  final retryable = task != AnalysisTasks.now;
  OxwaldDatabase? db;
  AnalysisRunner? runner;
  AnalysisLog? journal;
  StreamSubscription<AnalysisRunProgress>? sub;
  final watch = Stopwatch()..start();
  var result = true;
  String outcome = 'finished';
  try {
    db = await env.openDatabase();
    journal = AnalysisLog(db, source: task == AnalysisTasks.now ? 'worker.now' : 'worker.periodic');
    _activeJournal = journal;
    await journal.add('worker_start', 'task $task, database opened');
    final analyzer = await env.createAnalyzer();
    runner = AnalysisRunner(db: db, analyzer: analyzer, log: env.log, journal: journal);
    _activeRunner = runner;
    final throttle = ProgressThrottle(progressInterval, env.nowMs);
    sub = runner.progress.listen((p) {
      if (p.phase == AnalysisPhase.analyzing && !throttle.ready()) return;
      unawaited(env.reportProgress(p).catchError((Object e) => env.log('progress: $e')));
    });
    final stats = await runner.run();
    // The stream delivers asynchronously: send the final «done» state explicitly so the app always sees it.
    await sub.cancel();
    sub = null;
    final last = runner.lastProgress;
    if (last != null) await env.reportProgress(last).catchError((Object e) => env.log('progress: $e'));
    result = !(retryable && stats.error != null && stats.error!.startsWith('init'));
    outcome = stats.error ?? (stats.cancelled ? 'cancelled' : 'finished');
    return result;
  } catch (e, st) {
    env.log('background analysis failed: $e\n$st');
    await journal?.add('worker_error', '$e\n${st.toString().trim().split('\n').take(6).join('\n')}');
    result = !retryable;
    outcome = 'crashed: $e';
    return result;
  } finally {
    _activeRunner = null;
    _activeJournal = null;
    await sub?.cancel();
    await runner?.dispose();
    try {
      await env.finished();
    } catch (_) {}
    await journal?.add(
      'worker_end',
      '$outcome in ${(watch.elapsedMilliseconds / 1000).toStringAsFixed(1)} s, '
          '${result ? 'success' : 'asking WorkManager for a retry'}',
    );
    await db?.close();
  }
}

Future<bool> _runFmRetrain(TaskEnvironment env) async {
  OxwaldDatabase? db;
  try {
    db = await env.openDatabase();
    final result = await FmRetrainJob(db: db).run();
    env.log('fm retrain: $result');
    return true;
  } catch (e, st) {
    env.log('fm retrain failed: $e\n$st');
    return false;
  } finally {
    await db?.close();
  }
}
