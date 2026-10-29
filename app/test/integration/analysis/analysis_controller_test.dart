import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/features/settings/settings_ports.dart' as ui;
import 'package:oxwald_app/integration/analysis/analysis_controller.dart';
import 'package:oxwald_app/integration/analysis/analysis_models.dart';
import 'package:oxwald_app/integration/analysis/analysis_scheduler.dart';
import 'package:oxwald_app/integration/analysis/analysis_store.dart';
import 'package:oxwald_app/integration/analysis/paths.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';

import 'analysis_fakes.dart';
import 'analysis_scheduler_test.dart' show FakePort;

class FakeCharging implements ChargingPort {
  bool charging = false;
  @override
  Future<bool> isCharging() async => charging;
}

void main() {
  late OxwaldDatabase db;
  late FakePort port;
  late FakeCharging charging;
  late bool onlyCharging;
  late MlAnalysisController c;

  Future<void> analyse(List<int> ids, {String ver = 'ver-1'}) async {
    for (final id in ids) {
      final b = fakeEmbedding(id).toBlobs();
      await db.embeddingsDao.put(
        EmbeddingRow(
          trackId: id,
          backbone: b.backbone,
          mood: b.mood,
          style: b.style,
          valence: 5,
          arousal: 5,
          modelVer: ver,
          analyzedAt: 1,
        ),
      );
    }
  }

  setUp(() {
    db = openMemoryDb();
    port = FakePort();
    charging = FakeCharging();
    onlyCharging = false;
    c = MlAnalysisController(
      db: db,
      scheduler: AnalysisScheduler(port),
      modelVer: () async => 'ver-1',
      onlyCharging: () async => onlyCharging,
      charging: charging,
      pollEvery: const Duration(milliseconds: 20),
    );
  });

  tearDown(() async {
    await c.dispose();
    await db.close();
  });

  test('watch emits done/total of the music library, then every change', () async {
    final ids = await addTracks(db, 4);
    await db.tracksDao.upsertAll([musicTrack('/hidden.mp3', hidden: true), musicTrack('/b.mp3', kind: TrackKind.book)]);
    await analyse([ids[0]]);
    await analyse([ids[1]], ver: 'old-model'); // other model version does not count

    final states = <ui.AnalysisProgress>[];
    final sub = c.watch().listen(states.add);
    await pumpEventQueue();
    expect(states.last.done, 1);
    expect(states.last.total, 4);
    expect(states.last.running, isFalse);
    expect(states.last.fraction, 0.25);

    await analyse([ids[2]]);
    await c.refresh();
    await pumpEventQueue();
    expect(states.last.done, 2);
    await sub.cancel();
  });

  test('a late subscriber gets the current state immediately', () async {
    final ids = await addTracks(db, 2);
    await analyse(ids);
    await c.refresh();
    final first = await c.watch().first;
    expect(first.done, 2);
    expect(first.total, 2);
  });

  test('waiting for the charger: pending work, only-on-charger setting, not charging', () async {
    await addTracks(db, 2);
    onlyCharging = true;
    expect((await c.refresh()).waitingForCharger, isTrue);
    charging.charging = true;
    expect((await c.refresh()).waitingForCharger, isFalse);
    charging.charging = false;
    onlyCharging = false;
    expect((await c.refresh()).waitingForCharger, isFalse);
  });

  test('nothing pending: not waiting for the charger', () async {
    onlyCharging = true;
    expect((await c.refresh()).waitingForCharger, isFalse);
  });

  test('runNow starts the foreground job, marks the state running and listens to worker progress', () async {
    final ids = await addTracks(db, 3);
    await c.runNow();
    expect(port.oneOff[AnalysisTasks.nowUnique]!.$3, analysisNotice);
    expect(port.listener, isNotNull);
    expect(c.running, isTrue);
    expect((await c.refresh()).running, isTrue);

    final live = <AnalysisRunProgress>[];
    final sub = c.runProgress.listen(live.add);
    final states = <ui.AnalysisProgress>[];
    final sub2 = c.watch().listen(states.add);
    await analyse([ids[0], ids[1]]);
    port.listener!(AnalysisTasks.nowUnique, const AnalysisRunProgress(done: 2, total: 3, currentTitle: 'x').toJson());
    await pumpEventQueue();
    expect(live.single.done, 2);
    expect(c.lastRunProgress!.currentTitle, 'x');
    expect(states.last.done, 2);
    expect(states.last.running, isTrue);

    await analyse([ids[2]]);
    port.listener!(
      AnalysisTasks.nowUnique,
      const AnalysisRunProgress(done: 3, total: 3, phase: AnalysisPhase.done).toJson(),
    );
    await pumpEventQueue();
    expect(c.running, isFalse);
    expect(states.last.done, 3);
    expect(states.last.running, isFalse);
    await sub.cancel();
    await sub2.cancel();
  });

  test('running stops by itself once the job is gone (polling)', () async {
    await addTracks(db, 1);
    port.states[AnalysisTasks.nowUnique] = JobState.running;
    await c.runNow();
    await Future<void>.delayed(const Duration(milliseconds: 70));
    expect(c.running, isTrue, reason: 'job still active');
    port.states[AnalysisTasks.nowUnique] = JobState.none;
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(c.running, isFalse);
  });

  test('cancel stops the job and the running state', () async {
    await addTracks(db, 1);
    await c.runNow();
    await c.cancel();
    expect(port.cancelled, [AnalysisTasks.nowUnique]);
    expect(c.running, isFalse);
  });

  test('last run stats and the debug line come from the settings table', () async {
    expect(await c.lastRunStats(), isNull);
    expect(await c.debugLine(), isNull);
    await AnalysisStore(db).saveLastRun(
      const AnalysisRunStats(
        startedAt: 1,
        durationMs: 5000,
        processed: 120,
        failed: 2,
        skippedBroken: 0,
        remaining: 2,
        analyzedTotal: 120,
        avgTrackMs: 1420,
      ),
    );
    expect((await c.lastRunStats())!.processed, 120);
    expect(await c.debugLine(), 'Анализ: 120 треков, 1.42 с/трек, ошибок 2');
  });

  test('a plugin that is not ready does not break watch/runNow', () async {
    final failing = _ThrowingPort();
    final ctl = MlAnalysisController(
      db: db,
      scheduler: AnalysisScheduler(failing),
      modelVer: () async => 'ver-1',
      onlyCharging: () async => false,
    );
    addTearDown(ctl.dispose);
    final first = await ctl.watch().first;
    expect(first.total, 0);
    await pumpEventQueue();
  });

  test('after dispose nothing is published', () async {
    await c.dispose();
    port.listener?.call(AnalysisTasks.nowUnique, const AnalysisRunProgress(done: 1, total: 1).toJson());
    expect((await c.refresh()).done, 0);
  });
}

class _ThrowingPort extends FakePort {
  @override
  Future<void> setProgressListener(void Function(String, Map<String, dynamic>)? l) async =>
      throw StateError('MissingPluginException');
}
