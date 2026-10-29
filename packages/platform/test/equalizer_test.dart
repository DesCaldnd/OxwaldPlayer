import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_platform/oxwald_platform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel(PlatformEqualizer.channelName);
  final calls = <MethodCall>[];
  Object? Function(MethodCall) reply = (_) => null;

  setUp(() {
    calls.clear();
    reply = (_) => null;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return reply(call);
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('isAvailable reads the flag and defaults to false', () async {
    final eq = PlatformEqualizer();
    expect(await eq.isAvailable(), isFalse);
    reply = (_) => true;
    expect(await eq.isAvailable(), isTrue);
    expect(calls.map((c) => c.method), ['isAvailable', 'isAvailable']);
  });

  test('attach and detach', () async {
    final eq = PlatformEqualizer(channel);
    await eq.attach(77);
    await eq.detach();
    expect(calls[0].method, 'attach');
    expect(calls[0].arguments, {'sessionId': 77});
    expect(calls[1].method, 'detach');
  });

  test('deviceBandFrequencies converts numbers and tolerates null', () async {
    final eq = PlatformEqualizer();
    expect(await eq.deviceBandFrequencies(), isEmpty);
    reply = (_) => <Object?>[60, 230.5, 'x'];
    expect(await eq.deviceBandFrequencies(), [60.0, 230.5]);
  });

  test('apply sends the curve and rejects mismatched lengths', () async {
    final eq = PlatformEqualizer();
    await eq.apply(frequenciesHz: [60, 230], gainsDb: [3, -2.5], preampDb: -3);
    expect(calls.single.method, 'apply');
    expect(calls.single.arguments, {
      'frequenciesHz': [60.0, 230.0],
      'gainsDb': [3.0, -2.5],
      'preampDb': -3.0,
    });
    expect(() => eq.apply(frequenciesHz: [60], gainsDb: [], preampDb: 0), throwsArgumentError);
  });

  test('setEnabled', () async {
    await PlatformEqualizer().setEnabled(false);
    expect(calls.single.method, 'setEnabled');
    expect(calls.single.arguments, {'enabled': false});
  });
}
