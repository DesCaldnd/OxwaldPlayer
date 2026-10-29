import 'package:oxwald_context/oxwald_context.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:test/test.dart';

void main() {
  AudioOutput m(Object? type, {int? bt, bool hp = false}) => AudioOutputMapper.map(
    AudioRoute.fromPlatform(type, bluetoothDeviceClass: bt),
    bluetoothHeadphonesAsHeadphones: hp,
  );

  test('wired / usb / ble headsets → headphones', () {
    for (final t in [
      'TYPE_WIRED_HEADSET',
      'wired_headphones',
      'usbHeadset',
      'USB_DEVICE',
      22,
      '11',
      26,
      'hearing_aid',
    ]) {
      expect(m(t), AudioOutput.headphones, reason: '$t');
    }
  });

  test('bluetooth A2DP → bluetoothSpeaker, car audio class → car', () {
    expect(m('TYPE_BLUETOOTH_A2DP'), AudioOutput.bluetoothSpeaker);
    expect(m(8, bt: 0x0414), AudioOutput.bluetoothSpeaker);
    expect(m('bluetooth_a2dp', bt: AudioOutputMapper.btCarAudio), AudioOutput.car);
    expect(m('a2dp', bt: 0x200420), AudioOutput.car, reason: 'service bits are masked');
    expect(m('bluetooth_sco', bt: 0x0420), AudioOutput.car);
    expect(m(27), AudioOutput.bluetoothSpeaker);
  });

  test('optional BT headphones refinement', () {
    expect(m(8, bt: AudioOutputMapper.btHeadphones), AudioOutput.bluetoothSpeaker);
    expect(m(8, bt: AudioOutputMapper.btHeadphones, hp: true), AudioOutput.headphones);
    expect(m(8, bt: AudioOutputMapper.btWearableHeadset, hp: true), AudioOutput.headphones);
    expect(m(8, bt: 0x0414, hp: true), AudioOutput.bluetoothSpeaker);
  });

  test('built-in → speaker; hdmi / line / unknown → unknown', () {
    expect(m('TYPE_BUILTIN_SPEAKER'), AudioOutput.speaker);
    expect(m('speaker'), AudioOutput.speaker);
    expect(m(24), AudioOutput.speaker);
    expect(m(1), AudioOutput.speaker);
    expect(m('builtin_speaker_safe'), AudioOutput.speaker);
    expect(m(9), AudioOutput.unknown);
    expect(m('aux_line'), AudioOutput.unknown);
    expect(m('TYPE_REMOTE_SUBMIX'), AudioOutput.unknown);
    expect(m(999), AudioOutput.unknown);
    expect(m('999'), AudioOutput.unknown);
    expect(m(null), AudioOutput.unknown);
    expect(m(3.5), AudioOutput.unknown);
    expect(AudioOutputMapper.map(null), AudioOutput.unknown);
    expect(AudioOutputMapper.parseKind(AudioDeviceKind.hdmi), AudioDeviceKind.hdmi);
    expect(AudioOutputMapper.parseKind('a2dp'), AudioDeviceKind.bluetoothA2dp);
  });
}
