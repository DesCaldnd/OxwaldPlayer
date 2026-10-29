import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/integration/analysis/analysis_integration.dart';
import 'package:oxwald_app/integration/analysis/paths.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart';

import 'analysis_fakes.dart';
import 'analysis_scheduler_test.dart' show FakePort;

void main() {
  late OxwaldDatabase db;
  late AppSettings settings;
  late FakePort port;

  setUp(() {
    db = openMemoryDb();
    settings = AppSettings(db);
    port = FakePort();
  });
  tearDown(() => db.close());

  test('registers the jobs for the current setting and follows changes of «только на зарядке»', () async {
    final a = await AnalysisIntegration.start(db: db, settings: settings, port: port, modelVer: () async => 'v');
    addTearDown(a.dispose);
    expect(
      port.periodic[AnalysisTasks.periodicUnique]!.$2.constraints.requiresCharging,
      isTrue,
      reason: 'default is true',
    );
    expect(port.periodic[AnalysisTasks.fmRetrainUnique], isNotNull);

    await settings.set(AppSettings.analysisOnlyCharging, false);
    await pumpEventQueue();
    expect(port.periodic[AnalysisTasks.periodicUnique]!.$2.constraints.requiresCharging, isFalse);
    expect((await a.controller.refresh()).total, 0);
  });

  test('a plugin failure is reported but does not break start-up', () async {
    final errors = <Object>[];
    final a = await AnalysisIntegration.start(
      db: db,
      settings: settings,
      port: _Failing(),
      modelVer: () async => 'v',
      onError: errors.add,
    );
    addTearDown(a.dispose);
    expect(errors, hasLength(1));
  });
}

class _Failing extends FakePort {
  @override
  Future<void> registerPeriodic(String uniqueName, String taskName, plan) async => throw StateError('no plugin');
}
