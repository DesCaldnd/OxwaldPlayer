import 'dart:async';

import 'package:oxwald_library/oxwald_library.dart' show AudioFormats, DecoderEngine;

import '../audio_engine.dart';
import 'just_audio_engine.dart' show JustAudioEngine;

/// Which backend plays [path]: media_kit (libmpv) for the rare formats ExoPlayer cannot open, else ExoPlayer.
bool needsMediaKit(String path) => AudioFormats.engineFor(path) == DecoderEngine.mediaKit;

/// [AudioEngine] that delegates to a primary engine (just_audio/ExoPlayer) and to a fallback (media_kit) for paths
/// whose extension is in [AudioFormats.mediaKitExtensions].
///
/// * The preloaded next source is handed to the active engine only when it belongs to the same backend; otherwise it
///   is kept back and, when the current source ends, [completions] reports `null` — PlaybackService then loads the
///   next item itself (it treats `null` with an advanced queue as "load current"), so cross-engine transitions have a
///   short gap.
/// * [states] come from the active engine only; [completions] too (the idle engine is silent).
/// * Volume, gain, speed and crossfade settings are pushed to both engines, so a switch keeps them.
/// * [audioSessionId] is the active engine's (null on the media_kit backend).
class RoutingAudioEngine implements AudioEngine {
  RoutingAudioEngine(this.primary, this.fallback, {bool Function(String path) useFallback = needsMediaKit})
    : _useFallback = useFallback {
    _active = primary;
    _subs.addAll([
      primary.states.listen((s) => _forward(primary, s)),
      fallback.states.listen((s) => _forward(fallback, s)),
      primary.completions.listen((u) => _forwardCompletion(primary, u)),
      fallback.completions.listen((u) => _forwardCompletion(fallback, u)),
    ]);
    final p = primary;
    if (p is JustAudioEngine) {
      _subs.add(
        p.audioSessionIdChanges.listen((id) {
          if (!_disposed && _active == primary) _sessionIds.add(id);
        }),
      );
    }
  }

  final AudioEngine primary;
  final AudioEngine fallback;
  final bool Function(String path) _useFallback;
  final List<StreamSubscription<Object?>> _subs = [];
  final _states = StreamController<EngineState>.broadcast();
  final _completions = StreamController<int?>.broadcast();
  final _sessionIds = StreamController<int?>.broadcast();

  late AudioEngine _active;
  bool _disposed = false;

  double _volume = 1.0;
  double _gainDb = 0;
  double _speed = 1.0;
  bool _keepPitch = true;
  Duration _crossfade = Duration.zero;

  /// The engine currently owning playback.
  AudioEngine get active => _active;

  AudioEngine _engineFor(EngineSource s) => _useFallback(s.path) ? fallback : primary;

  @override
  Stream<EngineState> get states => _states.stream;

  @override
  EngineState get state => _active.state;

  @override
  Stream<int?> get completions => _completions.stream;

  @override
  int? get audioSessionId => _active.audioSessionId;

  /// Fires when [audioSessionId] changes (ExoPlayer re-created, or a switch between backends) for the equalizer.
  Stream<int?> get audioSessionIdChanges => _sessionIds.stream;

  void _forward(AudioEngine from, EngineState s) {
    if (!_disposed && from == _active) _states.add(s);
  }

  void _forwardCompletion(AudioEngine from, int? uid) {
    if (!_disposed && from == _active) _completions.add(uid);
  }

  @override
  Future<void> load(EngineSource source, {int positionMs = 0, bool play = false}) async {
    final target = _engineFor(source);
    if (target != _active) {
      final old = _active;
      _active = target;
      await old.stop();
      await old.setNext(null);
      await _syncSettings(target);
      _sessionIds.add(target.audioSessionId);
    }
    await target.load(source, positionMs: positionMs, play: play);
  }

  Future<void> _syncSettings(AudioEngine e) async {
    await e.setVolume(_volume);
    await e.setGainDb(_gainDb);
    await e.setSpeed(_speed, keepPitch: _keepPitch);
    await e.setCrossfade(_crossfade);
  }

  @override
  Future<void> setNext(EngineSource? source) async {
    if (source == null || _engineFor(source) != _active) {
      await _active.setNext(null);
      return;
    }
    await _active.setNext(source);
  }

  @override
  Future<void> play() => _active.play();

  @override
  Future<void> pause() => _active.pause();

  @override
  Future<void> stop() => _active.stop();

  @override
  Future<void> seek(int positionMs) => _active.seek(positionMs);

  @override
  Future<void> setSpeed(double speed, {required bool keepPitch}) async {
    _speed = speed;
    _keepPitch = keepPitch;
    await primary.setSpeed(speed, keepPitch: keepPitch);
    await fallback.setSpeed(speed, keepPitch: keepPitch);
  }

  @override
  Future<void> setVolume(double volume) async {
    _volume = volume;
    await primary.setVolume(volume);
    await fallback.setVolume(volume);
  }

  @override
  Future<void> setGainDb(double db) async {
    _gainDb = db;
    await primary.setGainDb(db);
    await fallback.setGainDb(db);
  }

  @override
  Future<void> setCrossfade(Duration duration) async {
    _crossfade = duration;
    await primary.setCrossfade(duration);
    await fallback.setCrossfade(duration);
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    for (final s in _subs) {
      await s.cancel();
    }
    await primary.dispose();
    await fallback.dispose();
    await _states.close();
    await _completions.close();
    await _sessionIds.close();
  }
}
