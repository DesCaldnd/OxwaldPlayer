import 'package:oxwald_core/oxwald_core.dart';

/// Audio device kinds as reported by the platform (Android `AudioDeviceInfo.TYPE_*`).
enum AudioDeviceKind {
  builtinSpeaker,
  builtinEarpiece,
  wiredHeadset,
  wiredHeadphones,
  usbHeadset,
  usbDevice,
  usbAccessory,
  bluetoothA2dp,
  bluetoothSco,
  bleHeadset,
  bleSpeaker,
  hearingAid,
  hdmi,
  lineAnalog,
  other,
}

/// The current audio route as delivered by the platform plugin.
class AudioRoute {
  const AudioRoute(this.kind, {this.bluetoothDeviceClass});

  /// Builds a route from a platform string or Android type id (see [AudioOutputMapper.parseKind]).
  factory AudioRoute.fromPlatform(Object? type, {int? bluetoothDeviceClass}) =>
      AudioRoute(AudioOutputMapper.parseKind(type), bluetoothDeviceClass: bluetoothDeviceClass);

  final AudioDeviceKind kind;

  /// `BluetoothClass.getDeviceClass()` of the connected BT device, if any.
  final int? bluetoothDeviceClass;
}

/// Port: the platform's current audio route (synchronous; the plugin keeps the latest value). Null when unknown.
abstract interface class AudioRoutePort {
  AudioRoute? current();
}

/// Maps platform audio routes to [AudioOutput].
abstract final class AudioOutputMapper {
  /// `BluetoothClass.Device.AUDIO_VIDEO_CAR_AUDIO`.
  static const int btCarAudio = 0x0420;

  /// `BluetoothClass.Device.AUDIO_VIDEO_HEADPHONES` / `AUDIO_VIDEO_WEARABLE_HEADSET`.
  static const int btHeadphones = 0x0418;
  static const int btWearableHeadset = 0x0404;

  static const Map<int, AudioDeviceKind> _androidTypes = {
    1: AudioDeviceKind.builtinEarpiece,
    2: AudioDeviceKind.builtinSpeaker,
    3: AudioDeviceKind.wiredHeadset,
    4: AudioDeviceKind.wiredHeadphones,
    5: AudioDeviceKind.lineAnalog,
    7: AudioDeviceKind.bluetoothSco,
    8: AudioDeviceKind.bluetoothA2dp,
    9: AudioDeviceKind.hdmi,
    11: AudioDeviceKind.usbDevice,
    12: AudioDeviceKind.usbAccessory,
    19: AudioDeviceKind.lineAnalog, // TYPE_AUX_LINE
    22: AudioDeviceKind.usbHeadset,
    23: AudioDeviceKind.hearingAid,
    24: AudioDeviceKind.builtinSpeaker, // TYPE_BUILTIN_SPEAKER_SAFE
    26: AudioDeviceKind.bleHeadset,
    27: AudioDeviceKind.bleSpeaker,
  };

  /// Accepts an Android type id (`int` or digits), an Android constant name (`TYPE_WIRED_HEADSET`), a snake/camel
  /// name (`wired_headset`, `bluetoothA2dp`) or an [AudioDeviceKind]. Anything else → [AudioDeviceKind.other].
  static AudioDeviceKind parseKind(Object? type) {
    if (type is AudioDeviceKind) return type;
    if (type is int) return _androidTypes[type] ?? AudioDeviceKind.other;
    if (type is! String) return AudioDeviceKind.other;
    final id = int.tryParse(type.trim());
    if (id != null) return _androidTypes[id] ?? AudioDeviceKind.other;
    final norm = type.trim().toLowerCase().replaceFirst(RegExp('^type_'), '').replaceAll(RegExp('[_\\s-]'), '');
    for (final k in AudioDeviceKind.values) {
      if (k.name.toLowerCase() == norm) return k;
    }
    return switch (norm) {
      'builtinspeakersafe' || 'speaker' => AudioDeviceKind.builtinSpeaker,
      'auxline' => AudioDeviceKind.lineAnalog,
      'a2dp' => AudioDeviceKind.bluetoothA2dp,
      _ => AudioDeviceKind.other,
    };
  }

  /// wired/USB/BLE headsets → headphones; bluetooth A2DP/SCO → bluetoothSpeaker, or car when the BT device class is
  /// car audio (or headphones when [bluetoothHeadphonesAsHeadphones] and the class says headphones);
  /// built-in speaker → speaker; HDMI/line/unknown → unknown.
  static AudioOutput map(AudioRoute? route, {bool bluetoothHeadphonesAsHeadphones = false}) {
    if (route == null) return AudioOutput.unknown;
    return switch (route.kind) {
      AudioDeviceKind.wiredHeadset ||
      AudioDeviceKind.wiredHeadphones ||
      AudioDeviceKind.usbHeadset ||
      AudioDeviceKind.usbDevice ||
      AudioDeviceKind.usbAccessory ||
      AudioDeviceKind.bleHeadset ||
      AudioDeviceKind.hearingAid => AudioOutput.headphones,
      AudioDeviceKind.bluetoothA2dp ||
      AudioDeviceKind.bluetoothSco => _bluetooth(route.bluetoothDeviceClass, bluetoothHeadphonesAsHeadphones),
      AudioDeviceKind.bleSpeaker => AudioOutput.bluetoothSpeaker,
      AudioDeviceKind.builtinSpeaker || AudioDeviceKind.builtinEarpiece => AudioOutput.speaker,
      AudioDeviceKind.hdmi || AudioDeviceKind.lineAnalog || AudioDeviceKind.other => AudioOutput.unknown,
    };
  }

  static AudioOutput _bluetooth(int? deviceClass, bool headphones) {
    final c = deviceClass == null ? null : deviceClass & 0x1FFC; // major + minor device class bits
    if (c == btCarAudio) return AudioOutput.car;
    if (headphones && (c == btHeadphones || c == btWearableHeadset)) return AudioOutput.headphones;
    return AudioOutput.bluetoothSpeaker;
  }
}
