import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_platform/oxwald_platform.dart';

const _codec = StandardMethodCodec();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  Future<void> emit(String channel, Object? event) =>
      messenger.handlePlatformMessage(channel, _codec.encodeSuccessEnvelope(event), (_) {});

  group('OutputDevice.fromMap', () {
    test('maps every core AudioOutput kind', () {
      const wire = {
        'headphones': AudioOutput.headphones,
        'bluetoothSpeaker': AudioOutput.bluetoothSpeaker,
        'car': AudioOutput.car,
        'speaker': AudioOutput.speaker,
        'unknown': AudioOutput.unknown,
      };
      expect(wire.length, AudioOutput.values.length);
      wire.forEach((name, kind) {
        expect(OutputDevice.fromMap({'kind': name, 'id': 'x', 'name': 'n'}).kind, kind);
      });
    });

    test('keeps id and name', () {
      expect(
        OutputDevice.fromMap({'kind': 'car', 'id': 'bt:AA:BB', 'name': 'VW'}),
        const OutputDevice(kind: AudioOutput.car, id: 'bt:AA:BB', name: 'VW'),
      );
    });

    test('degrades malformed input to unknown', () {
      expect(OutputDevice.fromMap(null), OutputDevice.unknown);
      expect(OutputDevice.fromMap(42), OutputDevice.unknown);
      expect(OutputDevice.fromMap({'kind': 'toaster', 'id': 1, 'name': null}), OutputDevice.unknown);
    });

    test('equality and toString', () {
      const a = OutputDevice(kind: AudioOutput.speaker, id: 'builtin:speaker', name: 'Pixel');
      expect(a, const OutputDevice(kind: AudioOutput.speaker, id: 'builtin:speaker', name: 'Pixel'));
      expect(a.hashCode, const OutputDevice(kind: AudioOutput.speaker, id: 'builtin:speaker', name: 'Pixel').hashCode);
      expect(a == OutputDevice.unknown, isFalse);
      expect(a.toString(), 'OutputDevice(speaker, builtin:speaker, Pixel)');
    });
  });

  group('EventChannelOutputDevice', () {
    test('decodes and de-duplicates device changes', () async {
      const name = EventChannelOutputDevice.channelName;
      final log = <String>[];
      messenger.setMockMethodCallHandler(const MethodChannel(name), (call) async {
        log.add(call.method);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(const MethodChannel(name), null));

      final platform = EventChannelOutputDevice();
      expect(identical(platform.devices, platform.devices), isTrue);
      final received = <OutputDevice>[];
      final sub = platform.devices.listen(received.add);
      await pumpEventQueue();

      await emit(name, {'kind': 'speaker', 'id': 'builtin:speaker', 'name': 'Pixel'});
      await emit(name, {'kind': 'headphones', 'id': 'wired:Headphones', 'name': 'Headphones'});
      await emit(name, {'kind': 'headphones', 'id': 'wired:Headphones', 'name': 'Headphones'});
      await emit(name, {'kind': 'bluetoothSpeaker', 'id': 'bt:AA', 'name': 'JBL'});
      await emit(name, {'kind': 'car', 'id': 'bt:BB', 'name': 'VW'});
      await pumpEventQueue();

      expect(received.map((d) => d.kind), [
        AudioOutput.speaker,
        AudioOutput.headphones,
        AudioOutput.bluetoothSpeaker,
        AudioOutput.car,
      ]);
      expect(received.last.id, 'bt:BB');
      await sub.cancel();
      await pumpEventQueue();
      expect(log, ['listen', 'cancel']);
    });

    test('accepts an injected channel', () {
      expect(EventChannelOutputDevice(channel: const EventChannel('x')).devices, isA<Stream<OutputDevice>>());
    });
  });
}
