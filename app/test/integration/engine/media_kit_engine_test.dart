import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/integration/audio_engine.dart';
import 'package:oxwald_app/integration/engine/media_kit_engine.dart';

class FakeMpv implements MpvPlayer {
  final playingC = StreamController<bool>.broadcast(sync: true);
  final completedC = StreamController<bool>.broadcast(sync: true);
  final bufferingC = StreamController<bool>.broadcast(sync: true);
  final positionC = StreamController<Duration>.broadcast(sync: true);
  final durationC = StreamController<Duration>.broadcast(sync: true);
  final errorC = StreamController<String>.broadcast(sync: true);
  final calls = <String>[];
  Object? openError;

  @override
  Stream<bool> get playing => playingC.stream;
  @override
  Stream<bool> get completed => completedC.stream;
  @override
  Stream<bool> get buffering => bufferingC.stream;
  @override
  Stream<Duration> get position => positionC.stream;
  @override
  Stream<Duration> get duration => durationC.stream;
  @override
  Stream<String> get errors => errorC.stream;

  @override
  Future<void> open(String path, {Duration? start, Duration? end}) async {
    calls.add('open $path ${start?.inMilliseconds} ${end?.inMilliseconds}');
    if (openError != null) throw openError!;
  }

  @override
  Future<void> play() async => calls.add('play');
  @override
  Future<void> pause() async => calls.add('pause');
  @override
  Future<void> stop() async => calls.add('stop');
  @override
  Future<void> seek(Duration position) async => calls.add('seek ${position.inMilliseconds}');
  @override
  Future<void> setRate(double rate) async => calls.add('rate $rate');
  @override
  Future<void> setPitch(double pitch) async => calls.add('pitch $pitch');
  @override
  Future<void> setVolume(double volume) async => calls.add('volume ${volume.toStringAsFixed(1)}');
  @override
  Future<void> dispose() async => calls.add('dispose');
}

const track = EngineSource(uid: 7, path: '/m/a.ape', durationMs: 60000);

void main() {
  late FakeMpv mpv;
  late MediaKitEngine engine;
  late List<int?> completions;

  setUp(() {
    mpv = FakeMpv();
    engine = MediaKitEngine(playerFactory: () => mpv);
    completions = [];
    engine.completions.listen(completions.add);
  });

  test('the player is created lazily; settings made before are applied on load', () async {
    var created = 0;
    final e = MediaKitEngine(
      playerFactory: () {
        created++;
        return mpv;
      },
    );
    await e.setVolume(0.5);
    await e.setGainDb(-6);
    await e.setSpeed(1.25, keepPitch: false);
    await e.setCrossfade(const Duration(seconds: 3));
    await e.setNext(track);
    await e.pause();
    await e.play();
    await e.seek(10);
    await e.stop();
    expect(created, 0);
    expect(e.state.status, EngineStatus.idle);
    expect(e.audioSessionId, isNull);
    await e.load(track, play: true);
    expect(created, 1);
    expect(
      mpv.calls,
      containsAllInOrder(['open /m/a.ape null null', 'volume 25.1', 'rate 1.25', 'pitch 1.25', 'play']),
    );
    await e.dispose();
  });

  test('load / play / pause / seek / speed / volume go to mpv', () async {
    await engine.load(track, positionMs: 3000);
    expect(
      mpv.calls,
      containsAllInOrder(['open /m/a.ape null null', 'volume 100.0', 'rate 1.0', 'pitch 1.0', 'seek 3000']),
    );
    expect(mpv.calls, isNot(contains('play')));
    expect(engine.state.status, EngineStatus.ready);
    expect(engine.state.uid, 7);
    expect(engine.state.positionMs, 3000);
    await engine.play();
    await engine.pause();
    await engine.seek(-5);
    await engine.setSpeed(2, keepPitch: true);
    await engine.setVolume(2);
    await engine.setGainDb(-20);
    expect(mpv.calls, containsAllInOrder(['play', 'pause', 'seek 0', 'rate 2.0', 'pitch 1.0', 'volume 10.0']));
  });

  test('states mirror mpv streams', () async {
    await engine.load(track);
    mpv.playingC.add(true);
    mpv.positionC.add(const Duration(seconds: 4));
    mpv.durationC.add(const Duration(seconds: 61));
    expect(engine.state.playing, isTrue);
    expect(engine.state.positionMs, 4000);
    expect(engine.state.durationMs, 61000);
    mpv.bufferingC.add(true);
    expect(engine.state.status, EngineStatus.buffering);
  });

  test('a chapter clip is opened with start/end and positions are relative', () async {
    const clip = EngineSource(uid: 8, path: '/b.wma', durationMs: 100000, startMs: 10000, endMs: 40000);
    await engine.load(clip, positionMs: 1000, play: true);
    expect(mpv.calls.first, 'open /b.wma 10000 40000');
    expect(mpv.calls, contains('seek 11000'));
    mpv.positionC.add(const Duration(seconds: 15));
    mpv.durationC.add(const Duration(seconds: 100));
    expect(engine.state.positionMs, 5000);
    expect(engine.state.durationMs, 30000);
    await engine.seek(2000);
    expect(mpv.calls, contains('seek 12000'));
  });

  test('completion is reported once as null, then rearmed by play/seek/load', () async {
    mpv.completedC.add(true); // nothing loaded: ignored
    await engine.load(track, play: true);
    mpv.completedC.add(false);
    mpv.completedC.add(true);
    mpv.completedC.add(true);
    await pumpEventQueue();
    expect(completions, [null]);
    expect(engine.state.status, EngineStatus.completed);
    expect(engine.state.playing, isFalse);
    await engine.seek(0);
    mpv.completedC.add(true);
    await pumpEventQueue();
    expect(completions, [null, null]);
    await engine.play();
    mpv.completedC.add(true);
    await pumpEventQueue();
    expect(completions, hasLength(3));
  });

  test('errors: from mpv while loaded, and from open', () async {
    mpv.errorC.add('ignored'); // nothing loaded
    await engine.load(track);
    mpv.errorC.add('bad frame');
    expect(engine.state.status, EngineStatus.error);
    expect(engine.state.error, 'bad frame');
    mpv.openError = StateError('nope');
    await engine.load(track, play: true);
    expect(engine.state.status, EngineStatus.error);
    expect(mpv.calls.where((c) => c == 'play'), isEmpty);
  });

  test('stop clears the state; dispose releases mpv and closes streams', () async {
    await engine.load(track, play: true);
    mpv.playingC.add(true);
    await engine.stop();
    expect(engine.state.uid, isNull);
    expect(engine.state.playing, isFalse);
    final done = Completer<void>();
    engine.states.listen(null, onDone: done.complete);
    await engine.dispose();
    await engine.dispose();
    await done.future;
    expect(mpv.calls.where((c) => c == 'dispose'), hasLength(1));
  });
}
