import 'dart:async';
import 'dart:math';

import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:oxwald_platform/oxwald_platform.dart';
import 'package:oxwald_player/oxwald_player.dart';

import '../../domain/playback.dart';
import '../audio_engine.dart';
import 'playback_ports.dart';

export 'playback_ports.dart';

/// Orchestrates playback: [QueueController] ↔ [AudioEngine] (gapless preload), play tracking,
/// speeds, sleep timer, audio focus, queue persistence and the recommendation hook.
///
/// All commands and engine/focus events are serialized, so the engine and the queue never
/// diverge. Position ticks come from the engine's [AudioEngine.states] and from an internal
/// ticker while playing; UI snapshots for position-only changes are throttled to
/// [positionInterval] (~4 Hz).
class PlaybackService implements PlaybackFacade {
  PlaybackService({
    required AudioEngine engine,
    required OxwaldDatabase db,
    required AudioFocusPlatform focus,
    Clock clock = const SystemClock(),
    Random? random,
    SleepTimerController? sleepTimer,
    PlayEventSink? playEvents,
    SpeedStore? speedStore,
    QueuePersistence? persistence,
    QueueAutosaver? autosaver,
    BookIdResolver? bookIdOf,
    ListeningContextSource? listeningContext,
    RecommendationSource? recommendations,
    String Function()? playIdGenerator,
    PeriodicTimerFactory? ticker,
    this.positionInterval = const Duration(milliseconds: 250),
    this.restartThresholdMs = 3000,
    this.contextTimeout = const Duration(seconds: 10),
  }) : _engine = engine,
       _db = db,
       _focus = focus,
       _clock = clock,
       _ownsSleepTimer = sleepTimer == null,
       _sleep = sleepTimer ?? SleepTimerController(clock: clock),
       _sink = playEvents ?? DbPlayEventSink(db),
       _speedCtl = SpeedController(speedStore ?? DbSpeedStore(db)),
       _contextSource = listeningContext,
       _recommend = recommendations,
       _ticker = ticker ?? Timer.periodic {
    _persistence = persistence ?? QueuePersistence(db);
    _autosaver = autosaver ?? QueueAutosaver(_persistence);
    _bookIdOf = bookIdOf ?? _bookByFolder;
    _queue = QueueController(random: random, onNeedMore: _onNeedMore);
    _tracker = PlayTracker(sink: _ContextSink(this), clock: clock, idGenerator: playIdGenerator);
    _queue.listen(_onQueueChanged);
    _autosaver.attach(_queue.changes);
    _subs.addAll([
      _engine.states.listen(_onEngineState),
      _engine.completions.listen((uid) => _spawn(() => _onCompleted(uid))),
      _focus.events.listen((e) => _spawn(() => _onFocus(e))),
      _sleep.commands.listen(_onSleepCommand),
      _sleep.states.listen((_) => _onSleepState()),
    ]);
    _snapshot = _build();
  }

  final AudioEngine _engine;
  final OxwaldDatabase _db;
  final AudioFocusPlatform _focus;
  final Clock _clock;
  final bool _ownsSleepTimer;
  final SleepTimerController _sleep;
  final PlayEventSink _sink;
  final SpeedController _speedCtl;
  final ListeningContextSource? _contextSource;
  final RecommendationSource? _recommend;
  final PeriodicTimerFactory _ticker;
  late final QueuePersistence _persistence;
  late final QueueAutosaver _autosaver;
  late final BookIdResolver _bookIdOf;
  late final QueueController _queue;
  late final PlayTracker _tracker;

  /// Throttle period of position-only snapshots and period of the position ticker.
  final Duration positionInterval;

  /// [previous] restarts the current track when the position is beyond this.
  final int restartThresholdMs;

  /// How long a finished play waits for its listening context before it is stored without one.
  final Duration contextTimeout;

  final _subs = <StreamSubscription<Object?>>[];
  final _snapshots = StreamController<PlaybackSnapshot>.broadcast();
  final _errors = StreamController<PlaybackError>.broadcast();
  final _tracks = <int, Track>{};
  final _bookIds = <int, int?>{};
  final _reported = <int>{};
  Future<void> _chain = Future.value();

  late PlaybackSnapshot _snapshot;
  Track? _current;
  int? _loadedUid;
  bool _engineLoaded = false;
  bool _playing = false;
  bool _buffering = false;
  int _positionMs = 0;
  int _durationMs = 0;
  double _speed = PlaybackSpeed.normal;
  bool _keepPitch = true;
  SpeedTarget _target = const SpeedTarget.music();
  Rating _rating = Rating.none;
  PlaySource _playSource = PlaySource.library;
  double _duck = 1.0;
  double _sleepVolume = 1.0;
  bool _pausedByFocus = false;
  bool _resumeWhenMore = false;
  bool _preloadValid = false;
  int? _preloadedUid;
  bool _syncScheduled = false;
  int _failures = 0;
  int _lastPositionEmit = -1 << 62;
  Timer? _tick;
  Future<ListeningContext?>? _playContext;
  bool _disposed = false;

  // ---------------------------------------------------------------- reading

  @override
  Stream<PlaybackSnapshot> get snapshots => _snapshots.stream;

  @override
  PlaybackSnapshot get snapshot => _snapshot;

  /// Playback failures, each unplayable track reported once per session.
  Stream<PlaybackError> get errors => _errors.stream;

  @override
  QueueController get queue => _queue;

  @override
  SleepTimerController get sleepTimer => _sleep;

  /// Completes when every command and event queued so far has been handled.
  Future<void> whenIdle() => _serial(() async {});

  // --------------------------------------------------------------- commands

  @override
  Future<void> playTracks(
    List<int> trackIds, {
    int startIndex = 0,
    PlaySource source = PlaySource.library,
    String? label,
  }) => _serial(() async {
    final found = {for (final t in await _db.tracksDao.byIds(trackIds)) t.id: t};
    final list = <QueueTrack>[];
    var start = 0;
    for (var i = 0; i < trackIds.length; i++) {
      if (i == startIndex) start = list.length;
      final t = found[trackIds[i]];
      if (t == null) continue;
      _tracks[t.id] = t;
      list.add(QueueTrack(t.id, artistKey: _artistKey(t)));
    }
    _endPlay(EndReason.selectedOther);
    _failures = 0;
    _playSource = source;
    _queue.setQueue(list, startIndex: start.clamp(0, list.isEmpty ? 0 : list.length - 1), sourceLabel: label);
    final cur = _queue.state.current;
    _queue.setSeeds([?cur?.trackId]);
    await _loadCurrentOrSkip(play: true);
  });

  @override
  Future<void> playNext(List<int> trackIds) => _serial(() async {
    _queue.playNext(await _queueTracks(trackIds));
    await _settleQueue();
  });

  @override
  Future<void> addToEnd(List<int> trackIds) => _serial(() async {
    _queue.addToEnd(await _queueTracks(trackIds));
    await _settleQueue();
  });

  @override
  Future<void> playPause() => _serial(() async {
    if (_playing) {
      _pausedByFocus = false;
      await _pause();
      return;
    }
    final s = _queue.state;
    if (s.status == QueueStatus.ended && s.active.isNotEmpty) {
      _failures = 0;
      _queue.jumpTo(s.active.first.uid);
      await _loadCurrentOrSkip(play: true);
    } else if (s.status == QueueStatus.awaitingMore) {
      _resumeWhenMore = true;
    } else {
      await _startPlayback();
    }
  });

  @override
  Future<void> next() => _serial(_next);

  @override
  Future<void> previous() => _serial(() async {
    final pos = _enginePosition();
    if (pos > restartThresholdMs || !_queue.previous()) {
      await _seek(0);
      return;
    }
    _endPlay(EndReason.prev, positionMs: pos);
    _failures = 0;
    await _loadCurrentOrSkip(play: _playing);
  });

  @override
  Future<void> seekTo(int positionMs) => _serial(() => _seek(positionMs));

  @override
  Future<void> jumpTo(int queueUid) => _serial(() async {
    final pos = _enginePosition();
    if (!_queue.jumpTo(queueUid)) return;
    _endPlay(EndReason.selectedOther, positionMs: pos);
    _failures = 0;
    await _loadCurrentOrSkip(play: true);
  });

  @override
  Future<void> setRepeat(RepeatMode mode) => _serial(() async {
    _queue.setRepeat(mode);
    await _settleQueue();
  });

  @override
  Future<void> setOrder(QueueOrder order) => _serial(() async {
    _queue.setOrder(order);
    await _settleQueue();
  });

  @override
  Future<void> reshuffle() => _serial(() async {
    _queue.reshuffle();
    await _settleQueue();
  });

  @override
  Future<void> setSourceMode(QueueSourceMode mode) => _serial(() async {
    _queue.setSourceMode(mode);
    await _settleQueue();
  });

  @override
  Future<void> setSpeed(double speed) => _serial(() async {
    _speed = await _speedCtl.setSpeed(_target, speed);
    await _engine.setSpeed(_speed, keepPitch: _keepPitch);
    _tracker.speedChanged(_speed);
    _emit();
  });

  @override
  Future<void> setKeepPitch(bool keep) => _serial(() async {
    await _speedCtl.setKeepPitch(keep);
    _keepPitch = keep;
    await _engine.setSpeed(_speed, keepPitch: keep);
    _emit();
  });

  /// Rates the current track (§9.1); a dislike while playing skips to the next track.
  @override
  Future<void> rateCurrent(Rating rating) => _serial(() async {
    final track = _current;
    if (track == null) return;
    await _db.statsDao.setRating(track.id, rating);
    _rating = rating;
    _emit();
    if (rating == Rating.dislike && _playing) await _next();
  });

  /// Loads the saved queue and position (paused). Call once at startup.
  Future<void> restore() => _serial(() async {
    final saved = await _persistence.load();
    if (saved == null) return;
    _autosaver.position(saved.positionMs);
    _queue.restore(saved.state);
    await _loadCurrentOrSkip(play: false, positionMs: saved.positionMs);
  });

  /// Writes the pending queue state and position now (app going to background).
  Future<void> flush() => _autosaver.flush();

  /// Closes the current play ([EndReason.stopped]), saves the queue and releases resources.
  /// The engine itself is owned by the caller.
  Future<void> dispose() async {
    if (_disposed) return;
    await whenIdle();
    _disposed = true;
    _stopTicker();
    for (final s in _subs) {
      await s.cancel();
    }
    await _tracker.flushOnShutdown(positionMs: _enginePosition());
    await _autosaver.dispose();
    if (_ownsSleepTimer) await _sleep.dispose();
    await _speedCtl.dispose();
    await _queue.dispose();
    await _snapshots.close();
    await _errors.close();
  }

  // --------------------------------------------------------------- internals

  Future<T> _serial<T>(Future<T> Function() op) {
    final done = Completer<T>();
    _chain = _chain.then((_) async {
      try {
        done.complete(await op());
      } catch (e, s) {
        done.completeError(e, s);
      }
    });
    return done.future;
  }

  /// Runs an event-driven [op] serialized; failures go to [errors].
  void _spawn(Future<void> Function() op) {
    if (_disposed) return;
    _serial(op).catchError((Object e) => _report(e.toString()));
  }

  Future<void> _next() async {
    final pos = _enginePosition();
    final wasPlaying = _playing;
    _endPlay(EndReason.next, positionMs: pos);
    _failures = 0;
    await _afterAdvance(_queue.next(), play: wasPlaying);
  }

  /// Follows an explicit advance of the queue.
  Future<void> _afterAdvance(AdvanceOutcome outcome, {required bool play}) async {
    switch (outcome) {
      case AdvanceOutcome.advanced || AdvanceOutcome.repeatedOne || AdvanceOutcome.restarted:
        await _loadCurrentOrSkip(play: play);
      case AdvanceOutcome.awaitingMore:
        _resumeWhenMore = play;
        await _endOfQueue();
      case AdvanceOutcome.ended:
        await _endOfQueue();
      case AdvanceOutcome.empty:
        break;
    }
  }

  /// Loads the current queue item; unplayable items are skipped (never more than one pass).
  Future<void> _loadCurrentOrSkip({required bool play, int positionMs = 0}) async {
    var pos = positionMs;
    while (true) {
      final item = _queue.state.current;
      if (item == null) {
        _current = null;
        _loadedUid = null;
        await _stopEngine();
        return;
      }
      if (await _loadItem(item, play: play, positionMs: pos)) {
        await _syncPreload();
        _emit();
        return;
      }
      pos = 0;
      if (++_failures >= _queue.state.active.length) {
        await _endOfQueue();
        return;
      }
      final outcome = _queue.next();
      if (outcome != AdvanceOutcome.advanced &&
          outcome != AdvanceOutcome.restarted &&
          outcome != AdvanceOutcome.repeatedOne) {
        await _afterAdvance(outcome, play: play);
        return;
      }
    }
  }

  /// Loads [item] into the engine. False when the track cannot be played.
  Future<bool> _loadItem(QueueItem item, {required bool play, int positionMs = 0}) async {
    _stopTicker();
    _engineLoaded = false;
    _preloadValid = false;
    _preloadedUid = null;
    final track = await _track(item.trackId);
    _loadedUid = item.uid;
    if (track == null) {
      _report('Track ${item.trackId} not found', trackId: item.trackId);
      return false;
    }
    _current = track;
    _durationMs = track.durationMs;
    _positionMs = positionMs;
    if (track.drmProtected) {
      _report('DRM-protected: ${track.path}', trackId: track.id);
      return false;
    }
    await _applySpeedFor(track);
    await _applyVolume();
    try {
      await _engine.load(_sourceOf(item, track), positionMs: positionMs);
    } catch (e) {
      _report('Cannot play ${track.path}: $e', trackId: track.id);
      return false;
    }
    _engineLoaded = true;
    _buffering = false;
    _rating = await _db.statsDao.rating(track.id);
    if (play) {
      await _startPlayback();
    } else if (_playing) {
      _playing = false;
      await _focus.setPlaying(false);
    }
    return true;
  }

  Future<void> _startPlayback({bool requestFocus = true}) async {
    if (!_engineLoaded) {
      if (_queue.state.current != null) await _loadCurrentOrSkip(play: true, positionMs: _positionMs);
      return;
    }
    if (requestFocus && await _focus.request() == AudioFocusRequestResult.delayed) {
      // Focus comes later (e.g. during a call); a resume event follows.
      _pausedByFocus = true;
      _emit();
      return;
    }
    _pausedByFocus = false;
    await _engine.play();
    _playing = true;
    _ensureTracking();
    await _focus.setPlaying(true);
    _startTicker();
    _emit();
  }

  Future<void> _pause() async {
    if (!_playing) return;
    _playing = false;
    _stopTicker();
    _positionMs = _enginePosition();
    _tracker.paused(positionMs: _positionMs);
    await _engine.pause();
    await _focus.setPlaying(false);
    _emit();
    await _autosaver.flush();
  }

  Future<void> _seek(int positionMs) async {
    if (!_engineLoaded) return;
    final to = positionMs.clamp(0, _durationMs > 0 ? _durationMs : positionMs);
    _tracker.seek(to, fromMs: _enginePosition());
    await _engine.seek(to);
    _positionMs = to;
    _autosaver.position(to);
    _sleep.updatePosition(
      Duration(milliseconds: to),
      Duration(milliseconds: _durationMs),
      speed: _speed,
    );
    _emit();
  }

  Future<void> _stopEngine() async {
    _stopTicker();
    _engineLoaded = false;
    _preloadValid = false;
    _preloadedUid = null;
    await _engine.stop();
    if (_playing) {
      _playing = false;
      await _focus.setPlaying(false);
    }
    _emit();
  }

  /// Repeat off (or waiting for recommendations) and nothing left: stop, keep the last item shown.
  Future<void> _endOfQueue() async {
    _positionMs = 0;
    final wasPlaying = _playing;
    await _stopEngine();
    if (wasPlaying && !_resumeWhenMore) await _focus.abandon();
  }

  /// Starts a new play in the tracker when none is open, else resumes it.
  void _ensureTracking() {
    final track = _current;
    if (track == null) return;
    if (_tracker.isTracking) {
      _tracker.resumed(positionMs: _positionMs);
      return;
    }
    final item = _queue.state.current;
    _tracker.trackStarted(
      trackId: track.id,
      durationMs: track.durationMs,
      source: item != null && item.isRecommendation ? PlaySource.recommendations : _playSource,
      speed: _speed,
      positionMs: _positionMs,
    );
    _playContext = _requestContext();
  }

  Future<ListeningContext?>? _requestContext() {
    final source = _contextSource;
    if (source == null) return null;
    try {
      // Re-typed: a `() async => ctx` source yields a Future<ListeningContext>, which `timeout` can't widen.
      return source().then<ListeningContext?>((c) => c);
    } catch (_) {
      return null;
    }
  }

  void _endPlay(EndReason reason, {int? positionMs}) => _tracker.ended(reason, positionMs: positionMs);

  // ---------------------------------------------------------------- events

  Future<void> _onCompleted(int? newUid) async {
    final finished = _current;
    if (_loadedUid == null || finished == null) return;
    _tracker.ended(EndReason.completed, positionMs: finished.durationMs);
    _preloadValid = false;
    _preloadedUid = null;
    // May pause synchronously (SleepPause) before the queue moves on.
    _sleep.trackCompleted();
    final outcome = _queue.onTrackCompleted();
    final item = _queue.state.current;
    switch (outcome) {
      case AdvanceOutcome.ended || AdvanceOutcome.empty:
        await _endOfQueue();
      case AdvanceOutcome.awaitingMore:
        _resumeWhenMore = _playing;
        await _endOfQueue();
      case AdvanceOutcome.advanced || AdvanceOutcome.repeatedOne || AdvanceOutcome.restarted:
        if (newUid != null && newUid == item!.uid) {
          await _adoptGapless(item);
        } else {
          // Nothing was preloaded (or something else): the engine stopped; continue unless paused.
          await _loadCurrentOrSkip(play: _playing);
        }
    }
  }

  /// The engine already plays the preloaded [item].
  Future<void> _adoptGapless(QueueItem item) async {
    final track = await _track(item.trackId);
    if (track == null) {
      await _loadCurrentOrSkip(play: _playing);
      return;
    }
    _loadedUid = item.uid;
    _current = track;
    _durationMs = track.durationMs;
    _positionMs = 0;
    await _applySpeedFor(track);
    _rating = await _db.statsDao.rating(track.id);
    if (_playing) _ensureTracking();
    await _syncPreload();
    _emit();
  }

  void _onEngineState(EngineState s) {
    if (_disposed || s.uid == null || s.uid != _loadedUid || !_engineLoaded) return;
    if (s.status == EngineStatus.error) {
      final uid = s.uid!;
      _spawn(() => _onEngineError(uid, s.error));
      return;
    }
    final buffering = s.status == EngineStatus.buffering || s.status == EngineStatus.loading;
    if (buffering != _buffering) {
      _buffering = buffering;
      _emit();
    }
    _onPosition(s.positionMs);
  }

  Future<void> _onEngineError(int uid, String? error) async {
    if (uid != _loadedUid || !_engineLoaded) return;
    final track = _current;
    _report('Cannot play ${track?.path}: ${error ?? 'error'}', trackId: track?.id);
    final wasPlaying = _playing;
    _endPlay(EndReason.stopped, positionMs: _enginePosition());
    await _stopEngine();
    if (++_failures >= _queue.state.active.length) {
      await _endOfQueue();
      return;
    }
    await _afterAdvance(_queue.next(), play: wasPlaying);
  }

  void _onPosition(int positionMs) {
    _positionMs = positionMs;
    if (_playing) {
      _tracker.position(positionMs);
      if (positionMs > 0) _failures = 0;
    }
    _sleep.updatePosition(
      Duration(milliseconds: positionMs),
      Duration(milliseconds: _durationMs),
      speed: _speed,
    );
    _autosaver.position(positionMs);
    final now = _clock.nowMs();
    if (now - _lastPositionEmit >= positionInterval.inMilliseconds) _emit();
  }

  Future<void> _onFocus(AudioFocusEvent e) async {
    switch (e.type) {
      case AudioFocusEventType.pause:
        if (_playing) {
          await _pause();
          _pausedByFocus = true;
        }
      case AudioFocusEventType.resume:
        if (_pausedByFocus) await _startPlayback(requestFocus: false);
      case AudioFocusEventType.duck:
        _duck = (e.level ?? 0.3).clamp(0.0, 1.0);
        await _applyVolume();
      case AudioFocusEventType.unduck:
        _duck = 1.0;
        await _applyVolume();
      case AudioFocusEventType.noisy:
        _pausedByFocus = false;
        await _pause();
    }
  }

  void _onSleepCommand(SleepTimerCommand c) {
    switch (c) {
      case SleepSetVolume(:final volume):
        _sleepVolume = volume;
        unawaited(_applyVolume());
      case SleepPause(:final reason):
        _pausedByFocus = false;
        _endPlay(reason, positionMs: _enginePosition());
        // _pause flips the flags synchronously, so a completion being handled continues paused.
        unawaited(_pause());
    }
  }

  void _onSleepState() {
    _emit();
    _scheduleSync();
  }

  void _onQueueChanged(QueueState _) {
    _emit();
    _scheduleSync();
  }

  /// After a change made directly on [queue] (UI) or the sleep timer: follow the current item,
  /// refresh the gapless preload.
  void _scheduleSync() {
    if (_syncScheduled || _disposed) return;
    _syncScheduled = true;
    _spawn(() async {
      _syncScheduled = false;
      await _settleQueue();
    });
  }

  Future<void> _settleQueue() async {
    final s = _queue.state;
    final cur = s.current;
    if (s.status == QueueStatus.active && cur != null && cur.uid != _loadedUid) {
      _endPlay(EndReason.selectedOther, positionMs: _enginePosition());
      await _loadCurrentOrSkip(play: _playing);
      return;
    }
    await _syncPreload();
    _emit();
  }

  // ------------------------------------------------------------- recommendations

  void _onNeedMore(int remaining) {
    final source = _recommend;
    if (source == null || _disposed) return;
    unawaited(_fetchMore(source));
  }

  Future<void> _fetchMore(RecommendationSource source) async {
    final s = _queue.state;
    final request = RecommendationRequest(
      seeds: s.seeds.isNotEmpty ? s.seeds : [?s.current?.trackId],
      excludeIds: {for (final i in s.items) i.trackId}.toList(),
    );
    final List<int> ids;
    try {
      ids = await source(request);
    } catch (e) {
      _report('Recommendations failed: $e');
      return;
    }
    if (ids.isEmpty || _disposed) return;
    _spawn(() async {
      if (_queue.state.source != QueueSourceMode.recommendations) return;
      final tracks = await _queueTracks(ids);
      if (tracks.isEmpty) return;
      final awaiting = _queue.state.status == QueueStatus.awaitingMore;
      _queue.appendRecommendations(tracks);
      if (awaiting) {
        final play = _resumeWhenMore;
        _resumeWhenMore = false;
        await _afterAdvance(_queue.next(), play: play);
      } else {
        await _settleQueue();
      }
    });
  }

  // ---------------------------------------------------------------- helpers

  /// Next source for gapless playback; null when playback should stop after the current item.
  QueueItem? _desiredNext() {
    final s = _queue.state;
    final cur = s.current;
    if (cur == null || cur.uid != _loadedUid || s.status != QueueStatus.active) return null;
    // The sleep timer stops after this track: let the engine stop instead of starting the next one.
    if (_sleep.state.tracksRemaining == 1) return null;
    if (s.repeat == RepeatMode.one) return cur;
    final up = s.upcoming;
    if (up.isNotEmpty) return up.first;
    if (s.repeat == RepeatMode.all && s.source == QueueSourceMode.normal && s.shuffled == null) {
      return s.items.first;
    }
    return null;
  }

  Future<void> _syncPreload() async {
    if (!_engineLoaded) return;
    var item = _desiredNext();
    final track = item == null ? null : await _track(item.trackId);
    if (track == null || track.drmProtected || _reported.contains(track.id)) item = null;
    if (_preloadValid && _preloadedUid == item?.uid) return;
    _preloadValid = true;
    _preloadedUid = item?.uid;
    await _engine.setNext(item == null ? null : _sourceOf(item, track!));
  }

  Future<void> _applySpeedFor(Track track) async {
    _target = await _targetFor(track);
    _speed = await _speedCtl.effectiveSpeedFor(_target);
    _keepPitch = await _speedCtl.keepPitch();
    await _engine.setSpeed(_speed, keepPitch: _keepPitch);
  }

  Future<SpeedTarget> _targetFor(Track track) async {
    if (!track.isBook) return const SpeedTarget.music();
    final id = _bookIds.containsKey(track.id) ? _bookIds[track.id] : _bookIds[track.id] = await _bookIdOf(track);
    return id == null ? const SpeedTarget.music() : SpeedTarget.book(id);
  }

  Future<int?> _bookByFolder(Track track) async {
    final folder = track.folderId;
    return folder == null ? null : (await _db.booksDao.bookByFolder(folder))?.id;
  }

  Future<void> _applyVolume() => _engine.setVolume((_duck * _sleepVolume).clamp(0.0, 1.0));

  Future<Track?> _track(int id) async {
    final cached = _tracks[id];
    if (cached != null) return cached;
    final t = await _db.tracksDao.byId(id);
    if (t != null) _tracks[id] = t;
    return t;
  }

  Future<List<QueueTrack>> _queueTracks(List<int> ids) async {
    final tracks = await _db.tracksDao.byIds(ids);
    return [for (final t in tracks) QueueTrack((_tracks[t.id] = t).id, artistKey: _artistKey(t))];
  }

  static String? _artistKey(Track t) {
    final a = t.displayArtist.trim().toLowerCase();
    return a.isEmpty ? null : a;
  }

  EngineSource _sourceOf(QueueItem item, Track track) =>
      EngineSource(uid: item.uid, path: track.path, durationMs: track.durationMs);

  int _enginePosition() {
    final s = _engine.state;
    return _engineLoaded && s.uid == _loadedUid ? s.positionMs : _positionMs;
  }

  void _startTicker() {
    _tick ??= _ticker(positionInterval, (_) {
      final s = _engine.state;
      if (s.uid == _loadedUid && _engineLoaded) _onPosition(s.positionMs);
    });
  }

  void _stopTicker() {
    _tick?.cancel();
    _tick = null;
  }

  void _report(String message, {int? trackId}) {
    if (trackId != null && !_reported.add(trackId)) return;
    if (!_errors.isClosed) _errors.add(PlaybackError(message, trackId: trackId));
  }

  PlaybackSnapshot _build() {
    final s = _queue.state;
    return PlaybackSnapshot(
      current: _current,
      positionMs: _positionMs,
      durationMs: _durationMs,
      playing: _playing,
      buffering: _buffering,
      repeat: s.repeat,
      order: s.order,
      source: s.source,
      speed: _speed,
      keepPitch: _keepPitch,
      rating: _rating,
      queue: _queue.view,
      sleepTimer: _sleep.state,
    );
  }

  void _emit() {
    if (_disposed) return;
    _snapshot = _build();
    _lastPositionEmit = _clock.nowMs();
    _snapshots.add(_snapshot);
  }

  /// Sink handed to the [PlayTracker]: attaches the play's listening context once it resolves.
  FutureOr<void> _deliver(PlayEvent e) {
    final context = _playContext;
    _playContext = null;
    if (context == null || e.context != null) return _sink.add(e);
    return context
        .timeout(contextTimeout, onTimeout: () => null)
        .then<ListeningContext?>((c) => c, onError: (Object _) => null)
        .then((c) => _sink.add(c == null ? e : _withContext(e, c)));
  }

  static PlayEvent _withContext(PlayEvent e, ListeningContext c) => PlayEvent(
    id: e.id,
    trackId: e.trackId,
    startedAt: e.startedAt,
    endedAt: e.endedAt,
    playedMs: e.playedMs,
    durationMs: e.durationMs,
    endReason: e.endReason,
    source: e.source,
    speed: e.speed,
    exitPositionMs: e.exitPositionMs,
    context: c,
  );
}

class _ContextSink implements PlayEventSink {
  _ContextSink(this._service);
  final PlaybackService _service;

  @override
  FutureOr<void> add(PlayEvent event) => _service._deliver(event);
}
