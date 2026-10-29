import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  late OxwaldDatabase db;
  late AppSettings s;
  setUp(() {
    db = openTestDb();
    s = AppSettings(db);
  });
  tearDown(() async {
    await s.dispose();
    await db.close();
  });

  test('defaults', () async {
    expect(await s.get(AppSettings.scanRoots), isEmpty);
    expect(await s.get(AppSettings.folderBlacklist), isEmpty);
    expect(await s.get(AppSettings.minDurationSec), 30);
    expect(await s.get(AppSettings.useMediaStore), isTrue);
    expect(await s.get(AppSettings.focusLossBehavior), FocusLossBehavior.keepPlaying);
    expect(await s.get(AppSettings.duckLevel), 0.3);
    expect(await s.get(AppSettings.hiddenQueue), isFalse);
    expect(await s.get(AppSettings.crossfadeSec), 0);
    expect(await s.get(AppSettings.gapless), isTrue);
    expect(await s.get(AppSettings.replayGain), ReplayGainMode.off);
    expect(await s.get(AppSettings.resumeRewindSec), 3);
    expect(await s.get(AppSettings.skipBackSec), 15);
    expect(await s.get(AppSettings.skipForwardSec), 30);
    expect(await s.get(AppSettings.sleepFadeSec), 30);
    expect(await s.get(AppSettings.shakeToExtend), isFalse);
    expect(await s.get(AppSettings.similarityAlpha), 0.75);
    expect(await s.get(AppSettings.analysisOnlyCharging), isTrue);
    expect(await s.get(AppSettings.onlineRecommendations), isFalse);
    expect(await s.get(AppSettings.autoLyricsOnWifi), isFalse);
    expect(await s.get(AppSettings.weatherEnabled), isTrue);
    expect(await s.get(AppSettings.locationEnabled), isTrue);
    expect(await s.get(AppSettings.dynamicBackground), isTrue);
    expect(await s.get(AppSettings.backgroundIntensity), 1.0);
    expect(await s.get(AppSettings.themeMode), AppThemeMode.dark);
    expect(await s.get(AppSettings.materialYou), isFalse);
    expect(await s.get(AppSettings.locale), 'system');
    expect(await s.get(AppSettings.dislikedExcludedFromShuffle), isTrue);
    final snap = await s.snapshot();
    expect(snap, hasLength(AppSettings.all.length));
    expect(AppSettings.all.map((e) => e.key).toSet(), hasLength(AppSettings.all.length));
    expect(snap['ui.theme_mode'], AppThemeMode.dark);
  });

  test('round trips and storage format', () async {
    await s.set(AppSettings.scanRoots, ['/sdcard/Music', '/sdcard/Download']);
    await s.set(AppSettings.focusLossBehavior, FocusLossBehavior.duck);
    await s.set(AppSettings.duckLevel, 0.5);
    await s.set(AppSettings.gapless, false);
    await s.set(AppSettings.themeMode, AppThemeMode.light);
    await s.set(AppSettings.locale, 'ru');
    await s.set(AppSettings.minDurationSec, 10);
    expect(await s.get(AppSettings.scanRoots), ['/sdcard/Music', '/sdcard/Download']);
    expect(await s.get(AppSettings.focusLossBehavior), FocusLossBehavior.duck);
    expect(await s.get(AppSettings.duckLevel), 0.5);
    expect(await s.get(AppSettings.gapless), isFalse);
    expect(await s.get(AppSettings.themeMode), AppThemeMode.light);
    expect(await s.get(AppSettings.locale), 'ru');
    final raw = await db.settingsDao.all();
    expect(raw['library.scan_roots'], '["/sdcard/Music","/sdcard/Download"]');
    expect(raw['playback.focus_loss'], 'duck');
    expect(raw['playback.gapless'], 'false');
    expect(AppSettings.gapless.toString(), 'Setting(playback.gapless)');

    final cfg = await s.scanConfig();
    expect(cfg.roots, ['/sdcard/Music', '/sdcard/Download']);
    expect(cfg.minDurationMs, 10000);
    expect(cfg.useMediaStore, isTrue);

    await s.reset(AppSettings.themeMode);
    expect(await s.get(AppSettings.themeMode), AppThemeMode.dark);
  });

  test('values are clamped', () async {
    await s.set(AppSettings.crossfadeSec, 20);
    expect(await s.get(AppSettings.crossfadeSec), 12);
    await s.set(AppSettings.crossfadeSec, -1);
    expect(await s.get(AppSettings.crossfadeSec), 0);
    await s.set(AppSettings.duckLevel, 1.5);
    expect(await s.get(AppSettings.duckLevel), 1.0);
    await s.set(AppSettings.similarityAlpha, -0.2);
    expect(await s.get(AppSettings.similarityAlpha), 0.0);
    await s.set(AppSettings.backgroundIntensity, double.nan);
    expect(await s.get(AppSettings.backgroundIntensity), 1.0);
    await s.set(AppSettings.backgroundIntensity, 3.5);
    expect(await s.get(AppSettings.backgroundIntensity), 3.5);
    await db.settingsDao.setString('playback.crossfade_sec', '99');
    expect(await s.get(AppSettings.crossfadeSec), 12, reason: 'clamped on read too');
  });

  test('garbage reads as default', () async {
    final dao = db.settingsDao;
    await dao.setString('library.scan_roots', '{"x":1}');
    await dao.setString('library.folder_blacklist', '[1,2]');
    await dao.setString('playback.gapless', 'yes');
    await dao.setString('playback.duck_level', 'loud');
    await dao.setString('library.min_duration_sec', '1.5');
    await dao.setString('playback.replay_gain', 'nope');
    await dao.setString('ui.locale', '  ');
    expect(await s.get(AppSettings.scanRoots), isEmpty);
    expect(await s.get(AppSettings.folderBlacklist), isEmpty);
    expect(await s.get(AppSettings.gapless), isTrue);
    expect(await s.get(AppSettings.duckLevel), 0.3);
    expect(await s.get(AppSettings.minDurationSec), 30);
    expect(await s.get(AppSettings.replayGain), ReplayGainMode.off);
    expect(await s.get(AppSettings.locale), 'system');
  });

  test('change stream and watch', () async {
    final keys = <String>[];
    final sub = s.changes.listen(keys.add);
    final watched = <bool>[];
    final w = s.watch(AppSettings.hiddenQueue).listen(watched.add);
    final roots = <List<String>>[];
    final wr = s.watch(AppSettings.scanRoots).listen(roots.add);
    await pumpEventQueue();
    await s.set(AppSettings.hiddenQueue, true);
    await pumpEventQueue();
    await s.set(AppSettings.hiddenQueue, true);
    await pumpEventQueue();
    // Another repository over the same DB.
    await AppSettings(db).set(AppSettings.hiddenQueue, false);
    await pumpEventQueue();
    await s.set(AppSettings.scanRoots, ['/a']);
    await pumpEventQueue();
    await s.set(AppSettings.scanRoots, ['/a']);
    await pumpEventQueue();
    await s.set(AppSettings.scanRoots, ['/b']);
    await pumpEventQueue();
    await s.set(AppSettings.scanRoots, ['/b', '/c']);
    await pumpEventQueue();
    await s.reset(AppSettings.hiddenQueue);
    await pumpEventQueue();
    expect(watched, [false, true, false]);
    expect(roots, [
      <String>[],
      ['/a'],
      ['/b'],
      ['/b', '/c'],
    ]);
    expect(keys, [
      'playback.hidden_queue',
      'playback.hidden_queue',
      'library.scan_roots',
      'library.scan_roots',
      'library.scan_roots',
      'library.scan_roots',
      'playback.hidden_queue',
    ]);
    await sub.cancel();
    await w.cancel();
    await wr.cancel();
    await s.dispose();
    await s.set(AppSettings.gapless, false);
  });
}
