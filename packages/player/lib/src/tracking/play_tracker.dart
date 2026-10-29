import 'dart:async';

import 'package:oxwald_core/oxwald_core.dart';
import 'package:uuid/uuid.dart';

/// Destination of finished plays (implemented by `data`/`stats`).
abstract interface class PlayEventSink {
  FutureOr<void> add(PlayEvent event);
}

/// Turns engine events into [PlayEvent]s (§9.2).
///
/// `playedMs` is **media time** actually played: the sum of forward position
/// advances while playing, excluding pauses and seeks. At 2× speed one wall
/// second adds ~2000 ms. This keeps `playedMs` comparable with `durationMs`,
/// so the 30 s / 50 % rule ([isCountedListen]) means "heard 30 s of the
/// recording" regardless of speed.
///
/// Expected call order per track: [trackStarted] → ([position] | [paused] |
/// [resumed] | [seek] | [speedChanged])* → [ended]. A repeat-one restart is a
/// new [trackStarted] after `ended(EndReason.completed)` and yields a new play.
class PlayTracker {
  PlayTracker({
    required PlayEventSink sink,
    Clock clock = const SystemClock(),
    String Function()? idGenerator,
    this.jumpTolerance = const Duration(seconds: 2),
  }) : _sink = sink,
       _clock = clock,
       _newId = idGenerator ?? const Uuid().v4;

  final PlayEventSink _sink;
  final Clock _clock;
  final String Function() _newId;

  /// A position advance larger than wall time × speed + this tolerance is
  /// treated as an unreported seek and not counted.
  final Duration jumpTolerance;

  _Play? _play;
  final _pending = <Future<void>>{};

  /// True while a track is being tracked.
  bool get isTracking => _play != null;

  /// Media ms counted so far for the current play (0 when idle).
  int get currentPlayedMs => _play?.playedMs ?? 0;

  /// Last known position of the current play (0 when idle).
  int get currentPositionMs => _play?.position ?? 0;

  /// A new track (or a repeat of the same one) starts. An unfinished previous
  /// play is closed with [EndReason.selectedOther].
  void trackStarted({
    required int trackId,
    required int durationMs,
    required PlaySource source,
    double speed = 1.0,
    ListeningContext? context,
    int positionMs = 0,
    bool playing = true,
  }) {
    if (_play != null) ended(EndReason.selectedOther);
    final now = _clock.nowMs();
    _play = _Play(
      trackId: trackId,
      durationMs: durationMs,
      source: source,
      speed: speed,
      context: context,
      startedAt: now,
      position: positionMs,
      playing: playing,
      lastTick: now,
    );
  }

  /// Position update from the engine (media ms).
  void position(int positionMs) {
    final p = _play;
    if (p == null) return;
    final now = _clock.nowMs();
    if (p.playing) {
      final delta = positionMs - p.position;
      final allowed = (now - p.lastTick) * p.speed + jumpTolerance.inMilliseconds;
      if (delta > 0 && delta <= allowed) p.playedMs += delta;
    }
    p
      ..position = positionMs
      ..lastTick = now;
  }

  void paused({int? positionMs}) {
    final p = _play;
    if (p == null) return;
    if (positionMs != null) position(positionMs);
    p.playing = false;
  }

  void resumed({int? positionMs}) {
    final p = _play;
    if (p == null) return;
    if (positionMs != null) p.position = positionMs;
    p
      ..playing = true
      ..lastTick = _clock.nowMs();
  }

  /// User seek: the jump itself is not listened time. Pass [fromMs] to count
  /// playback up to the point the seek happened.
  void seek(int toMs, {int? fromMs}) {
    final p = _play;
    if (p == null) return;
    if (fromMs != null) position(fromMs);
    p
      ..position = toMs
      ..lastTick = _clock.nowMs();
  }

  void speedChanged(double speed) {
    final p = _play;
    if (p == null || speed <= 0) return;
    p.speed = speed;
  }

  /// The current play ends. Returns the produced event (also sent to the
  /// sink), or null when nothing was being tracked.
  PlayEvent? ended(EndReason reason, {int? positionMs}) {
    final p = _play;
    if (p == null) return null;
    if (positionMs != null) position(positionMs);
    _play = null;
    final event = PlayEvent(
      id: _newId(),
      trackId: p.trackId,
      startedAt: p.startedAt,
      endedAt: _clock.nowMs(),
      playedMs: p.playedMs,
      durationMs: p.durationMs,
      endReason: reason,
      source: p.source,
      speed: p.speed,
      exitPositionMs: reason == EndReason.completed ? null : p.position,
      context: p.context,
    );
    final r = _sink.add(event);
    if (r is Future<void>) {
      _pending.add(r);
      // Errors surface through [flushOnShutdown]; don't crash the zone here.
      r.whenComplete(() => _pending.remove(r)).ignore();
    }
    return event;
  }

  /// App is shutting down (or being killed): closes the current play with
  /// [EndReason.stopped] and waits for all sink writes.
  Future<PlayEvent?> flushOnShutdown({int? positionMs}) async {
    final event = ended(EndReason.stopped, positionMs: positionMs);
    await Future.wait(_pending.toList());
    return event;
  }
}

class _Play {
  _Play({
    required this.trackId,
    required this.durationMs,
    required this.source,
    required this.speed,
    required this.context,
    required this.startedAt,
    required this.position,
    required this.playing,
    required this.lastTick,
  });

  final int trackId;
  final int durationMs;
  final PlaySource source;
  double speed;
  final ListeningContext? context;
  final int startedAt;
  int position;
  bool playing;
  int lastTick;
  int playedMs = 0;
}
