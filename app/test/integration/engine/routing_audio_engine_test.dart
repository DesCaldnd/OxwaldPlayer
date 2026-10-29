import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/integration/audio_engine.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:oxwald_app/integration/engine/just_audio_engine.dart';
import 'package:oxwald_app/integration/engine/routing_audio_engine.dart';
import 'fake_just_audio_platform.dart';

import '../playback/fake_audio_engine.dart';

EngineSource src(int uid, String path) => EngineSource(uid: uid, path: path, durationMs: 1000);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeAudioEngine exo;
  late FakeAudioEngine mpv;
  late RoutingAudioEngine engine;
  late List<int?> completions;
  late List<EngineState> states;

  setUp(() {
    exo = FakeAudioEngine();
    mpv = FakeAudioEngine();
    engine = RoutingAudioEngine(exo, mpv);
    completions = [];
    states = [];
    engine.completions.listen(completions.add);
    engine.states.listen(states.add);
  });

  test('needsMediaKit follows the extension', () {
    expect(needsMediaKit('/a.mp3'), isFalse);
    expect(needsMediaKit('/a.ac3'), isFalse);
    expect(needsMediaKit('/a.APE'), isTrue);
    expect(needsMediaKit('/a.dsf'), isTrue);
  });

  test('routes load by extension and switches back', () async {
    await engine.load(src(1, '/a.mp3'), play: true);
    expect(exo.current?.uid, 1);
    expect(mpv.calls, isNot(contains('load 2')));
    await engine.load(src(2, '/b.ape'), positionMs: 5);
    expect(mpv.current?.uid, 2);
    expect(exo.calls, containsAllInOrder(['stop', 'setNext null']));
    expect(engine.active, same(mpv));
    expect(engine.state.uid, 2);
    await engine.play();
    await engine.pause();
    await engine.seek(7);
    await engine.stop();
    expect(mpv.calls, containsAllInOrder(['load 2', 'play', 'pause', 'seek 7', 'stop']));
    await engine.load(src(3, '/c.flac'));
    expect(engine.active, same(exo));
    expect(engine.audioSessionId, isNull);
  });

  test('settings reach both engines and are re-applied on a switch', () async {
    await engine.setVolume(0.5);
    await engine.setGainDb(-3);
    await engine.setSpeed(1.5, keepPitch: false);
    await engine.setCrossfade(const Duration(seconds: 2));
    for (final e in [exo, mpv]) {
      expect(e.volume, 0.5);
      expect(e.gainDb, -3);
      expect(e.speed, 1.5);
      expect(e.keepPitch, isFalse);
    }
    mpv.volume = 1;
    await engine.load(src(1, '/a.wv'));
    expect(mpv.volume, 0.5);
  });

  test('setNext: same backend is preloaded, cross backend is withheld', () async {
    await engine.load(src(1, '/a.mp3'));
    await engine.setNext(src(2, '/b.mp3'));
    expect(exo.next?.uid, 2);
    await engine.setNext(src(3, '/c.ape'));
    expect(exo.next, isNull);
    expect(mpv.calls.where((c) => c.startsWith('setNext') && c != 'setNext null'), isEmpty);
    await engine.setNext(null);
    expect(exo.next, isNull);
  });

  test('cross-engine end reports null; the next load switches engines', () async {
    await engine.load(src(1, '/a.mp3'), play: true);
    await engine.setNext(src(2, '/b.ape'));
    exo.finish();
    await pumpEventQueue();
    expect(completions, [null]);
    await engine.load(src(2, '/b.ape'), play: true);
    expect(engine.active, same(mpv));
    mpv.finish();
    await pumpEventQueue();
    expect(completions, [null, null]);
  });

  test('same-engine gapless advance forwards the uid', () async {
    await engine.load(src(1, '/a.mp3'));
    await engine.setNext(src(2, '/b.mp3'));
    exo.finish();
    await pumpEventQueue();
    expect(completions, [2]);
  });

  test('states and completions come from the active engine only', () async {
    await engine.load(src(1, '/a.mp3'), play: true);
    states.clear();
    mpv.playing = true;
    mpv.current = src(9, '/z.ape');
    mpv.advance(10);
    mpv.finish();
    await pumpEventQueue();
    expect(states, isEmpty);
    expect(completions, isEmpty);
    exo.advance(10);
    await pumpEventQueue();
    expect(states, isNotEmpty);
  });

  test('audioSessionIdChanges fires on a backend switch', () async {
    final ids = <int?>[];
    engine.audioSessionIdChanges.listen(ids.add);
    await engine.load(src(1, '/a.ape'));
    await Future<void>.delayed(Duration.zero);
    expect(ids, [null]);
  });

  test('dispose disposes both and closes streams', () async {
    final done = Completer<void>();
    engine.states.listen(null, onDone: done.complete);
    await engine.dispose();
    await engine.dispose();
    await done.future;
    // The wrapped engines are closed: no event reaches the (closed) router any more.
    expect(() => exo.advance(1), returnsNormally);
  });

  test('relays the ExoPlayer session id changes while ExoPlayer is active', () async {
    final platform = FakeJustAudioPlatform();
    JustAudioPlatform.instance = platform;
    final real = RoutingAudioEngine(JustAudioEngine(), mpv);
    final ids = <int?>[];
    real.audioSessionIdChanges.listen(ids.add);
    await real.load(src(1, '/a.mp3'));
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(ids, contains(platform.players.first.sessionId));
    expect(real.audioSessionId, platform.players.first.sessionId);
    await real.load(src(2, '/b.ape'));
    await real.dispose();
  });
}
