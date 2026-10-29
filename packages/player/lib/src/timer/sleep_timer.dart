import 'dart:async';

import 'package:oxwald_core/oxwald_core.dart';

/// How the sleep timer decides when to stop (§10.3).
sealed class SleepTimerMode {
  const SleepTimerMode();
}

/// Stop after a wall-clock [duration] (counts while paused, too).
final class SleepAfterDuration extends SleepTimerMode {
  const SleepAfterDuration(this.duration);
  final Duration duration;

  @override
  bool operator ==(Object other) => other is SleepAfterDuration && other.duration == duration;

  @override
  int get hashCode => duration.hashCode;
}

/// Stop when [count] tracks have completed; the current track is the first.
final class SleepAfterTracks extends SleepTimerMode {
  const SleepAfterTracks(this.count);
  final int count;

  @override
  bool operator ==(Object other) => other is SleepAfterTracks && other.count == count;

  @override
  int get hashCode => count.hashCode;
}

/// Stop at the end of the current track (or chapter, for books).
final class SleepAtEndOfTrack extends SleepTimerMode {
  const SleepAtEndOfTrack();

  @override
  bool operator ==(Object other) => other is SleepAtEndOfTrack;

  @override
  int get hashCode => (SleepAtEndOfTrack).hashCode;
}

/// Limits and presets of the timer sheet (§10.3).
abstract final class SleepTimerLimits {
  static const List<int> presetMinutes = [5, 15, 30, 45, 60, 90];
  static const Duration maxDuration = Duration(minutes: 180);
  static const int minTracks = 1;
  static const int maxTracks = 20;
  static const Duration defaultFade = Duration(seconds: 30);

  /// "Shake phone → +10 min".
  static const Duration shakeExtension = Duration(minutes: 10);
}

/// Snapshot for the player UI and the notification.
class SleepTimerState {
  const SleepTimerState({this.mode, this.remaining, this.tracksRemaining, this.volume = 1.0});

  static const idle = SleepTimerState();

  /// Null when no timer is running.
  final SleepTimerMode? mode;

  /// Real time until the stop, rounded up to whole seconds. For track modes
  /// it is known only while the final track plays (position input required).
  final Duration? remaining;

  /// Tracks left including the current one (track modes only).
  final int? tracksRemaining;

  /// Current fade multiplier, 0..1.
  final double volume;

  bool get active => mode != null;
  bool get fading => volume < 1.0;

  @override
  bool operator ==(Object other) =>
      other is SleepTimerState &&
      other.mode == mode &&
      other.remaining == remaining &&
      other.tracksRemaining == tracksRemaining &&
      other.volume == volume;

  @override
  int get hashCode => Object.hash(mode, remaining, tracksRemaining, volume);

  @override
  String toString() => 'SleepTimerState($mode, remaining: $remaining, tracks: $tracksRemaining, volume: $volume)';
}

/// What the engine must do.
sealed class SleepTimerCommand {
  const SleepTimerCommand();
}

/// Multiply the output volume by [volume] (1.0 = untouched).
final class SleepSetVolume extends SleepTimerCommand {
  const SleepSetVolume(this.volume);
  final double volume;

  @override
  bool operator ==(Object other) => other is SleepSetVolume && other.volume == volume;

  @override
  int get hashCode => volume.hashCode;

  @override
  String toString() => 'SleepSetVolume($volume)';
}

/// Pause playback; the current play ends with [reason] ([EndReason.timer]).
/// A [SleepSetVolume] (1.0) restoring the volume always follows it.
final class SleepPause extends SleepTimerCommand {
  const SleepPause();
  EndReason get reason => EndReason.timer;

  @override
  bool operator ==(Object other) => other is SleepPause;

  @override
  int get hashCode => (SleepPause).hashCode;

  @override
  String toString() => 'SleepPause';
}

/// Sleep timer logic (§10.3), driven by inputs:
/// * a periodic internal tick (duration mode) measured with the injected [Clock];
/// * [updatePosition] — position ticks of the current track/chapter;
/// * [trackCompleted] — the current track/chapter finished naturally.
///
/// Outputs a volume multiplier for the soft fade-out and a stop command on
/// [commands], and a [SleepTimerState] stream on [states].
///
/// Manual skips do not consume the track count: only natural completions do.
class SleepTimerController {
  SleepTimerController({
    Clock clock = const SystemClock(),
    this.fadeDuration = SleepTimerLimits.defaultFade,
    this.tickInterval = const Duration(seconds: 1),
  }) : _clock = clock;

  final Clock _clock;

  /// Length of the fade-out before the stop. [Duration.zero] disables it.
  final Duration fadeDuration;

  /// Internal tick period in duration mode.
  final Duration tickInterval;

  final _states = StreamController<SleepTimerState>.broadcast(sync: true);
  final _commands = StreamController<SleepTimerCommand>.broadcast(sync: true);

  SleepTimerMode? _mode;
  DateTime? _deadline;
  int _tracksLeft = 0;

  /// Time added by [extend] in a track mode; runs after the last track.
  Duration _extra = Duration.zero;
  Duration? _position;
  Duration? _duration;
  double _speed = 1.0;
  double _volume = 1.0;
  Timer? _timer;
  SleepTimerState _state = SleepTimerState.idle;

  Stream<SleepTimerState> get states => _states.stream;
  Stream<SleepTimerCommand> get commands => _commands.stream;
  SleepTimerState get state => _state;
  double get volume => _volume;
  bool get active => _mode != null;

  /// Starts (or replaces) the timer.
  void start(SleepTimerMode mode) {
    switch (mode) {
      case SleepAfterDuration(:final duration):
        if (duration <= Duration.zero || duration > SleepTimerLimits.maxDuration) {
          throw ArgumentError.value(duration, 'duration', 'must be in (0, ${SleepTimerLimits.maxDuration}]');
        }
      case SleepAfterTracks(:final count):
        if (count < SleepTimerLimits.minTracks || count > SleepTimerLimits.maxTracks) {
          throw RangeError.range(count, SleepTimerLimits.minTracks, SleepTimerLimits.maxTracks, 'count');
        }
      case SleepAtEndOfTrack():
    }
    _stopTicking();
    _mode = mode;
    _extra = Duration.zero;
    switch (mode) {
      case SleepAfterDuration(:final duration):
        _startDeadline(_clock.now().add(duration));
      case SleepAfterTracks(:final count):
        _tracksLeft = count;
      case SleepAtEndOfTrack():
        _tracksLeft = 1;
    }
    _evaluate();
  }

  /// Minutes preset helper.
  void startMinutes(int minutes) => start(SleepAfterDuration(Duration(minutes: minutes)));

  /// Cancels the timer and restores the volume. No-op when idle.
  void cancel() {
    if (_mode == null) return;
    _reset();
    _setVolume(1.0);
    _publish();
  }

  /// Adds [by] to the timer ("shake → +10 min"). In track modes the extra time
  /// starts when the last counted track ends. Returns false when idle.
  bool extend([Duration by = SleepTimerLimits.shakeExtension]) {
    if (_mode == null || by <= Duration.zero) return false;
    final deadline = _deadline;
    if (deadline != null) {
      final now = _clock.now();
      _deadline = (deadline.isBefore(now) ? now : deadline).add(by);
    } else {
      _extra += by;
    }
    _evaluate();
    return true;
  }

  /// Position tick of the current track/chapter (media time) at playback
  /// [speed]. Needed for the fade in track modes; refines the fade otherwise.
  void updatePosition(Duration position, Duration duration, {double speed = 1.0}) {
    _position = position;
    _duration = duration;
    _speed = speed > 0 ? speed : 1.0;
    if (_mode != null) _evaluate();
  }

  /// The current track/chapter played to its end.
  void trackCompleted() {
    _position = null;
    _duration = null;
    if (_mode == null || _deadline != null) return;
    _tracksLeft--;
    if (_tracksLeft > 0) {
      _evaluate();
    } else if (_extra > Duration.zero) {
      // Extended past the last track: continue as a duration timer.
      _startDeadline(_clock.now().add(_extra));
      _extra = Duration.zero;
      _evaluate();
    } else {
      _fire();
    }
  }

  void _startDeadline(DateTime deadline) {
    _deadline = deadline;
    _timer = Timer.periodic(tickInterval, (_) => _evaluate());
  }

  void _evaluate() {
    final remaining = _remaining();
    // Track modes stop only via [trackCompleted], never by remaining time.
    if (_deadline != null && remaining! <= Duration.zero) {
      _fire();
      return;
    }
    _setVolume(_fadeFor(remaining));
    _publish();
  }

  /// Real time left until the stop, null when not known yet.
  Duration? _remaining() {
    final deadline = _deadline;
    if (deadline != null) return deadline.difference(_clock.now());
    if (_tracksLeft != 1) return null;
    final position = _position, duration = _duration;
    if (position == null || duration == null || duration <= Duration.zero) return null;
    final media = duration - position;
    final real = Duration(microseconds: (media.inMicroseconds / _speed).round());
    return (real <= Duration.zero ? Duration.zero : real) + _extra;
  }

  double _fadeFor(Duration? remaining) {
    if (remaining == null || fadeDuration <= Duration.zero) return 1.0;
    var fade = fadeDuration;
    if (_deadline == null) {
      // Track mode: never fade longer than the track itself.
      final d = Duration(microseconds: (_duration!.inMicroseconds / _speed).round());
      if (d < fade) fade = d;
      if (fade <= Duration.zero) return 1.0;
    }
    if (remaining >= fade) return 1.0;
    final v = remaining.inMicroseconds / fade.inMicroseconds;
    return (v * 1000).floor().clamp(0, 1000) / 1000;
  }

  void _fire() {
    _reset();
    _commands.add(const SleepPause());
    _setVolume(1.0, force: true);
    _publish();
  }

  void _reset() {
    _stopTicking();
    _mode = null;
    _tracksLeft = 0;
    _extra = Duration.zero;
  }

  void _stopTicking() {
    _timer?.cancel();
    _timer = null;
    _deadline = null;
  }

  void _setVolume(double v, {bool force = false}) {
    if (v == _volume && !force) return;
    _volume = v;
    _commands.add(SleepSetVolume(v));
  }

  void _publish() {
    final mode = _mode;
    final SleepTimerState next;
    if (mode == null) {
      next = SleepTimerState.idle;
    } else {
      final r = _remaining();
      next = SleepTimerState(
        mode: mode,
        remaining: r == null ? null : Duration(seconds: (r.inMicroseconds / Duration.microsecondsPerSecond).ceil()),
        tracksRemaining: _deadline == null ? _tracksLeft : null,
        volume: _volume,
      );
    }
    if (next == _state) return;
    _state = next;
    _states.add(next);
  }

  Future<void> dispose() async {
    _stopTicking();
    await _states.close();
    await _commands.close();
  }
}
