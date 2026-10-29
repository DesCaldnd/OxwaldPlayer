import 'dart:async';

import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart';

import 'analysis_controller.dart';
import 'analysis_runner.dart';
import 'analysis_scheduler.dart';
import 'background_entry.dart';
import 'production_environment.dart';

/// One-call wiring of the analysis stack for the app bootstrap:
///
/// ```dart
/// final analysis = await AnalysisIntegration.start(db: db, settings: settings);
/// analysisControllerProvider.overrideWithValue(analysis.controller);
/// ```
///
/// Registers the WorkManager jobs (periodic analysis, daily FM retrain) for the current «только на зарядке» value
/// and re-registers them when it changes. Failures of the WorkManager plugin never break start-up.
class AnalysisIntegration {
  AnalysisIntegration._(this.scheduler, this.controller, this._sub);

  final AnalysisScheduler scheduler;
  final MlAnalysisController controller;
  final StreamSubscription<bool> _sub;

  static Future<AnalysisIntegration> start({
    required OxwaldDatabase db,
    required AppSettings settings,
    WorkSchedulerPort? port,
    ChargingPort? charging,
    Future<String> Function()? modelVer,
    Future<AnalysisRunner> Function()? createRunner,
    void Function(Object error)? onError,
  }) async {
    final scheduler = AnalysisScheduler(port ?? WorkmanagerPort(callbackDispatcher));
    Future<void> apply(bool onlyCharging) async {
      try {
        await scheduler.apply(onlyCharging: onlyCharging);
      } catch (e) {
        onError?.call(e);
      }
    }

    await apply(await settings.get(AppSettings.analysisOnlyCharging));
    final sub = settings.watch(AppSettings.analysisOnlyCharging).skip(1).listen(apply);

    String? cached;
    final controller = MlAnalysisController(
      db: db,
      scheduler: scheduler,
      charging: charging,
      createRunner: createRunner ?? () => createInProcessRunner(db),
      modelVer: modelVer ?? () async => cached ??= moodModelVer(await loadModelManifest()),
      onlyCharging: () => settings.get(AppSettings.analysisOnlyCharging),
    );
    return AnalysisIntegration._(scheduler, controller, sub);
  }

  Future<void> dispose() async {
    await _sub.cancel();
    await controller.dispose();
  }
}
