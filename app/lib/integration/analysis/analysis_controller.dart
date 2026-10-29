import 'dart:async';

import 'package:battery_plus/battery_plus.dart';
import 'package:drift/drift.dart' show TableUpdate;
import 'package:oxwald_data/oxwald_data.dart';

import '../../features/settings/settings_ports.dart' as ui;
import 'analysis_models.dart';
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
/// `embedding` table changed).
class MlAnalysisController implements ui.AnalysisController {
  MlAnalysisController({
    required this.db,
    required this.scheduler,
    required this.modelVer,
    required this.onlyCharging,
    ChargingPort? charging,
    AnalysisStore? store,
    this.pollEvery = const Duration(seconds: 3),
  }) : store = store ?? AnalysisStore(db),
       _charging = charging ?? BatteryPlusCharging();

  final OxwaldDatabase db;
  final AnalysisScheduler scheduler;
  final AnalysisStore store;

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
    c.onCancel = sub.cancel;
    unawaited(refresh());
  });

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
    final p = AnalysisRunProgress.fromJson(Map<String, Object?>.from(raw));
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

  /// «Запустить сейчас»: starts the foreground job without the charging constraint.
  @override
  Future<void> runNow() async {
    await _ensureListener();
    await scheduler.runNow();
    _running = true;
    _startPolling();
    await refresh();
  }

  /// Stops the «run now» job (the worker finishes the current track and ends).
  Future<void> cancel() async {
    await scheduler.cancelNow();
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
    final active = await scheduler.isNowActive();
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
  Future<String?> debugLine() async => (await lastRunStats())?.debugLine;

  Future<void> dispose() async {
    _disposed = true;
    _stopPolling();
    try {
      await scheduler.setProgressListener(null);
    } catch (_) {}
    await _changes.close();
    await _runProgress.close();
  }
}
