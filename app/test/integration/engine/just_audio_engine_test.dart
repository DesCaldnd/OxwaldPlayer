import 'dart:async';

import 'package:audio_session/audio_session.dart' show AndroidAudioUsage;
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:oxwald_app/integration/audio_engine.dart';
import 'package:oxwald_app/integration/engine/engine_math.dart';
import 'package:oxwald_app/integration/engine/just_audio_engine.dart';

import 'fake_just_audio_platform.dart';

class ManualTimer implements Timer {
  ManualTimer(this.period, this.callback);

  final Duration period;
  final void Function(Timer) callback;
  bool _active = true;
  int _ticks = 0;

  @override
  void cancel() => _active = false;

  @override
  bool get isActive => _active;

  @override
  int get tick => _ticks;

  void fire() {
    if (!_active) return;
    _ticks++;
    callback(this);
  }
}

class ManualTimers {
  final List<ManualTimer> all = [];

  Timer create(Duration period, void Function(Timer) cb) {
    final t = ManualTimer(period, cb);
    all.add(t);
    return t;
  }

  List<ManualTimer> active(Duration period) => all.where((t) => t.isActive && t.period == period).toList();

  void fire(Duration period, {int times = 1}) {
    for (var i = 0; i < times; i++) {
      for (final t in active(period)) {
        t.fire();
      }
    }
  }
}

const tick = Duration(milliseconds: 250);
const step = Duration(milliseconds: 50);

EngineSource src(int uid, {int durationMs = 180000, int startMs = 0, int? endMs, String? path}) =>
    EngineSource(uid: uid, path: path ?? '/music/$uid.mp3', durationMs: durationMs, startMs: startMs, endMs: endMs);

Future<void> settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeJustAudioPlatform platform;
  late ManualTimers timers;
  late JustAudioEngine engine;
  late List<int?> completions;
  late List<EngineState> states;
  late List<int?> sessionIds;

  FakePlatformPlayer native(int i) => platform.players[i];

  setUp(() {
    platform = FakeJustAudioPlatform();
    JustAudioPlatform.instance = platform;
    timers = ManualTimers();
    engine = JustAudioEngine(timerFactory: timers.create, tick: tick, fadeStep: step);
    completions = [];
    states = [];
    engine.completions.listen(completions.add);
    engine.states.listen(states.add);
    sessionIds = [];
    engine.audioSessionIdChanges.listen(sessionIds.add);
  });

  tearDown(() async {
    await engine.dispose();
  });

  group('sources', () {
    test('plain file and content uri', () {
      final a = audioSourceFor(src(1)) as ProgressiveAudioSource;
      expect(a.uri, Uri.file('/music/1.mp3'));
      expect(a.tag, 1);
      final b = audioSourceFor(src(2, path: 'content://media/external/audio/2')) as ProgressiveAudioSource;
      expect(b.uri.scheme, 'content');
    });

    test('chapter clip', () {
      final c = audioSourceFor(src(3, startMs: 1000, endMs: 5000)) as ClippingAudioSource;
      expect(c.start, const Duration(seconds: 1));
      expect(c.end, const Duration(seconds: 5));
      final open = audioSourceFor(src(4, startMs: 1000)) as ClippingAudioSource;
      expect(open.end, isNull);
      expect(playableDurationMs(src(3, startMs: 1000, endMs: 5000)), 4000);
      expect(playableDurationMs(src(4, durationMs: 10000, startMs: 1000)), 9000);
      expect(playableDurationMs(src(5, durationMs: 100, startMs: 1000)), 0);
    });
  });

  group('basic playback', () {
    test('initial state', () {
      final s = engine.state;
      expect(s.uid, isNull);
      expect(s.status, EngineStatus.idle);
      expect(s.playing, isFalse);
      expect(s.durationMs, 0);
      expect(engine.audioSessionId, isNull);
      expect(engine.crossfade, Duration.zero);
    });

    test('load and play a source', () async {
      await engine.load(src(1), positionMs: 1500, play: true);
      await settle();
      final p = native(0);
      expect(p.uris, [Uri.file('/music/1.mp3').toString()]);
      expect(p.position, const Duration(milliseconds: 1500));
      expect(p.playing, isTrue);
      expect(p.usage, AndroidAudioUsage.media.value);
      final s = engine.state;
      expect(s.uid, 1);
      expect(s.status, EngineStatus.ready);
      expect(s.playing, isTrue);
      expect(s.durationMs, 180000);
      expect(engine.audioSessionId, p.sessionId);
      expect(states.any((s) => s.status == EngineStatus.loading), isTrue);
    });

    test('load chapter clip', () async {
      await engine.load(src(1, startMs: 60000, endMs: 120000));
      await settle();
      expect(native(0).uris.single, endsWith('[60000-120000]'));
      expect(native(0).playing, isFalse);
    });

    test('pause, play, seek, stop', () async {
      await engine.load(src(1));
      await engine.play();
      await settle();
      expect(native(0).playing, isTrue);
      expect(timers.active(tick), hasLength(1));
      timers.fire(tick);
      expect(states.last.playing, isTrue);
      await engine.pause();
      await settle();
      expect(native(0).playing, isFalse);
      expect(timers.active(tick), isEmpty);
      await engine.seek(42000);
      expect(native(0).calls, contains('seek 42000'));
      await engine.seek(-5);
      expect(native(0).calls, contains('seek 0'));
      await engine.stop();
      await settle();
      expect(engine.state.playing, isFalse);
    });

    test('load error is reported', () async {
      platform.failUriContaining = 'bad';
      await engine.load(src(1, path: '/music/bad.mp3'), play: true);
      await settle();
      expect(engine.state.status, EngineStatus.error);
      expect(engine.state.error, isNotNull);
      platform.failUriContaining = null;
      await engine.load(src(2));
      await settle();
      expect(engine.state.status, EngineStatus.ready);
      expect(engine.state.error, isNull);
    });

    test('playback error event is reported', () async {
      await engine.load(src(1));
      await settle();
      native(0).fail(1, 'decoder');
      await settle();
      expect(engine.state.status, EngineStatus.error);
    });

    test('maps processing states', () async {
      await engine.load(src(1));
      await settle();
      native(0).emit(state: ProcessingStateMessage.buffering);
      await settle();
      expect(engine.state.status, EngineStatus.buffering);
      native(0).emit(state: ProcessingStateMessage.loading);
      await settle();
      expect(engine.state.status, EngineStatus.loading);
    });

    test('completion without next reports null once', () async {
      await engine.load(src(1), play: true);
      await settle();
      native(0).emit(state: ProcessingStateMessage.completed, position: const Duration(minutes: 3));
      await settle();
      native(0).emit(state: ProcessingStateMessage.completed);
      await settle();
      expect(completions, [null]);
      expect(engine.state.status, EngineStatus.completed);
    });
  });

  group('volume, gain, speed', () {
    test('volume combines with replay gain', () async {
      await engine.load(src(1));
      await settle();
      await engine.setVolume(0.5);
      expect(native(0).volume, closeTo(0.5, 1e-9));
      await engine.setGainDb(-6);
      expect(native(0).volume, closeTo(0.5 * EngineMath.gainToLinear(-6), 1e-9));
      await engine.setGainDb(20);
      expect(native(0).volume, 1.0);
      await engine.setVolume(3);
      expect(native(0).volume, 1.0);
    });

    test('speed keeps or follows pitch', () async {
      await engine.load(src(1));
      await settle();
      await engine.setSpeed(1.5, keepPitch: true);
      expect(native(0).speed, 1.5);
      expect(native(0).pitch, 1.0);
      await engine.setSpeed(0.75, keepPitch: false);
      expect(native(0).speed, 0.75);
      expect(native(0).pitch, 0.75);
    });
  });

  group('gapless', () {
    test('next is appended and auto-advance reports the new uid', () async {
      await engine.load(src(1), play: true);
      await settle();
      await engine.setNext(src(2));
      await settle();
      final p = native(0);
      expect(p.uris, hasLength(2));
      p.emit(index: 1, position: Duration.zero);
      await settle();
      expect(completions, [2]);
      expect(p.uris, [Uri.file('/music/2.mp3').toString()]);
      expect(p.calls, contains('remove 0-1'));
      expect(engine.state.uid, 2);
      // The platform reports index 0 after removal: no second completion.
      expect(completions, [2]);
      // Next preload replaces nothing because only current remains.
      await engine.setNext(src(3));
      await settle();
      expect(p.uris, hasLength(2));
    });

    test('replacing and clearing next', () async {
      await engine.load(src(1));
      await settle();
      await engine.setNext(src(2));
      await engine.setNext(src(3));
      await settle();
      final p = native(0);
      expect(p.uris.last, Uri.file('/music/3.mp3').toString());
      expect(p.uris, hasLength(2));
      await engine.setNext(null);
      await settle();
      expect(p.uris, hasLength(1));
    });

    test('setNext before anything is loaded is kept only as intent', () async {
      await engine.setNext(src(2));
      await settle();
      expect(platform.players, isEmpty);
      expect(engine.state.uid, isNull);
    });
  });

  group('crossfade', () {
    test('clamps the setting', () async {
      await engine.setCrossfade(const Duration(seconds: 30));
      expect(engine.crossfade, EngineMath.maxCrossfade);
      await engine.setCrossfade(const Duration(seconds: -1));
      expect(engine.crossfade, Duration.zero);
    });

    Future<void> startWithNext({int nextDurationMs = 180000}) async {
      await engine.setCrossfade(const Duration(seconds: 4));
      await engine.load(src(1), play: true);
      await settle();
      await engine.setNext(src(2, durationMs: nextDurationMs));
      await settle();
    }

    test('preloads next into a second silent player', () async {
      await startWithNext();
      expect(platform.players, hasLength(2));
      expect(native(0).uris, hasLength(1));
      expect(native(1).uris, [Uri.file('/music/2.mp3').toString()]);
      expect(native(1).volume, 0.0);
      expect(native(1).playing, isFalse);
    });

    test('fades in next near the end of current', () async {
      await startWithNext();
      final a = native(0);
      final b = native(1);
      a.emit(position: const Duration(seconds: 100));
      await settle();
      timers.fire(tick);
      expect(engine.isCrossfading, isFalse);
      a.emit(position: const Duration(seconds: 177));
      await settle();
      timers.fire(tick);
      await settle();
      expect(engine.isCrossfading, isTrue);
      expect(completions, [2]);
      expect(engine.state.uid, 2);
      expect(b.playing, isTrue);
      timers.fire(step, times: 40);
      await settle();
      expect(b.volume, closeTo(EngineMath.fadeIn(0.5), 1e-9));
      expect(a.volume, closeTo(EngineMath.fadeOut(0.5), 1e-9));
      timers.fire(step, times: 40);
      await settle();
      expect(engine.isCrossfading, isFalse);
      expect(b.volume, 1.0);
      expect(platform.disposed, contains(a.id)); // just_audio stop() releases the outgoing native player
      expect(engine.audioSessionId, b.sessionId);
      expect(sessionIds, containsAllInOrder([a.sessionId, b.sessionId]));
      // The outgoing player completing later does not report anything.
      a.emit(state: ProcessingStateMessage.completed);
      await settle();
      expect(completions, [2]);
    });

    test('pause during a crossfade finishes it', () async {
      await startWithNext();
      native(0).emit(position: const Duration(seconds: 178));
      await settle();
      timers.fire(tick);
      await settle();
      expect(engine.isCrossfading, isTrue);
      await engine.pause();
      await settle();
      expect(engine.isCrossfading, isFalse);
      expect(native(1).playing, isFalse);
      expect(native(1).volume, 1.0);
    });

    test('early end switches instantly', () async {
      await startWithNext();
      native(0).emit(state: ProcessingStateMessage.completed);
      await settle();
      expect(completions, [2]);
      expect(engine.isCrossfading, isFalse);
      expect(native(1).playing, isTrue);
      expect(native(1).volume, 1.0);
    });

    test('load during crossfade cancels it and reuses the active deck', () async {
      await startWithNext();
      native(0).emit(position: const Duration(seconds: 178));
      await settle();
      timers.fire(tick);
      await settle();
      await engine.load(src(9));
      await settle();
      expect(engine.isCrossfading, isFalse);
      expect(native(1).uris, [Uri.file('/music/9.mp3').toString()]);
      expect(engine.state.uid, 9);
    });

    test('switching mode reroutes the preloaded next', () async {
      await engine.load(src(1));
      await settle();
      await engine.setNext(src(2));
      await settle();
      expect(native(0).uris, hasLength(2));
      await engine.setCrossfade(const Duration(seconds: 3));
      await settle();
      expect(native(0).uris, hasLength(1));
      expect(native(1).uris, hasLength(1));
      await engine.setCrossfade(Duration.zero);
      await settle();
      expect(native(0).uris, hasLength(2));
      await engine.setNext(null);
      await settle();
      expect(native(0).uris, hasLength(1));
    });

    test('failed preload falls back to stop', () async {
      await engine.setCrossfade(const Duration(seconds: 4));
      await engine.load(src(1), play: true);
      await settle();
      platform.failUriContaining = 'bad';
      await engine.setNext(src(2, path: '/music/bad.mp3'));
      await settle();
      native(0).emit(state: ProcessingStateMessage.completed);
      await settle();
      expect(completions, [null]);
    });

    test('crossfade clear of next stops the standby', () async {
      await startWithNext();
      await engine.setNext(null);
      await settle();
      timers.fire(tick);
      expect(engine.isCrossfading, isFalse);
    });

    test('speed and volume apply to both decks', () async {
      await startWithNext();
      await engine.setSpeed(2.0, keepPitch: false);
      await engine.setVolume(0.5);
      expect(native(1).speed, 2.0);
      expect(native(1).pitch, 2.0);
      expect(native(1).volume, 0.0); // silent until it fades in
      expect(native(0).volume, 0.5);
    });
  });

  test('dispose is idempotent and disposes players', () async {
    await engine.load(src(1));
    await settle();
    await engine.dispose();
    await engine.dispose();
    expect(platform.disposed, isNotEmpty);
  });
}
