import 'dart:async';

import 'package:audio_session/audio_session.dart'
    show AndroidAudioAttributes, AndroidAudioContentType, AndroidAudioUsage;
import 'package:just_audio/just_audio.dart';

import '../audio_engine.dart';
import 'engine_math.dart';

/// Creates a periodic timer (injectable so tests can drive ticks by hand).
typedef PeriodicTimerFactory = Timer Function(Duration period, void Function(Timer timer) callback);

/// Creates the underlying players (injectable for tests).
typedef AudioPlayerFactory = AudioPlayer Function();

/// A just_audio player that never touches audio focus or the audio session: oxwald_platform owns focus (§5.3).
AudioPlayer createOxwaldAudioPlayer() =>
    AudioPlayer(handleInterruptions: false, androidApplyAudioAttributes: true, handleAudioSessionActivation: false);

/// Builds the just_audio source for [s]: a plain file, or a [ClippingAudioSource] for an M4B chapter.
AudioSource audioSourceFor(EngineSource s) {
  final uri = s.path.contains('://') ? Uri.parse(s.path) : Uri.file(s.path);
  final child = ProgressiveAudioSource(uri, tag: s.uid);
  if (s.startMs <= 0 && s.endMs == null) return child;
  return ClippingAudioSource(
    child: child,
    start: Duration(milliseconds: s.startMs),
    end: s.endMs == null ? null : Duration(milliseconds: s.endMs!),
    tag: s.uid,
  );
}

/// Expected playable length of [s] (clip length for chapters).
int playableDurationMs(EngineSource s) {
  final end = s.endMs ?? s.durationMs;
  final d = end - s.startMs;
  return d < 0 ? 0 : d;
}

/// One just_audio player plus the mirror of its playlist.
class _Deck {
  _Deck(this.player);

  final AudioPlayer player;

  /// Mirror of the player's playlist (gapless: `[current, next?]`).
  final List<EngineSource> sources = [];
  final List<StreamSubscription<Object?>> subs = [];

  /// Fade multiplier of this deck (crossfade).
  double fade = 1.0;

  EngineSource? get current => sources.isEmpty ? null : sources.first;
}

class _Fade {
  _Fade(this.from, this.to, this.total);

  final _Deck from;
  final _Deck to;
  final Duration total;
  Duration elapsed = Duration.zero;
}

/// [AudioEngine] on top of just_audio (ExoPlayer on Android).
///
/// * Crossfade 0: gapless — the active player's playlist is `[current, next]`; on auto-advance the finished item is
///   dropped and [completions] reports the new uid.
/// * Crossfade > 0: the next source is preloaded into a second player; near the end it fades in (equal-power) while
///   the current one fades out.
/// * Output volume = volume × ReplayGain × fade, clamped to 0..1.
///
/// [states] emits on every change and every [tick] while playing.
class JustAudioEngine implements AudioEngine {
  JustAudioEngine({
    AudioPlayerFactory playerFactory = createOxwaldAudioPlayer,
    PeriodicTimerFactory? timerFactory,
    this.tick = const Duration(milliseconds: 250),
    this.fadeStep = const Duration(milliseconds: 50),
  }) : _playerFactory = playerFactory,
       _timerFactory = timerFactory ?? Timer.periodic {
    _active = _createDeck();
  }

  final AudioPlayerFactory _playerFactory;
  final PeriodicTimerFactory _timerFactory;

  /// Position/state reporting and crossfade-check interval while playing.
  final Duration tick;

  /// Volume ramp step of a crossfade.
  final Duration fadeStep;

  late _Deck _active;
  _Deck? _standby;
  EngineSource? _next;
  _Fade? _fade;
  Timer? _tickTimer;
  Timer? _fadeTimer;

  Duration _crossfade = Duration.zero;
  double _volume = 1.0;
  double _gainDb = 0;
  double _speed = 1.0;
  bool _keepPitch = true;

  bool _loading = false;
  bool _completedReported = false;
  bool _removing = false;
  String? _error;
  bool _disposed = false;

  final _states = StreamController<EngineState>.broadcast();
  final _completions = StreamController<int?>.broadcast();
  final _sessionIds = StreamController<int?>.broadcast();
  int? _lastSessionId;

  bool get _crossfadeMode => _crossfade > Duration.zero;

  /// Current crossfade setting (clamped to 0–12 s).
  Duration get crossfade => _crossfade;

  /// True while two sources are audible (crossfade in progress).
  bool get isCrossfading => _fade != null;

  @override
  Stream<EngineState> get states => _states.stream;

  @override
  Stream<int?> get completions => _completions.stream;

  @override
  int? get audioSessionId => _active.player.androidAudioSessionId;

  /// Fires when [audioSessionId] changes (new native player, crossfade deck swap) so the equalizer can re-attach.
  Stream<int?> get audioSessionIdChanges => _sessionIds.stream;

  @override
  EngineState get state {
    final p = _active.player;
    final cur = _active.current;
    return EngineState(
      uid: cur?.uid,
      status: _status(p.processingState),
      playing: p.playing,
      positionMs: p.position.inMilliseconds,
      durationMs: p.duration?.inMilliseconds ?? (cur == null ? 0 : playableDurationMs(cur)),
      error: _error,
    );
  }

  EngineStatus _status(ProcessingState ps) {
    if (_error != null) return EngineStatus.error;
    if (_loading) return EngineStatus.loading;
    return switch (ps) {
      ProcessingState.idle => EngineStatus.idle,
      ProcessingState.loading => EngineStatus.loading,
      ProcessingState.buffering => EngineStatus.buffering,
      ProcessingState.ready => EngineStatus.ready,
      ProcessingState.completed => EngineStatus.completed,
    };
  }

  // ------------------------------------------------------------------ decks

  _Deck _createDeck() {
    final deck = _Deck(_playerFactory());
    final p = deck.player;
    deck.subs
      ..add(p.playbackEventStream.listen((e) => _onEvent(deck, e)))
      ..add(p.playingStream.listen((_) => _onPlaying(deck)))
      ..add(p.errorStream.listen((e) => _onError(deck, e)));
    unawaited(_configure(deck));
    return deck;
  }

  Future<void> _configure(_Deck deck) async {
    final p = deck.player;
    await p.setAndroidAudioAttributes(
      AndroidAudioAttributes(contentType: AndroidAudioContentType.music, usage: AndroidAudioUsage.media),
    );
    await _applySpeed(deck);
    await _applyVolume(deck);
  }

  _Deck _ensureStandby() => _standby ??= _createDeck();

  Future<void> _applyVolume(_Deck deck) =>
      deck.player.setVolume(EngineMath.outputVolume(volume: _volume, gainDb: _gainDb, fade: deck.fade));

  Future<void> _applySpeed(_Deck deck) async {
    await deck.player.setSpeed(_speed);
    await deck.player.setPitch(EngineMath.pitchFor(_speed, keepPitch: _keepPitch));
  }

  Iterable<_Deck> get _decks => [_active, ?_standby];

  // ----------------------------------------------------------------- events

  void _onEvent(_Deck deck, PlaybackEvent e) {
    if (_disposed || deck != _active) return;
    final index = e.currentIndex;
    if (!_crossfadeMode && !_removing && index != null && index > 0 && index < deck.sources.length) {
      _advanceGapless(deck, index);
      return;
    }
    if (e.processingState == ProcessingState.completed && !_loading) _onCompleted(deck);
    _emit();
  }

  void _advanceGapless(_Deck deck, int index) {
    final src = deck.sources[index];
    deck.sources.removeRange(0, index);
    if (_next?.uid == src.uid) _next = null;
    _completedReported = false;
    _removing = true;
    unawaited(deck.player.removeAudioSourceRange(0, index).whenComplete(() => _removing = false));
    _completions.add(src.uid);
    _emit();
  }

  void _onCompleted(_Deck deck) {
    final standby = _standby;
    if (_crossfadeMode && _next != null && standby != null && standby.current?.uid == _next!.uid) {
      // Ended before the fade started (short source, seek to the end): switch at once, outside the event dispatch.
      final next = _next;
      scheduleMicrotask(() {
        if (!_disposed && deck == _active && _next == next && _fade == null) _beginCrossfade(Duration.zero);
      });
      return;
    }
    if (_completedReported) return;
    _completedReported = true;
    _stopTicker();
    _completions.add(null);
  }

  void _onPlaying(_Deck deck) {
    if (_disposed || deck != _active) return;
    if (deck.player.playing) {
      _tickTimer ??= _timerFactory(tick, (_) => _onTick());
    } else {
      _stopTicker();
    }
    _emit();
  }

  void _onError(_Deck deck, Object e) {
    if (_disposed || deck != _active || e is PlayerInterruptedException) return;
    _error = e is PlayerException ? (e.message ?? 'error ${e.code}') : e.toString();
    _emit();
  }

  void _stopTicker() {
    _tickTimer?.cancel();
    _tickTimer = null;
  }

  void _onTick() {
    if (_disposed) return;
    _maybeStartCrossfade();
    _emit();
  }

  void _emit() {
    if (_disposed) return;
    _states.add(state);
    final id = audioSessionId;
    if (id != _lastSessionId) {
      _lastSessionId = id;
      _sessionIds.add(id);
    }
  }

  // -------------------------------------------------------------- crossfade

  void _maybeStartCrossfade() {
    final next = _next;
    final standby = _standby;
    if (!_crossfadeMode || _fade != null || next == null || standby?.current?.uid != next.uid) return;
    final s = state;
    final d = EngineMath.effectiveCrossfade(
      _crossfade,
      currentDurationMs: s.durationMs,
      nextDurationMs: playableDurationMs(next),
    );
    if (EngineMath.shouldStartCrossfade(
      positionMs: s.positionMs,
      durationMs: s.durationMs,
      crossfade: d,
      speed: _speed,
    )) {
      _beginCrossfade(d);
    }
  }

  /// Swaps decks and fades [duration] (zero = instant switch, e.g. the current source ended early).
  void _beginCrossfade(Duration duration) {
    final from = _active;
    final to = _standby!;
    _active = to;
    _standby = from;
    _next = null;
    _completedReported = false;
    _stopTicker();
    final fade = _fade = _Fade(from, to, duration);
    to.fade = duration > Duration.zero ? 0.0 : 1.0;
    unawaited(_applyVolume(to));
    unawaited(to.player.play());
    _completions.add(to.current?.uid);
    if (duration <= Duration.zero) {
      _finishFade();
    } else {
      _fadeTimer = _timerFactory(fadeStep, (_) => _onFadeStep(fade));
    }
    _emit();
  }

  void _onFadeStep(_Fade fade) {
    if (_disposed || _fade != fade) return;
    fade.elapsed += fadeStep;
    final t = EngineMath.fadeProgress(fade.elapsed, fade.total);
    fade.to.fade = EngineMath.fadeIn(t);
    fade.from.fade = EngineMath.fadeOut(t);
    unawaited(_applyVolume(fade.to));
    unawaited(_applyVolume(fade.from));
    if (t >= 1.0) _finishFade();
  }

  /// Ends a running crossfade immediately: the outgoing deck stops, the incoming plays at full volume.
  void _finishFade() {
    final fade = _fade;
    if (fade == null) return;
    _fade = null;
    _fadeTimer?.cancel();
    _fadeTimer = null;
    final from = fade.from;
    from.sources.clear();
    from.fade = 1.0;
    unawaited(from.player.stop().then((_) => _applyVolume(from)));
    fade.to.fade = 1.0;
    unawaited(_applyVolume(fade.to));
  }

  // ---------------------------------------------------------- AudioEngine

  @override
  Future<void> load(EngineSource source, {int positionMs = 0, bool play = false}) async {
    _finishFade();
    _next = null;
    await _clearStandby();
    _error = null;
    _completedReported = false;
    _loading = true;
    final deck = _active;
    deck.sources
      ..clear()
      ..add(source);
    _emit();
    try {
      await deck.player.setAudioSources([audioSourceFor(source)], initialPosition: Duration(milliseconds: positionMs));
    } on PlayerInterruptedException {
      return;
    } catch (e) {
      if (deck == _active) _onError(deck, e);
      return;
    } finally {
      if (deck.current == source) _loading = false;
    }
    if (play) unawaited(deck.player.play());
    _emit();
  }

  Future<void> _clearStandby() async {
    final standby = _standby;
    if (standby == null || standby.sources.isEmpty) return;
    standby.sources.clear();
    await standby.player.stop();
  }

  @override
  Future<void> setNext(EngineSource? source) async {
    _next = source;
    final deck = _active;
    // Drop any gapless successor from the active playlist.
    if (deck.sources.length > 1) {
      final n = deck.sources.length;
      deck.sources.removeRange(1, n);
      await deck.player.removeAudioSourceRange(1, n);
    }
    if (source == null) {
      await _clearStandby();
      return;
    }
    if (!_crossfadeMode) {
      await _clearStandby();
      if (deck.current == null) return;
      deck.sources.add(source);
      await deck.player.addAudioSource(audioSourceFor(source));
      return;
    }
    final standby = _ensureStandby();
    standby.sources
      ..clear()
      ..add(source);
    standby.fade = 0.0;
    await _applyVolume(standby);
    try {
      await standby.player.setAudioSources([audioSourceFor(source)]);
    } on PlayerInterruptedException {
      return;
    } catch (_) {
      // Preload failed: fall back to a plain stop at the end of the current source.
      if (_standby == standby && standby.current == source) standby.sources.clear();
    }
  }

  @override
  Future<void> play() async {
    _completedReported = false;
    unawaited(_active.player.play());
  }

  @override
  Future<void> pause() async {
    _finishFade();
    await _active.player.pause();
  }

  @override
  Future<void> stop() async {
    _finishFade();
    _stopTicker();
    await _active.player.stop();
    _emit();
  }

  @override
  Future<void> seek(int positionMs) async {
    _finishFade();
    _completedReported = false;
    await _active.player.seek(Duration(milliseconds: positionMs < 0 ? 0 : positionMs));
    _emit();
  }

  @override
  Future<void> setSpeed(double speed, {required bool keepPitch}) async {
    _speed = speed;
    _keepPitch = keepPitch;
    for (final d in _decks) {
      await _applySpeed(d);
    }
  }

  @override
  Future<void> setVolume(double volume) async {
    _volume = volume.clamp(0.0, 1.0).toDouble();
    for (final d in _decks) {
      await _applyVolume(d);
    }
  }

  @override
  Future<void> setGainDb(double db) async {
    _gainDb = db;
    for (final d in _decks) {
      await _applyVolume(d);
    }
  }

  @override
  Future<void> setCrossfade(Duration duration) async {
    final wasCrossfade = _crossfadeMode;
    _crossfade = EngineMath.clampCrossfade(duration);
    if (wasCrossfade != _crossfadeMode && _next != null) await setNext(_next);
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _stopTicker();
    _fadeTimer?.cancel();
    for (final d in _decks) {
      for (final s in d.subs) {
        await s.cancel();
      }
      await d.player.dispose();
    }
    await _states.close();
    await _completions.close();
    await _sessionIds.close();
  }
}
