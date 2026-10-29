import 'dart:async';

import 'package:media_kit/media_kit.dart' as mk;

import '../audio_engine.dart';
import 'engine_math.dart';
import 'just_audio_engine.dart' show playableDurationMs;

/// The slice of a libmpv player [MediaKitEngine] needs (a seam for tests; [MediaKitPlayerAdapter] is the real one).
abstract interface class MpvPlayer {
  Stream<bool> get playing;
  Stream<bool> get completed;
  Stream<bool> get buffering;
  Stream<Duration> get position;
  Stream<Duration> get duration;
  Stream<String> get errors;

  /// Opens [path] (file path or URI), optionally clipped to [start]..[end] of the file, paused.
  Future<void> open(String path, {Duration? start, Duration? end});
  Future<void> play();
  Future<void> pause();
  Future<void> stop();
  Future<void> seek(Duration position);
  Future<void> setRate(double rate);
  Future<void> setPitch(double pitch);

  /// 0..100 (mpv scale).
  Future<void> setVolume(double volume);
  Future<void> dispose();
}

// coverage:ignore-start
/// [MpvPlayer] over media_kit's [mk.Player] (libmpv).
class MediaKitPlayerAdapter implements MpvPlayer {
  MediaKitPlayerAdapter()
    // `pitch: true` enables setPitch, so "speed without keeping pitch" (tape style) is possible.
    : _player = mk.Player(configuration: const mk.PlayerConfiguration(pitch: true, title: 'Oxwald'));

  final mk.Player _player;

  @override
  Stream<bool> get playing => _player.stream.playing;
  @override
  Stream<bool> get completed => _player.stream.completed;
  @override
  Stream<bool> get buffering => _player.stream.buffering;
  @override
  Stream<Duration> get position => _player.stream.position;
  @override
  Stream<Duration> get duration => _player.stream.duration;
  @override
  Stream<String> get errors => _player.stream.error;

  @override
  Future<void> open(String path, {Duration? start, Duration? end}) =>
      _player.open(mk.Media(path, start: start, end: end), play: false);
  @override
  Future<void> play() => _player.play();
  @override
  Future<void> pause() => _player.pause();
  @override
  Future<void> stop() => _player.stop();
  @override
  Future<void> seek(Duration position) => _player.seek(position);
  @override
  Future<void> setRate(double rate) => _player.setRate(rate);
  @override
  Future<void> setPitch(double pitch) => _player.setPitch(pitch);
  @override
  Future<void> setVolume(double volume) => _player.setVolume(volume);
  @override
  Future<void> dispose() => _player.dispose();
}

// coverage:ignore-end

/// [AudioEngine] on top of media_kit (libmpv/FFmpeg) for the rare formats ExoPlayer cannot open
/// (APE, WavPack, WMA, TTA, AIFF, DSD, Musepack — see AudioFormats.mediaKitExtensions).
///
/// Limitations, by design:
/// * No gapless: [setNext] is ignored, so a finished source is reported as [completions] `null` and the
///   PlaybackService loads the next one (a short gap between tracks of these formats is acceptable).
/// * No crossfade ([setCrossfade] is ignored).
/// * [audioSessionId] is always null — libmpv owns its AudioTrack/OpenSL output, so the system equalizer cannot attach.
/// * No audio focus handling: libmpv's Android outputs never request focus; oxwald_platform owns focus.
/// * Output volume = volume × ReplayGain, clamped to 0..1 (mpv scale 0..100).
class MediaKitEngine implements AudioEngine {
  MediaKitEngine({MpvPlayer Function()? playerFactory}) : _playerFactory = playerFactory ?? MediaKitPlayerAdapter.new;

  final MpvPlayer Function() _playerFactory;
  MpvPlayer? _created;

  /// The libmpv player, created on first use so apps that never play a rare format pay nothing for it.
  MpvPlayer get _player => _created ?? _create();

  MpvPlayer _create() {
    final player = _created = _playerFactory();
    _subs.addAll([
      player.playing.listen((v) {
        _playing = v;
        _emit();
      }),
      player.position.listen((v) {
        _positionMs = v.inMilliseconds;
        _emit();
      }),
      player.duration.listen((v) {
        _fileDurationMs = v.inMilliseconds;
        _emit();
      }),
      player.buffering.listen((v) {
        _buffering = v;
        _emit();
      }),
      player.completed.listen(_onCompleted),
      player.errors.listen((e) {
        if (_loading || _current == null) return;
        _error = e;
        _emit();
      }),
    ]);
    return player;
  }

  final List<StreamSubscription<Object?>> _subs = [];
  final _states = StreamController<EngineState>.broadcast();
  final _completions = StreamController<int?>.broadcast();

  EngineSource? _current;
  bool _playing = false;
  bool _buffering = false;
  bool _loading = false;
  bool _completed = false;
  bool _disposed = false;
  String? _error;
  int _positionMs = 0;
  int _fileDurationMs = 0;
  double _volume = 1.0;
  double _gainDb = 0;
  double _speed = 1.0;
  bool _keepPitch = true;

  @override
  Stream<EngineState> get states => _states.stream;

  @override
  Stream<int?> get completions => _completions.stream;

  @override
  int? get audioSessionId => null;

  @override
  EngineState get state {
    final cur = _current;
    final EngineStatus status;
    if (_error != null) {
      status = EngineStatus.error;
    } else if (cur == null) {
      status = EngineStatus.idle;
    } else if (_loading) {
      status = EngineStatus.loading;
    } else if (_completed) {
      status = EngineStatus.completed;
    } else if (_buffering) {
      status = EngineStatus.buffering;
    } else {
      status = EngineStatus.ready;
    }
    return EngineState(
      uid: cur?.uid,
      status: status,
      playing: _playing && !_completed,
      positionMs: cur == null ? 0 : (_positionMs - cur.startMs).clamp(0, 1 << 40),
      durationMs: cur == null ? 0 : _durationMs(cur),
      error: _error,
    );
  }

  int _durationMs(EngineSource s) {
    if (s.startMs <= 0 && s.endMs == null && _fileDurationMs > 0) return _fileDurationMs;
    return playableDurationMs(s);
  }

  void _emit() {
    if (!_disposed) _states.add(state);
  }

  void _onCompleted(bool done) {
    if (!done || _loading || _current == null || _completed) return;
    _completed = true;
    _completions.add(null);
    _emit();
  }

  Future<void> _applySpeed() async {
    await _player.setRate(_speed);
    await _player.setPitch(EngineMath.pitchFor(_speed, keepPitch: _keepPitch));
  }

  Future<void> _applyVolume() => _player.setVolume(EngineMath.outputVolume(volume: _volume, gainDb: _gainDb) * 100);

  @override
  Future<void> load(EngineSource source, {int positionMs = 0, bool play = false}) async {
    _current = source;
    _error = null;
    _completed = false;
    _loading = true;
    _positionMs = source.startMs;
    _fileDurationMs = 0;
    _emit();
    try {
      await _player.open(
        source.path,
        start: source.startMs > 0 ? Duration(milliseconds: source.startMs) : null,
        end: source.endMs == null ? null : Duration(milliseconds: source.endMs!),
      );
      if (_current != source) return;
      await _applyVolume();
      await _applySpeed();
      if (positionMs > 0) await _player.seek(Duration(milliseconds: source.startMs + positionMs));
      _positionMs = source.startMs + positionMs;
    } catch (e) {
      if (_current == source) _error = e.toString();
      return;
    } finally {
      if (_current == source) {
        _loading = false;
        _emit();
      }
    }
    if (play) await _player.play();
  }

  /// Ignored: no gapless across mpv loads (see class docs).
  @override
  Future<void> setNext(EngineSource? source) async {}

  @override
  Future<void> play() async {
    if (_current == null) return;
    _completed = false;
    await _player.play();
  }

  @override
  Future<void> pause() async {
    if (_current != null) await _player.pause();
  }

  @override
  Future<void> stop() async {
    await _created?.stop();
    _current = null;
    _completed = false;
    _playing = false;
    _positionMs = 0;
    _emit();
  }

  @override
  Future<void> seek(int positionMs) async {
    final cur = _current;
    if (cur == null) return;
    _completed = false;
    final target = (positionMs < 0 ? 0 : positionMs) + cur.startMs;
    _positionMs = target;
    await _player.seek(Duration(milliseconds: target));
    _emit();
  }

  @override
  Future<void> setSpeed(double speed, {required bool keepPitch}) async {
    _speed = speed;
    _keepPitch = keepPitch;
    if (_created == null) return;
    await _applySpeed();
  }

  @override
  Future<void> setVolume(double volume) async {
    _volume = volume.clamp(0.0, 1.0).toDouble();
    if (_created != null) await _applyVolume();
  }

  @override
  Future<void> setGainDb(double db) async {
    _gainDb = db;
    if (_created != null) await _applyVolume();
  }

  /// Ignored: no crossfade on this backend.
  @override
  Future<void> setCrossfade(Duration duration) async {}

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    for (final s in _subs) {
      await s.cancel();
    }
    await _created?.dispose();
    await _states.close();
    await _completions.close();
  }
}
