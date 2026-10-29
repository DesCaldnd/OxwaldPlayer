import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_platform/oxwald_platform.dart';

const _codec = StandardMethodCodec();

/// Pushes [event] on the mocked native side of [channel].
Future<void> _emit(String channel, Object? event) => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
    .handlePlatformMessage(channel, _codec.encodeSuccessEnvelope(event), (_) {});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const methods = MethodChannel(MethodChannelAudioFocus.methodChannelName);

  group('AudioFocusEvent.fromMap', () {
    test('maps every type', () {
      for (final t in AudioFocusEventType.values) {
        expect(AudioFocusEvent.fromMap({'type': t.name})!.type, t);
      }
    });

    test('maps every reason', () {
      for (final r in AudioFocusReason.values) {
        expect(AudioFocusEvent.fromMap({'type': 'pause', 'reason': r.name})!.reason, r);
      }
      expect(AudioFocusEvent.fromMap({'type': 'pause', 'reason': 'weird'})!.reason, AudioFocusReason.unknown);
      expect(AudioFocusEvent.fromMap({'type': 'pause'})!.reason, AudioFocusReason.unknown);
    });

    test('parses duck level (int or double)', () {
      expect(
        AudioFocusEvent.fromMap({'type': 'duck', 'reason': 'focusLossTransientCanDuck', 'level': 0.3}),
        const AudioFocusEvent(AudioFocusEventType.duck, reason: AudioFocusReason.focusLossTransientCanDuck, level: 0.3),
      );
      expect(AudioFocusEvent.fromMap({'type': 'duck', 'level': 1})!.level, 1.0);
      expect(AudioFocusEvent.fromMap({'type': 'duck', 'level': 'x'})!.level, isNull);
    });

    test('rejects malformed input', () {
      expect(AudioFocusEvent.fromMap(null), isNull);
      expect(AudioFocusEvent.fromMap('pause'), isNull);
      expect(AudioFocusEvent.fromMap({'type': 'explode'}), isNull);
    });

    test('shouldPause, equality, toString', () {
      const pause = AudioFocusEvent(AudioFocusEventType.pause, reason: AudioFocusReason.call);
      expect(pause.shouldPause, isTrue);
      expect(const AudioFocusEvent(AudioFocusEventType.noisy).shouldPause, isTrue);
      expect(const AudioFocusEvent(AudioFocusEventType.duck).shouldPause, isFalse);
      expect(const AudioFocusEvent(AudioFocusEventType.resume).shouldPause, isFalse);
      expect(pause, const AudioFocusEvent(AudioFocusEventType.pause, reason: AudioFocusReason.call));
      expect(pause.hashCode, const AudioFocusEvent(AudioFocusEventType.pause, reason: AudioFocusReason.call).hashCode);
      expect(pause == const AudioFocusEvent(AudioFocusEventType.pause), isFalse);
      expect(pause.toString(), 'AudioFocusEvent(pause, call)');
      expect(
        const AudioFocusEvent(AudioFocusEventType.duck, level: 0.5).toString(),
        'AudioFocusEvent(duck, unknown, 0.5)',
      );
    });
  });

  group('MethodChannelAudioFocus', () {
    late List<MethodCall> calls;
    Object? requestReply;

    setUp(() {
      calls = [];
      requestReply = 'granted';
      messenger.setMockMethodCallHandler(methods, (call) async {
        calls.add(call);
        return call.method == 'request' ? requestReply : null;
      });
    });

    tearDown(() => messenger.setMockMethodCallHandler(methods, null));

    test('configure sends every behavior by wire name', () async {
      final focus = MethodChannelAudioFocus();
      for (final b in FocusLossBehavior.values) {
        await focus.configure(behavior: b);
      }
      expect(calls.map((c) => c.method), everyElement('configure'));
      expect(calls.map((c) => (c.arguments as Map)['behavior']), ['pause', 'duck', 'keepPlaying']);
      expect(calls.map((c) => (c.arguments as Map)['duckLevel']), everyElement(0.3));
    });

    test('configure clamps duck level', () async {
      final focus = MethodChannelAudioFocus();
      await focus.configure(behavior: FocusLossBehavior.duck, duckLevel: 2);
      await focus.configure(behavior: FocusLossBehavior.duck, duckLevel: -1);
      await focus.configure(behavior: FocusLossBehavior.duck, duckLevel: 0.45);
      expect(calls.map((c) => (c.arguments as Map)['duckLevel']), [1.0, 0.0, 0.45]);
    });

    test('request maps every result', () async {
      final focus = MethodChannelAudioFocus();
      for (final r in AudioFocusRequestResult.values) {
        requestReply = r.name;
        expect(await focus.request(), r);
      }
      requestReply = 'nonsense';
      expect(await focus.request(), AudioFocusRequestResult.failed);
      requestReply = null;
      expect(await focus.request(), AudioFocusRequestResult.failed);
    });

    test('abandon and setPlaying', () async {
      final focus = MethodChannelAudioFocus();
      await focus.abandon();
      await focus.setPlaying(true);
      await focus.setPlaying(false);
      expect(calls.map((c) => c.method), ['abandon', 'setPlaying', 'setPlaying']);
      expect(calls[1].arguments, {'playing': true});
      expect(calls[2].arguments, {'playing': false});
    });

    test('events stream decodes native events and drops malformed ones', () async {
      const name = MethodChannelAudioFocus.eventChannelName;
      var listening = false;
      messenger.setMockMethodCallHandler(const MethodChannel(name), (call) async {
        listening = call.method == 'listen';
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(const MethodChannel(name), null));

      final focus = MethodChannelAudioFocus();
      expect(identical(focus.events, focus.events), isTrue);
      final received = <AudioFocusEvent>[];
      final sub = focus.events.listen(received.add);
      await pumpEventQueue();
      expect(listening, isTrue);

      await _emit(name, {'type': 'pause', 'reason': 'call'});
      await _emit(name, {'type': 'bogus'});
      await _emit(name, {'type': 'resume', 'reason': 'callEnded'});
      await _emit(name, {'type': 'duck', 'reason': 'focusLossTransientCanDuck', 'level': 0.3});
      await _emit(name, {'type': 'unduck', 'reason': 'focusGain'});
      await _emit(name, {'type': 'noisy', 'reason': 'becomingNoisy'});
      await pumpEventQueue();

      expect(received, const [
        AudioFocusEvent(AudioFocusEventType.pause, reason: AudioFocusReason.call),
        AudioFocusEvent(AudioFocusEventType.resume, reason: AudioFocusReason.callEnded),
        AudioFocusEvent(AudioFocusEventType.duck, reason: AudioFocusReason.focusLossTransientCanDuck, level: 0.3),
        AudioFocusEvent(AudioFocusEventType.unduck, reason: AudioFocusReason.focusGain),
        AudioFocusEvent(AudioFocusEventType.noisy, reason: AudioFocusReason.becomingNoisy),
      ]);
      await sub.cancel();
      await pumpEventQueue();
      expect(listening, isFalse);
    });

    test('accepts injected channels', () async {
      const custom = MethodChannel('custom/focus');
      final seen = Completer<String>();
      messenger.setMockMethodCallHandler(custom, (call) async {
        seen.complete(call.method);
        return 'delayed';
      });
      addTearDown(() => messenger.setMockMethodCallHandler(custom, null));
      final focus = MethodChannelAudioFocus(methods: custom, eventChannel: const EventChannel('custom/events'));
      expect(await focus.request(), AudioFocusRequestResult.delayed);
      expect(await seen.future, 'request');
    });
  });
}
