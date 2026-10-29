import 'dart:async';

import 'package:oxwald_data/oxwald_data.dart';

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

/// Called when WorkManager stops the worker (constraints lost, user cancelled, quota): the run ends after the
/// current track; the next run resumes from the remaining pending tracks.
void cancelActiveAnalysis() => _activeRunner?.cancel();

/// Runs WorkManager task [task]. Returns false when the task should be retried with back-off (the models could not
/// be loaded), true otherwise (including a cancelled or partly failed run: those resume on the next run).
Future<bool> runBackgroundTask(
  String task,
  TaskEnvironment env, {
  Duration progressInterval = const Duration(seconds: 1),
}) async {
  switch (task) {
    case AnalysisTasks.periodic || AnalysisTasks.now:
      return _runAnalysis(env, progressInterval);
    case AnalysisTasks.fmRetrain:
      return _runFmRetrain(env);
    default:
      env.log('background: unknown task "$task"');
      return true;
  }
}

Future<bool> _runAnalysis(TaskEnvironment env, Duration progressInterval) async {
  OxwaldDatabase? db;
  AnalysisRunner? runner;
  StreamSubscription<AnalysisRunProgress>? sub;
  try {
    db = await env.openDatabase();
    final analyzer = await env.createAnalyzer();
    runner = AnalysisRunner(db: db, analyzer: analyzer, log: env.log);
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
    return stats.error == null || !stats.error!.startsWith('init');
  } catch (e, st) {
    env.log('background analysis failed: $e\n$st');
    return false;
  } finally {
    _activeRunner = null;
    await sub?.cancel();
    await runner?.dispose();
    try {
      await env.finished();
    } catch (_) {}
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
