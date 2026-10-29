import 'package:flutter/services.dart';
import 'package:oxwald_core/oxwald_core.dart';

/// The current audio output. [id] is stable across reconnects (e.g. `bt:<MAC>`, `wired:<name>`,
/// `builtin:speaker`) and is meant as the key for per-device profiles such as EQ.
class OutputDevice {
  const OutputDevice({required this.kind, required this.id, required this.name});

  static const unknown = OutputDevice(kind: AudioOutput.unknown, id: 'unknown', name: '');

  /// Parses the native wire map `{kind, id, name}`.
  factory OutputDevice.fromMap(Object? raw) {
    if (raw is! Map) return unknown;
    final kind = AudioOutput.values.where((k) => k.name == raw['kind']).firstOrNull ?? AudioOutput.unknown;
    final id = raw['id'];
    final name = raw['name'];
    return OutputDevice(kind: kind, id: id is String ? id : 'unknown', name: name is String ? name : '');
  }

  final AudioOutput kind;
  final String id;
  final String name;

  @override
  bool operator ==(Object other) => other is OutputDevice && other.kind == kind && other.id == id && other.name == name;

  @override
  int get hashCode => Object.hash(kind, id, name);

  @override
  String toString() => 'OutputDevice(${kind.name}, $id, $name)';
}

/// Current audio output, re-emitted whenever it changes (headphones plugged, Bluetooth/car connected, ...).
abstract interface class OutputDevicePlatform {
  /// Broadcast stream; the current device is emitted first on listen.
  Stream<OutputDevice> get devices;
}

/// [OutputDevicePlatform] backed by the `oxwald/output_device` event channel.
class EventChannelOutputDevice implements OutputDevicePlatform {
  EventChannelOutputDevice({EventChannel? channel}) : _channel = channel ?? const EventChannel(channelName);

  static const channelName = 'oxwald/output_device';

  final EventChannel _channel;
  Stream<OutputDevice>? _devices;

  @override
  Stream<OutputDevice> get devices =>
      _devices ??= _channel.receiveBroadcastStream().map(OutputDevice.fromMap).distinct().asBroadcastStream();
}
