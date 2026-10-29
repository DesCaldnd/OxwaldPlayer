import 'package:flutter/services.dart';
import 'package:oxwald_core/oxwald_core.dart';

/// What the player must do in response to an audio-focus / call / route change.
enum AudioFocusEventType { pause, resume, duck, unduck, noisy }

/// Why an [AudioFocusEvent] was emitted.
enum AudioFocusReason {
  focusGain,
  focusLoss,
  focusLossTransient,
  focusLossTransientCanDuck,
  call,
  callEnded,
  becomingNoisy,
  unknown,
}

/// Result of [AudioFocusPlatform.request].
enum AudioFocusRequestResult {
  granted,

  /// Focus will be granted later (e.g. during a call); a [AudioFocusEventType.resume] event follows.
  delayed,
  failed,
}

/// A command from the native focus policy. [level] is set for [AudioFocusEventType.duck] (0..1 volume).
class AudioFocusEvent {
  const AudioFocusEvent(this.type, {this.reason = AudioFocusReason.unknown, this.level});

  /// Parses the native wire map `{type, reason, level?}`; returns null for unknown types.
  static AudioFocusEvent? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final type = _byName(AudioFocusEventType.values, raw['type']);
    if (type == null) return null;
    final level = raw['level'];
    return AudioFocusEvent(
      type,
      reason: _byName(AudioFocusReason.values, raw['reason']) ?? AudioFocusReason.unknown,
      level: level is num ? level.toDouble() : null,
    );
  }

  final AudioFocusEventType type;
  final AudioFocusReason reason;
  final double? level;

  /// Whether the player should stop producing sound (pause or headphones unplugged).
  bool get shouldPause => type == AudioFocusEventType.pause || type == AudioFocusEventType.noisy;

  @override
  bool operator ==(Object other) =>
      other is AudioFocusEvent && other.type == type && other.reason == reason && other.level == level;

  @override
  int get hashCode => Object.hash(type, reason, level);

  @override
  String toString() => 'AudioFocusEvent(${type.name}, ${reason.name}${level == null ? '' : ', $level'})';
}

T? _byName<T extends Enum>(List<T> values, Object? name) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return null;
}

/// Audio focus owned by the app (the player runs with `handleAudioFocus: false`).
///
/// Calls always pause and resume afterwards if we paused for them; headphone unplug pauses; transient
/// "can duck" losses duck to [configure]'s `duckLevel`; other losses follow [FocusLossBehavior].
abstract interface class AudioFocusPlatform {
  /// Sets the behaviour for focus losses (default [FocusLossBehavior.keepPlaying]) and the duck volume (0..1).
  Future<void> configure({required FocusLossBehavior behavior, double duckLevel = 0.3});

  /// Requests `AUDIOFOCUS_GAIN`; call before starting playback.
  Future<AudioFocusRequestResult> request();

  /// Abandons focus; call when playback stops for good.
  Future<void> abandon();

  /// Reports the player's state so the policy knows whether there is something to pause/resume.
  Future<void> setPlaying(bool playing);

  /// Broadcast stream of policy commands for the player.
  Stream<AudioFocusEvent> get events;
}

/// [AudioFocusPlatform] backed by the `oxwald/audio_focus` channels of the `oxwald_platform` plugin.
class MethodChannelAudioFocus implements AudioFocusPlatform {
  MethodChannelAudioFocus({MethodChannel? methods, EventChannel? eventChannel})
    : _methods = methods ?? const MethodChannel(methodChannelName),
      _eventChannel = eventChannel ?? const EventChannel(eventChannelName);

  static const methodChannelName = 'oxwald/audio_focus';
  static const eventChannelName = 'oxwald/audio_focus/events';

  final MethodChannel _methods;
  final EventChannel _eventChannel;
  Stream<AudioFocusEvent>? _events;

  @override
  Future<void> configure({required FocusLossBehavior behavior, double duckLevel = 0.3}) =>
      _methods.invokeMethod<void>('configure', {
        'behavior': behavior.name,
        'duckLevel': duckLevel.clamp(0.0, 1.0).toDouble(),
      });

  @override
  Future<AudioFocusRequestResult> request() async {
    final raw = await _methods.invokeMethod<String>('request');
    return _byName(AudioFocusRequestResult.values, raw) ?? AudioFocusRequestResult.failed;
  }

  @override
  Future<void> abandon() => _methods.invokeMethod<void>('abandon');

  @override
  Future<void> setPlaying(bool playing) => _methods.invokeMethod<void>('setPlaying', {'playing': playing});

  @override
  Stream<AudioFocusEvent> get events => _events ??= _eventChannel
      .receiveBroadcastStream()
      .map(AudioFocusEvent.fromMap)
      .where((e) => e != null)
      .cast<AudioFocusEvent>()
      .asBroadcastStream();
}
