import 'dart:ui' show DartPluginRegistrant;

import 'package:workmanager/workmanager.dart';

import 'background_tasks.dart';
import 'production_environment.dart';

/// WorkManager background isolate entry point. Register it once at start-up with
/// `WorkmanagerPort(callbackDispatcher)` (see `AnalysisScheduler`); it opens the database itself
/// (`<documents>/oxwald.sqlite`), loads the models and runs the requested task.
@pragma('vm:entry-point')
void callbackDispatcher() {
  DartPluginRegistrant.ensureInitialized();
  Workmanager().executeTask(
    (task, inputData) => runBackgroundTask(task, ProductionTaskEnvironment()),
    onTaskStopped: (task, reason) => onWorkerStopped(task, reason),
  );
}
