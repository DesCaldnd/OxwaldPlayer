import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/integration/playback/playback_service.dart';
import 'package:oxwald_app/integration/playback/replay_gain.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_player/oxwald_player.dart';

import 'harness.dart';

Track _t({double? tg, double? ag, double? tp, double? ap}) => Track(
  id: 1,
  path: '/a.mp3',
  size: 1,
  mtime: 1,
  durationMs: 1000,
  title: 'a',
  rgTrackGain: tg,
  rgAlbumGain: ag,
  rgTrackPeak: tp,
  rgAlbumPeak: ap,
  addedAt: 1,
);

double _peakLimit(double peak) => -20 * math.log(peak) / math.ln10;

void main() {
  group('ReplayGainMath', () {
    test('off is always 0 dB', () {
      expect(ReplayGainMath.engineGainDb(_t(tg: -5, tp: 0.5), ReplayGainMode.off), 0);
      expect(ReplayGainMath.taggedGain(_t(tg: -5), ReplayGainMode.off), isNull);
    });

    test('track mode: track gain, album fallback; album mode: the reverse', () {
      final both = _t(tg: -8, ag: -4);
      expect(ReplayGainMath.taggedGain(both, ReplayGainMode.track), -8);
      expect(ReplayGainMath.taggedGain(both, ReplayGainMode.album), -4);
      expect(ReplayGainMath.taggedGain(_t(ag: -4), ReplayGainMode.track), -4);
      expect(ReplayGainMath.taggedGain(_t(tg: -8), ReplayGainMode.album), -8);
      expect(ReplayGainMath.taggedGain(_t(), ReplayGainMode.album), isNull);
    });

    test('headroom is applied on top; untagged tracks only get the headroom', () {
      expect(ReplayGainMath.engineGainDb(_t(tg: -8), ReplayGainMode.track), -14);
      expect(ReplayGainMath.engineGainDb(_t(), ReplayGainMode.track), -6);
      // Positive gains up to the headroom are representable.
      expect(ReplayGainMath.engineGainDb(_t(tg: 4), ReplayGainMode.track), -2);
      expect(ReplayGainMath.engineGainDb(_t(tg: 6), ReplayGainMode.track), 0);
      // Beyond it the volume cap (1.0) wins.
      expect(ReplayGainMath.engineGainDb(_t(tg: 9), ReplayGainMode.track), 0);
      expect(ReplayGainMath.engineGainDb(_t(tg: 0), ReplayGainMode.track, preampDb: 3), -3);
    });

    test('peak prevents clipping', () {
      // +5 dB gain on a track peaking at 0.5 (−6.02 dBFS): limited to +6.02 dB total → −... headroom included.
      final t = _t(tg: 5, tp: 0.5);
      expect(ReplayGainMath.engineGainDb(t, ReplayGainMode.track), closeTo(-1, 1e-9));
      // Hot peak: the limit −20·log10(peak) is positive for peak < 1 but the result is then capped by gain.
      final hot = _t(tg: -2, tp: 2.0); // inter-sample overs above full scale
      expect(ReplayGainMath.engineGainDb(hot, ReplayGainMode.track), closeTo(_peakLimit(2.0), 1e-9));
      expect(ReplayGainMath.engineGainDb(hot, ReplayGainMode.track), lessThan(-6));
    });

    test('peak follows the gain that was picked', () {
      final t = _t(tg: -3, ag: 5, tp: 0.4, ap: 0.9);
      expect(ReplayGainMath.taggedPeak(t, ReplayGainMode.track), 0.4);
      expect(ReplayGainMath.taggedPeak(t, ReplayGainMode.album), 0.9);
      expect(ReplayGainMath.taggedPeak(_t(tg: -3, tp: 0.4, ap: 0.9), ReplayGainMode.album), 0.4);
      expect(ReplayGainMath.taggedPeak(_t(ag: -3, tp: 0.4, ap: 0.9), ReplayGainMode.track), 0.9);
      expect(ReplayGainMath.taggedPeak(_t(tg: -3), ReplayGainMode.track), isNull);
      expect(ReplayGainMath.taggedPeak(_t(tg: -3, tp: 0), ReplayGainMode.track), isNull);
    });
  });

  group('PlaybackService', () {
    late Harness h;
    late AppSettings settings;
    late List<int> ids;

    setUp(() async {
      h = Harness();
      h.start();
      settings = AppSettings(h.db);
      ids = [
        ...await h.addTracks(['a'], rgTrackGain: -8, rgAlbumGain: -3, rgTrackPeak: 0.9, rgAlbumPeak: 0.95),
        ...await h.addTracks(['b'], rgAlbumGain: 2),
        ...await h.addTracks(['c']),
      ];
    });

    tearDown(() async {
      await h.close();
      await settings.dispose();
    });

    test('off leaves the engine at 0 dB', () async {
      await h.service.playTracks(ids, source: PlaySource.album, label: 'x');
      await h.settle();
      expect(h.engine.gainDb, 0);
    });

    test('track mode sets gain per loaded item and follows gapless transitions', () async {
      await settings.set(AppSettings.replayGain, ReplayGainMode.track);
      await h.service.playTracks(ids, source: PlaySource.album, label: 'x');
      await h.settle();
      expect(h.engine.gainDb, -14);
      await h.playToEnd(); // gapless into b: no track gain → album fallback 2 − 6
      expect(h.engine.gainDb, -4);
      await h.playToEnd(); // c: untagged
      expect(h.engine.gainDb, -6);
    });

    test('album mode and re-application when the setting changes', () async {
      await h.service.playTracks(ids, source: PlaySource.album, label: 'x');
      await h.settle();
      expect(h.engine.gainDb, 0);
      await settings.set(AppSettings.replayGain, ReplayGainMode.album);
      await h.settle();
      expect(h.engine.gainDb, -9);
      await settings.set(AppSettings.replayGain, ReplayGainMode.track);
      await h.settle();
      expect(h.engine.gainDb, -14);
      await settings.set(AppSettings.replayGain, ReplayGainMode.off);
      await h.settle();
      expect(h.engine.gainDb, 0);
    });

    test('a setting change with nothing loaded is harmless', () async {
      await settings.set(AppSettings.replayGain, ReplayGainMode.track);
      await h.settle();
      expect(h.engine.gainDb, 0);
    });
  });
}
