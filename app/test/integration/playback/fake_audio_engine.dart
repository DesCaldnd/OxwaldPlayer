import 'dart:async';

import 'package:oxwald_app/integration/audio_engine.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_platform/oxwald_platform.dart';

/// Scriptable [AudioEngine]: tests move time with [advance], end tracks with [finish] and fail
/// sources with [throwOnLoad] / [failCurrent]. Streams are synchronous.
class FakeAudioEngine implements AudioEngine {
  final _states = StreamController<EngineState>.broadcast(sync: true);
  final _completions = StreamController<int?>.broadcast(sync: true);

  /// Paths whose [load] throws (missing file / unsupported format).
  final throwOnLoad = <String>{};

  /// Every call, e.g. `load 3`, `setNext 4`, `setNext null`, `play`, `pause`, `seek 0`, `stop`.
  final calls = <String>[];

  EngineSource? current;
  EngineSource? next;
  EngineStatus status = EngineStatus.idle;
  bool playing = false;
  int position = 0;
  double volume = 1.0;
  double gainDb = 0;
  double speed = 1.0;
  bool keepPitch = true;

  @override
  EngineState get state => EngineState(
    uid: current?.uid,
    status: status,
    playing: playing,
    positionMs: position,
    durationMs: current?.durationMs ?? 0,
  );

  @override
  Stream<EngineState> get states => _states.stream;

  @override
  Stream<int?> get completions => _completions.stream;

  void _emit([String? error]) => _states.add(
    EngineState(
      uid: current?.uid,
      status: status,
      playing: playing,
      positionMs: position,
      durationMs: current?.durationMs ?? 0,
      error: error,
    ),
  );

  @override
  Future<void> load(EngineSource source, {int positionMs = 0, bool play = false}) async {
    calls.add('load ${source.uid}');
    if (throwOnLoad.contains(source.path)) {
      current = null;
      status = EngineStatus.error;
      throw StateError('cannot open ${source.path}');
    }
    current = source;
    next = null;
    position = positionMs;
    playing = play;
    status = EngineStatus.ready;
    _emit();
  }

  @override
  Future<void> setNext(EngineSource? source) async {
    calls.add('setNext ${source?.uid}');
    next = source;
  }

  @override
  Future<void> play() async {
    calls.add('play');
    playing = true;
    _emit();
  }

  @override
  Future<void> pause() async {
    calls.add('pause');
    playing = false;
    _emit();
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
    playing = false;
    current = null;
    next = null;
    status = EngineStatus.idle;
    _emit();
  }

  @override
  Future<void> seek(int positionMs) async {
    calls.add('seek $positionMs');
    position = positionMs;
    _emit();
  }

  @override
  Future<void> setSpeed(double speed, {required bool keepPitch}) async {
    this.speed = speed;
    this.keepPitch = keepPitch;
  }

  @override
  Future<void> setVolume(double volume) async => this.volume = volume;

  @override
  Future<void> setGainDb(double db) async => gainDb = db;

  @override
  Future<void> setCrossfade(Duration duration) async {}

  @override
  int? get audioSessionId => null;

  /// Plays [ms] of media (no-op while paused) and reports the position.
  void advance(int ms) {
    if (!playing || current == null) return;
    position += ms;
    _emit();
  }

  /// Emits a buffering / ready status for the current source.
  void setStatus(EngineStatus s) {
    status = s;
    _emit();
  }

  /// The current source ends naturally: gapless to [next] or stop.
  void finish() {
    final n = next;
    if (n != null) {
      current = n;
      next = null;
      position = 0;
      _emit();
      _completions.add(n.uid);
    } else {
      playing = false;
      status = EngineStatus.completed;
      _emit();
      _completions.add(null);
    }
  }

  /// Decoder error on the current source (e.g. DRM detected while playing).
  void failCurrent([String error = 'decoder error']) {
    playing = false;
    status = EngineStatus.error;
    _emit(error);
  }

  @override
  Future<void> dispose() async {
    await _states.close();
    await _completions.close();
  }
}

/// [AudioFocusPlatform] recording calls; tests push policy events with [send].
class FakeAudioFocus implements AudioFocusPlatform {
  final _events = StreamController<AudioFocusEvent>.broadcast(sync: true);
  AudioFocusRequestResult result = AudioFocusRequestResult.granted;
  int requests = 0;
  int abandons = 0;
  final playingReports = <bool>[];

  @override
  Future<void> configure({required FocusLossBehavior behavior, double duckLevel = 0.3}) async {}

  @override
  Future<AudioFocusRequestResult> request() async {
    requests++;
    return result;
  }

  @override
  Future<void> abandon() async => abandons++;

  @override
  Future<void> setPlaying(bool playing) async => playingReports.add(playing);

  @override
  Stream<AudioFocusEvent> get events => _events.stream;

  void send(AudioFocusEventType type, {AudioFocusReason reason = AudioFocusReason.unknown, double? level}) =>
      _events.add(AudioFocusEvent(type, reason: reason, level: level));
}

/// Manual periodic timers for the position ticker / autosaver.
class ManualTimers {
  final timers = <ManualTimer>[];

  Timer periodic(Duration period, void Function(Timer) callback) {
    final t = ManualTimer(callback);
    timers.add(t);
    return t;
  }

  Timer oneShot(Duration duration, void Function() callback) {
    final t = ManualTimer((_) => callback());
    timers.add(t);
    return t;
  }

  /// Fires every active timer once.
  void fire() {
    for (final t in List.of(timers)) {
      if (t.isActive) t.callback(t);
    }
  }

  int get active => timers.where((t) => t.isActive).length;
}

class ManualTimer implements Timer {
  ManualTimer(this.callback);
  final void Function(Timer) callback;
  bool _active = true;

  @override
  void cancel() => _active = false;

  @override
  bool get isActive => _active;

  @override
  int get tick => 0;
}
