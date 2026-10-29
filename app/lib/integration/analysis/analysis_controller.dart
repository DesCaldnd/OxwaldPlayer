import 'dart:async';

import 'package:battery_plus/battery_plus.dart';
import 'package:drift/drift.dart' show TableUpdate;
import 'package:oxwald_data/oxwald_data.dart';

import '../../features/settings/settings_ports.dart' as ui;
import 'analysis_log.dart';
import 'analysis_models.dart';
import 'analysis_runner.dart';
import 'analysis_scheduler.dart';
import 'analysis_store.dart';

/// Whether the phone is on a charger.
abstract interface class ChargingPort {
  Future<bool> isCharging();
}

class BatteryPlusCharging implements ChargingPort {
  BatteryPlusCharging([Battery? battery]) : _battery = battery ?? Battery();

  final Battery _battery;

  @override
  Future<bool> isCharging() async {
    final s = await _battery.batteryState;
    return s == BatteryState.charging || s == BatteryState.full || s == BatteryState.connectedNotCharging;
  }
}

/// App-side handle of the mood analysis for the settings screen and the music tab card.
///
/// The analysis itself runs in the WorkManager isolate (periodic job or the foreground «run now» job). The app
/// sees it through (a) progress maps the worker reports, (b) re-reading the counts from the database, which the
/// worker writes through its own connection (drift streams do not cross connections, so [db] is told when the
/// `embedding` table changed: on every progress report, on every poll tick of a running job, and - for writes the app
/// was not told about, e.g. the periodic job - when SQLite's `data_version` shows that another connection committed).
///
/// «Запустить сейчас» falls back to running the same [AnalysisRunner] in this (main) isolate while the app is open
/// when WorkManager cannot schedule the job, or when the worker has not announced itself in the journal within
/// [workerStartTimeout]. Everything is recorded in the [AnalysisLog].
class MlAnalysisController implements ui.AnalysisController, ui.AnalysisDiagnostics {
  MlAnalysisController({
    required this.db,
    required this.scheduler,
    required this.modelVer,
    required this.onlyCharging,
    ChargingPort? charging,
    AnalysisStore? store,
    AnalysisLog? log,
    this.createRunner,
    this.pollEvery = const Duration(seconds: 3),
    this.externalChangeEvery = const Duration(seconds: 5),
    this.workerStartTimeout = const Duration(seconds: 60),
    int Function()? nowMs,
  }) : store = store ?? AnalysisStore(db),
       log = log ?? AnalysisLog(db),
       _nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch),
       _charging = charging ?? BatteryPlusCharging();

  final OxwaldDatabase db;
  final AnalysisScheduler scheduler;
  final AnalysisStore store;
  final AnalysisLog log;

  /// Builds the main-isolate runner for the fallback; null = no fallback (tests, no ML stack).
  final Future<AnalysisRunner> Function()? createRunner;

  /// How long a freshly scheduled «run now» job may stay silent before the app runs the analysis itself.
  final Duration workerStartTimeout;
  final int Function() _nowMs;
  final Duration externalChangeEvery;

  /// Current `embedding.model_ver` (from the manifest).
  final Future<String> Function() modelVer;

  /// Current value of `AppSettings.analysisOnlyCharging`.
  final Future<bool> Function() onlyCharging;
  final ChargingPort _charging;
  final Duration pollEvery;

  final _changes = StreamController<ui.AnalysisProgress>.broadcast(sync: true);
  final _runProgress = StreamController<AnalysisRunProgress>.broadcast();
  ui.AnalysisProgress _state = const ui.AnalysisProgress(done: 0, total: 0);
  AnalysisRunProgress? _lastRun;
  Timer? _poll;
  Timer? _watchdog;
  Timer? _external;
  int _watchers = 0;
  int? _dataVersion;
  AnalysisRunner? _inProcess;
  bool _running = false;
  bool _listening = false;
  bool _disposed = false;

  /// Live progress of the running job (phase, current track, average time).
  Stream<AnalysisRunProgress> get runProgress => _runProgress.stream;
  AnalysisRunProgress? get lastRunProgress => _lastRun;
  bool get running => _running;

  @override
  Stream<ui.AnalysisProgress> watch() => Stream.multi((c) {
    _ensureListener();
    c.add(_state);
    final sub = _changes.stream.listen(c.add);
    _watchers++;
    _startExternalWatch();
    c.onCancel = () {
      if (--_watchers <= 0) _stopExternalWatch();
      return sub.cancel();
    };
    unawaited(refresh());
  });

  void _startExternalWatch() {
    if (_external != null || _disposed) return;
    _external = Timer.periodic(externalChangeEvery, (_) => unawaited(checkExternalWrites()));
  }

  void _stopExternalWatch() {
    _external?.cancel();
    _external = null;
  }

  /// Another connection (the WorkManager isolate) committed since the last check: tell drift's streams that
  /// `embedding`/`settings` changed (they do not see foreign writes by themselves) and re-read the counts.
  /// SQLite's `data_version` changes only for commits of *other* connections.
  Future<bool> checkExternalWrites() async {
    if (_disposed) return false;
    try {
      final v = (await db.customSelect('PRAGMA data_version').getSingle()).read<int>('data_version');
      final changed = _dataVersion != null && v != _dataVersion;
      _dataVersion = v;
      if (changed) {
        db.notifyUpdates({const TableUpdate('embedding'), const TableUpdate('settings')});
        await refresh();
      }
      return changed;
    } catch (_) {
      return false; // database closing / not ready: the next tick tries again
    }
  }

  Future<void> _ensureListener() async {
    if (_listening) return;
    _listening = true;
    try {
      await scheduler.setProgressListener(_onWorkerProgress);
    } catch (_) {
      _listening = false; // plugin not ready (tests, first frame): retried on the next watch/runNow
    }
  }

  void _onWorkerProgress(String uniqueName, Map<String, dynamic> raw) {
    if (_disposed) return;
    _onRunProgress(AnalysisRunProgress.fromJson(Map<String, Object?>.from(raw)));
  }

  void _onRunProgress(AnalysisRunProgress p) {
    if (_disposed) return;
    _lastRun = p;
    _runProgress.add(p);
    _running = !p.finished;
    if (_running) {
      _startPolling();
    } else {
      _stopPolling();
    }
    db.notifyUpdates({const TableUpdate('embedding')});
    unawaited(refresh());
  }

  /// Re-reads the counts and publishes the state.
  Future<ui.AnalysisProgress> refresh() async {
    if (_disposed) return _state;
    final int done, total;
    var waiting = false;
    try {
      final ver = await modelVer();
      done = await store.analyzedCount(ver);
      total = await store.analyzableCount();
      if (!_running && done < total && await onlyCharging()) waiting = !await _charging.isCharging();
    } catch (_) {
      return _state; // database closed / plugin not ready: keep the last known state
    }
    final s = ui.AnalysisProgress(
      done: done,
      total: total < done ? done : total,
      running: _running,
      waitingForCharger: waiting,
    );
    if (_disposed) return s;
    final changed =
        s.done != _state.done ||
        s.total != _state.total ||
        s.running != _state.running ||
        s.waitingForCharger != _state.waitingForCharger;
    _state = s;
    if (changed) _changes.add(s);
    return s;
  }

  /// «Запустить сейчас»: starts the foreground job without the charging constraint. Never throws: a job that cannot
  /// be scheduled, or that stays silent, is replaced by an in-app run (see the class doc).
  @override
  Future<void> runNow() async {
    if (_disposed || _inProcess != null) return;
    final pressedAt = _nowMs();
    await log.add('run_now', 'button pressed, scheduling the WorkManager job');
    try {
      await _ensureListener();
      await scheduler.runNow();
    } catch (e, st) {
      await log.add('schedule_failed', 'WorkManager job was not scheduled: $e\n${_head(st)}');
      await _runInProcess('scheduling failed');
      return;
    }
    await log.add('scheduled', 'WorkManager job queued, waiting for the worker to start');
    _running = true;
    _startPolling();
    _watchdog?.cancel();
    _watchdog = Timer(workerStartTimeout, () => unawaited(_checkWorkerStarted(pressedAt)));
    await refresh();
  }

  /// The worker announces itself with a `worker_start` journal entry as soon as it has opened the database; without it
  /// (and without any progress report) the job never got going.
  Future<void> _checkWorkerStarted(int pressedAt) async {
    if (_disposed || !_running || _inProcess != null) return;
    try {
      final alive = _lastRun != null || await log.hasEvent('worker_start', sinceMs: pressedAt, sourcePrefix: 'worker');
      if (alive) return;
      var state = 'unknown';
      try {
        state = (await scheduler.nowState()).name;
      } catch (_) {}
      await log.add(
        'watchdog',
        'no sign of the worker ${workerStartTimeout.inSeconds} s after the button press (WorkManager state: $state); '
            'cancelling it and analysing in the app',
      );
      try {
        await scheduler.cancelNow();
      } catch (_) {}
      await _runInProcess('worker did not start');
    } catch (e) {
      await log.add('watchdog_error', '$e');
    }
  }

  /// Runs the analysis in this isolate with the same [AnalysisRunner]; progress is reported directly.
  Future<void> _runInProcess(String why) async {
    if (_disposed || _inProcess != null) return;
    final factory = createRunner;
    if (factory == null) {
      await log.add('fallback_unavailable', 'cannot analyse in the app ($why): no runner configured');
      _running = false;
      _stopPolling();
      await refresh();
      return;
    }
    await log.add('fallback', 'analysing in the app instead ($why)');
    _watchdog?.cancel();
    _running = true;
    _startPolling();
    AnalysisRunner? runner;
    StreamSubscription<AnalysisRunProgress>? sub;
    try {
      runner = await factory();
      _inProcess = runner;
      sub = runner.progress.listen(_onRunProgress);
      await refresh();
      await runner.run();
    } catch (e, st) {
      await log.add('fallback_error', 'in-app analysis failed: $e\n${_head(st)}');
    } finally {
      await sub?.cancel();
      _inProcess = null;
      try {
        await runner?.dispose();
      } catch (_) {}
      if (!_disposed) {
        _running = false;
        _stopPolling();
        await refresh();
      }
    }
  }

  static String _head(StackTrace st, [int lines = 5]) => st.toString().trim().split('\n').take(lines).join('\n');

  /// Stops the «run now» job (the worker finishes the current track and ends), or the in-app run.
  Future<void> cancel() async {
    _watchdog?.cancel();
    _inProcess?.cancel();
    try {
      await scheduler.cancelNow();
    } catch (_) {}
    _running = false;
    _stopPolling();
    await refresh();
  }

  void _startPolling() {
    if (_poll != null || _disposed) return;
    _poll = Timer.periodic(pollEvery, (_) => unawaited(_tick()));
  }

  void _stopPolling() {
    _poll?.cancel();
    _poll = null;
  }

  var _idleTicks = 0;

  Future<void> _tick() async {
    if (_disposed) return;
    db.notifyUpdates({const TableUpdate('embedding')});
    final active = _inProcess != null || await scheduler.isNowActive();
    if (active) {
      _idleTicks = 0;
    } else if (++_idleTicks >= 2) {
      _running = false;
      _idleTicks = 0;
      _stopPolling();
    }
    await refresh();
  }

  /// Result of the last finished run (also from earlier sessions), for the debug line.
  Future<AnalysisRunStats?> lastRunStats() => store.lastRun();

  /// «Анализ: 120 треков, 1.42 с/трек, ошибок 2» or null before the first run.
  @override
  Future<String?> debugLine() async => (await lastRunStats())?.debugLine;

  @override
  Future<String> logText() => log.text();

  @override
  Future<void> clearLog() => log.clear();

  Future<void> dispose() async {
    _disposed = true;
    _stopPolling();
    _stopExternalWatch();
    _watchdog?.cancel();
    _inProcess?.cancel();
    try {
      await scheduler.setProgressListener(null);
    } catch (_) {}
    await _changes.close();
    await _runProgress.close();
  }
}
