import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/integration/analysis/analysis_scheduler.dart';
import 'package:oxwald_app/integration/analysis/paths.dart';
import 'package:workmanager/workmanager.dart' as wm;

class FakePort implements WorkSchedulerPort {
  final periodic = <String, (String, PeriodicPlan)>{};
  final oneOff = <String, (String, JobConstraints, ForegroundNotice?, bool)>{};
  final cancelled = <String>[];
  final states = <String, JobState>{};
  void Function(String, Map<String, dynamic>)? listener;

  @override
  Future<void> registerPeriodic(String uniqueName, String taskName, PeriodicPlan plan) async =>
      periodic[uniqueName] = (taskName, plan);

  @override
  Future<void> registerOneOff(
    String uniqueName,
    String taskName, {
    JobConstraints constraints = runNowConstraints,
    ForegroundNotice? notice,
    bool replace = false,
  }) async => oneOff[uniqueName] = (taskName, constraints, notice, replace);

  @override
  Future<void> cancel(String uniqueName) async => cancelled.add(uniqueName);

  @override
  Future<JobState> stateOf(String uniqueName) async => states[uniqueName] ?? JobState.none;

  @override
  Future<void> setProgressListener(void Function(String, Map<String, dynamic>)? l) async => listener = l;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('scheduling decisions', () {
    test('only on charger: periodic job needs charging + idle (screen off)', () {
      final p = planPeriodicAnalysis(onlyCharging: true);
      expect(p.frequency, const Duration(hours: 6));
      expect(p.constraints, const JobConstraints(requiresCharging: true, requiresDeviceIdle: true));
    });

    test('not only on charger: just battery-not-low, no idle/charging', () {
      final p = planPeriodicAnalysis(onlyCharging: false);
      expect(p.frequency, analysisPeriod);
      expect(p.constraints, const JobConstraints(requiresBatteryNotLow: true));
      expect(p.constraints.requiresCharging, isFalse);
      expect(p.constraints.requiresDeviceIdle, isFalse);
    });

    test('FM retrain is daily and always on the charger', () {
      final p = planFmRetrain();
      expect(p.frequency, const Duration(hours: 24));
      expect(p.constraints.requiresCharging, isTrue);
      expect(p.constraints.requiresBatteryNotLow, isTrue);
    });

    test('run now has no constraints', () {
      expect(runNowConstraints, const JobConstraints());
      expect(runNowConstraints.hashCode, const JobConstraints().hashCode);
      expect(runNowConstraints, isNot(const JobConstraints(requiresCharging: true)));
    });

    test('notification title is «Анализ настроения»', () {
      expect(analysisNotice.title, 'Анализ настроения');
    });

    test('toString helpers are informative', () {
      expect(planPeriodicAnalysis(onlyCharging: true).toString(), contains('charging: true'));
    });
  });

  group('AnalysisScheduler', () {
    late FakePort port;
    late AnalysisScheduler scheduler;

    setUp(() {
      port = FakePort();
      scheduler = AnalysisScheduler(port);
    });

    test('apply registers the analysis and FM jobs from the setting', () async {
      await scheduler.apply(onlyCharging: true);
      expect(port.periodic[AnalysisTasks.periodicUnique]!.$1, AnalysisTasks.periodic);
      expect(port.periodic[AnalysisTasks.periodicUnique]!.$2.constraints.requiresCharging, isTrue);
      expect(port.periodic[AnalysisTasks.fmRetrainUnique]!.$1, AnalysisTasks.fmRetrain);

      await scheduler.apply(onlyCharging: false);
      expect(port.periodic[AnalysisTasks.periodicUnique]!.$2.constraints.requiresCharging, isFalse);
    });

    test('runNow is a constraint-free foreground job', () async {
      await scheduler.runNow();
      final job = port.oneOff[AnalysisTasks.nowUnique]!;
      expect(job.$1, AnalysisTasks.now);
      expect(job.$2, runNowConstraints);
      expect(job.$3, analysisNotice);
    });

    test('cancelNow, isNowActive, periodicState and the progress listener go to the port', () async {
      expect(await scheduler.isNowActive(), isFalse);
      port.states[AnalysisTasks.nowUnique] = JobState.running;
      port.states[AnalysisTasks.periodicUnique] = JobState.enqueued;
      expect(await scheduler.isNowActive(), isTrue);
      expect(await scheduler.periodicState(), JobState.enqueued);
      await scheduler.cancelNow();
      expect(port.cancelled, [AnalysisTasks.nowUnique]);
      void l(String a, Map<String, dynamic> b) {}
      await scheduler.setProgressListener(l);
      expect(port.listener, same(l));
    });
  });

  group('WorkmanagerPort', () {
    late FakeWorkmanager fake;
    late WorkmanagerPort port;
    var dispatcherSet = false;
    void dispatcher() => dispatcherSet = true;

    setUp(() {
      wm.Workmanager(); // installs the platform implementation once, then we replace it
      fake = FakeWorkmanager();
      wm.WorkmanagerPlatform.instance = fake;
      port = WorkmanagerPort(dispatcher);
    });

    test('initializes WorkManager once and maps periodic plans to constraints', () async {
      await port.registerPeriodic('u', 't', planPeriodicAnalysis(onlyCharging: true));
      await port.registerPeriodic('u2', 't2', planFmRetrain());
      expect(fake.initialized, 1);
      expect(fake.periodic['u']!.frequency, const Duration(hours: 6));
      final c = fake.periodic['u']!.constraints!;
      expect(c.requiresCharging, isTrue);
      expect(c.requiresDeviceIdle, isTrue);
      expect(c.requiresBatteryNotLow, isFalse);
      expect(c.networkType, wm.NetworkType.notRequired);
      expect(fake.periodic['u']!.policy, wm.ExistingPeriodicWorkPolicy.update);
      expect(dispatcherSet, isFalse);
    });

    test('run now registers a data-sync foreground service with the notification text', () async {
      await port.registerOneOff('now', 'task', notice: analysisNotice);
      final j = fake.oneOff['now']!;
      expect(j.foreground!.notificationTitle, 'Анализ настроения');
      expect(j.foreground!.notificationId, analysisNotice.id);
      expect(j.foreground!.foregroundServiceType, wm.ForegroundServiceType.dataSync);
      expect(j.policy, wm.ExistingWorkPolicy.keep);
      expect(j.constraints!.requiresCharging, isFalse);

      await port.registerOneOff('plain', 'task', replace: true);
      expect(fake.oneOff['plain']!.foreground, isNull);
      expect(fake.oneOff['plain']!.policy, wm.ExistingWorkPolicy.replace);
    });

    test('cancel, state mapping and progress listener', () async {
      await port.cancel('now');
      expect(fake.cancelled, ['now']);
      fake.infos['a'] = _info('a', wm.WorkState.running);
      fake.infos['b'] = _info('b', wm.WorkState.scheduled);
      fake.infos['c'] = _info('c', wm.WorkState.succeeded);
      expect(await port.stateOf('a'), JobState.running);
      expect(await port.stateOf('b'), JobState.enqueued);
      expect(await port.stateOf('c'), JobState.none);
      expect(await port.stateOf('missing'), JobState.none);

      String? name;
      await port.setProgressListener((n, p) => name = n);
      fake.progressListener!('now', {'done': 1});
      expect(name, 'now');
      await port.setProgressListener(null);
      expect(fake.progressListener, isNull);
    });
  });
}

wm.WorkInfo _info(String name, wm.WorkState s) => wm.WorkInfo(uniqueName: name, state: s, isPeriodic: false);

class _Periodic {
  _Periodic(this.frequency, this.constraints, this.policy);
  final Duration? frequency;
  final wm.Constraints? constraints;
  final wm.ExistingPeriodicWorkPolicy? policy;
}

class _OneOff {
  _OneOff(this.constraints, this.policy, this.foreground);
  final wm.Constraints? constraints;
  final wm.ExistingWorkPolicy? policy;
  final wm.ForegroundServiceConfig? foreground;
}

class FakeWorkmanager extends wm.WorkmanagerPlatform {
  var initialized = 0;
  final periodic = <String, _Periodic>{};
  final oneOff = <String, _OneOff>{};
  final cancelled = <String>[];
  final infos = <String, wm.WorkInfo>{};
  wm.ProgressListener? progressListener;

  @override
  Future<void> initialize(Function callbackDispatcher, {bool isInDebugMode = false}) async => initialized++;

  @override
  Future<void> registerPeriodicTask(
    String uniqueName,
    String taskName, {
    Duration? frequency,
    Duration? flexInterval,
    Map<String, dynamic>? inputData,
    Duration? initialDelay,
    wm.Constraints? constraints,
    wm.ExistingPeriodicWorkPolicy? existingWorkPolicy,
    wm.BackoffPolicy? backoffPolicy,
    Duration? backoffPolicyDelay,
    String? tag,
    wm.ForegroundServiceConfig? foregroundServiceConfig,
  }) async => periodic[uniqueName] = _Periodic(frequency, constraints, existingWorkPolicy);

  @override
  Future<void> registerOneOffTask(
    String uniqueName,
    String taskName, {
    Map<String, dynamic>? inputData,
    Duration? initialDelay,
    wm.Constraints? constraints,
    wm.ExistingWorkPolicy? existingWorkPolicy,
    wm.BackoffPolicy? backoffPolicy,
    Duration? backoffPolicyDelay,
    String? tag,
    wm.OutOfQuotaPolicy? outOfQuotaPolicy,
    wm.ForegroundServiceConfig? foregroundServiceConfig,
    bool expedited = false,
  }) async => oneOff[uniqueName] = _OneOff(constraints, existingWorkPolicy, foregroundServiceConfig);

  @override
  Future<void> cancelByUniqueName(String uniqueName) async => cancelled.add(uniqueName);

  @override
  Future<wm.WorkInfo?> getWorkInfo(String uniqueName) async => infos[uniqueName];

  @override
  Future<void> setProgressListener(wm.ProgressListener? listener) async => progressListener = listener;
}
