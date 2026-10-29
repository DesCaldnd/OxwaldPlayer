import 'package:workmanager/workmanager.dart' as wm;

import 'paths.dart';

/// Constraints of one background job (pure data, mapped to WorkManager by [WorkmanagerPort]).
class JobConstraints {
  const JobConstraints({
    this.requiresCharging = false,
    this.requiresDeviceIdle = false,
    this.requiresBatteryNotLow = false,
  });

  final bool requiresCharging, requiresDeviceIdle, requiresBatteryNotLow;

  @override
  bool operator ==(Object other) =>
      other is JobConstraints &&
      other.requiresCharging == requiresCharging &&
      other.requiresDeviceIdle == requiresDeviceIdle &&
      other.requiresBatteryNotLow == requiresBatteryNotLow;

  @override
  int get hashCode => Object.hash(requiresCharging, requiresDeviceIdle, requiresBatteryNotLow);

  @override
  String toString() =>
      'JobConstraints(charging: $requiresCharging, idle: $requiresDeviceIdle, battery: $requiresBatteryNotLow)';
}

/// A periodic job: what, how often and under which constraints.
class PeriodicPlan {
  const PeriodicPlan({required this.frequency, required this.flex, required this.constraints});

  final Duration frequency, flex;
  final JobConstraints constraints;

  @override
  String toString() => 'PeriodicPlan(every $frequency ±$flex, $constraints)';
}

/// Period of the background analysis job (spec §7.2).
const analysisPeriod = Duration(hours: 6);

/// Period of the FM retrain job (spec §8.4: daily).
const fmRetrainPeriod = Duration(hours: 24);

/// Constraints of the periodic analysis job from the «только на зарядке» setting: on the charger and idle
/// (≈ screen off, device not in use); otherwise only «battery not low» so the job never drains a nearly empty phone.
PeriodicPlan planPeriodicAnalysis({required bool onlyCharging}) => PeriodicPlan(
  frequency: analysisPeriod,
  flex: const Duration(hours: 2),
  constraints: onlyCharging
      ? const JobConstraints(requiresCharging: true, requiresDeviceIdle: true)
      : const JobConstraints(requiresBatteryNotLow: true),
);

/// The daily FM retrain always waits for the charger (CPU-heavy, a few seconds).
PeriodicPlan planFmRetrain() => const PeriodicPlan(
  frequency: fmRetrainPeriod,
  flex: Duration(hours: 4),
  constraints: JobConstraints(requiresCharging: true, requiresBatteryNotLow: true),
);

/// «Запустить сейчас»: no constraints at all (the user asked for it).
const JobConstraints runNowConstraints = JobConstraints();

/// Text of the foreground notification of the «run now» job.
class ForegroundNotice {
  const ForegroundNotice({
    required this.id,
    required this.channelId,
    required this.channelName,
    required this.title,
    required this.text,
  });

  final int id;
  final String channelId, channelName, title, text;
}

const analysisNotice = ForegroundNotice(
  id: 4711,
  channelId: 'oxwald_analysis',
  channelName: 'Анализ музыки',
  title: 'Анализ настроения',
  text: 'Подготовка…',
);

enum JobState { none, enqueued, running }

/// Thin port over WorkManager (replaced by a fake in tests).
abstract interface class WorkSchedulerPort {
  Future<void> registerPeriodic(String uniqueName, String taskName, PeriodicPlan plan);

  /// One-off, optionally a foreground service with [notice]. [replace] restarts a job with the same name.
  Future<void> registerOneOff(
    String uniqueName,
    String taskName, {
    JobConstraints constraints,
    ForegroundNotice? notice,
    bool replace,
  });

  Future<void> cancel(String uniqueName);

  Future<JobState> stateOf(String uniqueName);

  /// Progress reported by a running background task (`Workmanager().reportProgress`).
  Future<void> setProgressListener(void Function(String uniqueName, Map<String, dynamic> progress)? listener);
}

class WorkmanagerPort implements WorkSchedulerPort {
  WorkmanagerPort(this.callbackDispatcher, {wm.Workmanager? workmanager}) : _wm = workmanager ?? wm.Workmanager();

  final Function callbackDispatcher;
  final wm.Workmanager _wm;
  bool _initialized = false;

  Future<void> _init() async {
    if (_initialized) return;
    await _wm.initialize(callbackDispatcher);
    _initialized = true;
  }

  static wm.Constraints _constraints(JobConstraints c) => wm.Constraints(
    networkType: wm.NetworkType.notRequired,
    requiresCharging: c.requiresCharging,
    requiresDeviceIdle: c.requiresDeviceIdle,
    requiresBatteryNotLow: c.requiresBatteryNotLow,
  );

  @override
  Future<void> registerPeriodic(String uniqueName, String taskName, PeriodicPlan plan) async {
    await _init();
    await _wm.registerPeriodicTask(
      uniqueName,
      taskName,
      frequency: plan.frequency,
      flexInterval: plan.flex,
      constraints: _constraints(plan.constraints),
      existingWorkPolicy: wm.ExistingPeriodicWorkPolicy.update,
      backoffPolicy: wm.BackoffPolicy.exponential,
      backoffPolicyDelay: const Duration(minutes: 15),
    );
  }

  @override
  Future<void> registerOneOff(
    String uniqueName,
    String taskName, {
    JobConstraints constraints = runNowConstraints,
    ForegroundNotice? notice,
    bool replace = false,
  }) async {
    await _init();
    await _wm.registerOneOffTask(
      uniqueName,
      taskName,
      constraints: _constraints(constraints),
      existingWorkPolicy: replace ? wm.ExistingWorkPolicy.replace : wm.ExistingWorkPolicy.keep,
      foregroundServiceConfig: notice == null
          ? null
          : wm.ForegroundServiceConfig(
              notificationTitle: notice.title,
              notificationText: notice.text,
              notificationChannelId: notice.channelId,
              notificationChannelName: notice.channelName,
              notificationId: notice.id,
              foregroundServiceType: wm.ForegroundServiceType.dataSync,
            ),
    );
  }

  @override
  Future<void> cancel(String uniqueName) async {
    await _init();
    await _wm.cancelByUniqueName(uniqueName);
  }

  @override
  Future<JobState> stateOf(String uniqueName) async {
    await _init();
    final info = await _wm.getWorkInfo(uniqueName);
    return switch (info?.state) {
      wm.WorkState.running => JobState.running,
      wm.WorkState.scheduled => JobState.enqueued,
      _ => JobState.none,
    };
  }

  @override
  Future<void> setProgressListener(void Function(String uniqueName, Map<String, dynamic> progress)? listener) async {
    await _init();
    await _wm.setProgressListener(listener == null ? null : (name, p) => listener(name, p));
  }
}

/// Registers the analysis and FM jobs according to the settings.
class AnalysisScheduler {
  AnalysisScheduler(this._port);

  final WorkSchedulerPort _port;

  /// (Re)registers the periodic analysis job for the current «только на зарядке» value and the daily FM retrain.
  /// Call at start-up and whenever `AppSettings.analysisOnlyCharging` changes.
  Future<void> apply({required bool onlyCharging}) async {
    await _port.registerPeriodic(
      AnalysisTasks.periodicUnique,
      AnalysisTasks.periodic,
      planPeriodicAnalysis(onlyCharging: onlyCharging),
    );
    await _port.registerPeriodic(AnalysisTasks.fmRetrainUnique, AnalysisTasks.fmRetrain, planFmRetrain());
  }

  /// «Запустить сейчас»: foreground job without constraints. A job that is really running is left alone; one that is
  /// merely queued (a stale retry, a job that never got going) is replaced - with `ExistingWorkPolicy.keep` such a
  /// leftover would swallow the button press and the UI would wait for a job that is not coming.
  Future<void> runNow() async {
    if (await _port.stateOf(AnalysisTasks.nowUnique) == JobState.running) return;
    await _port.registerOneOff(
      AnalysisTasks.nowUnique,
      AnalysisTasks.now,
      constraints: runNowConstraints,
      notice: analysisNotice,
      replace: true,
    );
  }

  Future<void> cancelNow() => _port.cancel(AnalysisTasks.nowUnique);

  /// True while the «run now» job is running or queued.
  Future<bool> isNowActive() async => (await _port.stateOf(AnalysisTasks.nowUnique)) != JobState.none;

  /// State of the «run now» job (for the analysis log).
  Future<JobState> nowState() => _port.stateOf(AnalysisTasks.nowUnique);

  Future<JobState> periodicState() => _port.stateOf(AnalysisTasks.periodicUnique);

  Future<void> setProgressListener(void Function(String uniqueName, Map<String, dynamic> progress)? l) =>
      _port.setProgressListener(l);
}
