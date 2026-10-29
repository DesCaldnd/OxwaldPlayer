import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_platform/oxwald_platform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const methods = MethodChannel(ChannelLocationPlatform.methodChannelName);
  const events = EventChannel(ChannelLocationPlatform.eventChannelName);

  final calls = <MethodCall>[];
  Object? Function(MethodCall) reply = (_) => null;

  setUp(() {
    calls.clear();
    reply = (_) => null;
    messenger.setMockMethodCallHandler(methods, (call) async {
      calls.add(call);
      return reply(call);
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(methods, null));

  group('LocationFix', () {
    test('fromMap parses all fields and optional ones', () {
      final f = LocationFix.fromMap({'lat': 55, 'lon': 37.5, 'accuracy': 800, 'timeMs': 12, 'speed': 3.5})!;
      expect((f.lat, f.lon, f.accuracyMeters, f.timeMs, f.speedMps), (55.0, 37.5, 800.0, 12, 3.5));
      final g = LocationFix.fromMap({'lat': 1.0, 'lon': 2.0, 'accuracy': null, 'timeMs': 3})!;
      expect((g.accuracyMeters, g.speedMps), (null, null));
    });

    test('fromMap rejects malformed input', () {
      expect(LocationFix.fromMap(null), isNull);
      expect(LocationFix.fromMap('x'), isNull);
      expect(LocationFix.fromMap({'lat': 1.0, 'lon': 2.0}), isNull);
      expect(LocationFix.fromMap({'lat': '1', 'lon': 2.0, 'timeMs': 1}), isNull);
    });

    test('equality, hashCode and a toString that hides coordinates', () {
      const a = LocationFix(lat: 55.1234, lon: 37.4321, timeMs: 5, accuracyMeters: 9, speedMps: 1);
      const b = LocationFix(lat: 55.1234, lon: 37.4321, timeMs: 5, accuracyMeters: 9, speedMps: 1);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(const LocationFix(lat: 55.1234, lon: 37.4321, timeMs: 6, accuracyMeters: 9, speedMps: 1)));
      expect(a.toString(), 'LocationFix(t=5)');
      expect(a.toString(), isNot(contains('55')));
    });
  });

  group('ChannelLocationPlatform', () {
    test('permission and request map wire states', () async {
      final p = ChannelLocationPlatform();
      reply = (c) => c.method == 'status' ? 'denied' : 'permanentlyDenied';
      expect(await p.permission(), PermissionState.denied);
      expect(await p.requestPermission(), PermissionState.permanentlyDenied);
      reply = (_) => 'granted';
      expect(await p.permission(), PermissionState.granted);
      expect(calls.map((c) => c.method), ['status', 'request', 'status']);
    });

    test('lastKnown, setPlaying, countryIso', () async {
      final p = ChannelLocationPlatform();
      reply = (_) => {'lat': 1.5, 'lon': 2.5, 'timeMs': 7};
      expect((await p.lastKnown())!.timeMs, 7);
      reply = (_) => null;
      expect(await p.lastKnown(), isNull);
      await p.setPlaying(true);
      expect(calls.last.method, 'setPlaying');
      expect(calls.last.arguments, {'playing': true, 'car': false});
      await p.setPlaying(true, car: true);
      expect(calls.last.arguments, {'playing': true, 'car': true});
      reply = (_) => 'ru';
      expect(await p.countryIso(), 'RU');
      reply = (_) => 'rus';
      expect(await p.countryIso(), isNull);
      reply = (_) => null;
      expect(await p.countryIso(), isNull);
    });

    test('fixes stream decodes events, drops malformed ones and is cached', () async {
      final ctl = StreamController<Object?>();
      messenger.setMockStreamHandler(
        events,
        MockStreamHandler.inline(
          onListen: (args, sink) {
            ctl.stream.listen(sink.success);
          },
        ),
      );
      addTearDown(() {
        messenger.setMockStreamHandler(events, null);
        ctl.close();
      });
      final p = ChannelLocationPlatform();
      expect(identical(p.fixes, p.fixes), isTrue);
      final got = <LocationFix>[];
      final sub = p.fixes.listen(got.add);
      await Future<void>.delayed(Duration.zero);
      ctl
        ..add({'lat': 1.0, 'lon': 2.0, 'timeMs': 1})
        ..add('garbage')
        ..add({'lat': 3.0, 'lon': 4.0, 'timeMs': 2, 'speed': 5});
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(got.map((f) => f.timeMs), [1, 2]);
      await sub.cancel();
    });
  });
}
