import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_platform/oxwald_platform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel(StoragePermissions.channelName);

  final calls = <MethodCall>[];
  Object? Function(MethodCall) reply = (_) => null;

  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return reply(call);
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  group('PermissionState', () {
    test('wire names', () {
      for (final s in PermissionState.values) {
        expect(PermissionState.fromWire(s.name), s);
      }
      expect(PermissionState.fromWire('weird'), PermissionState.denied);
      expect(PermissionState.fromWire(null), PermissionState.denied);
    });

    test('isSatisfied', () {
      expect(PermissionState.granted.isSatisfied, isTrue);
      expect(PermissionState.notApplicable.isSatisfied, isTrue);
      expect(PermissionState.denied.isSatisfied, isFalse);
      expect(PermissionState.permanentlyDenied.isSatisfied, isFalse);
    });
  });

  group('StoragePermissionStatus', () {
    test('fromMap, canScan, equality, toString', () {
      final s = StoragePermissionStatus.fromMap({
        'audio': 'granted',
        'notifications': 'notApplicable',
        'manageAllFiles': 'denied',
      });
      expect(s.audio, PermissionState.granted);
      expect(s.notifications, PermissionState.notApplicable);
      expect(s.manageAllFiles, PermissionState.denied);
      expect(s.canScan, isTrue);
      const same = StoragePermissionStatus(
        audio: PermissionState.granted,
        notifications: PermissionState.notApplicable,
        manageAllFiles: PermissionState.denied,
      );
      expect(s, same);
      expect(s.hashCode, same.hashCode);
      expect(s == StoragePermissionStatus.fromMap(null), isFalse);
      expect(
        s.toString(),
        'StoragePermissionStatus(audio: granted, notifications: notApplicable, manageAllFiles: denied)',
      );
    });

    test('malformed map denies everything', () {
      final s = StoragePermissionStatus.fromMap('x');
      expect(s.audio, PermissionState.denied);
      expect(s.canScan, isFalse);
    });
  });

  group('StoragePermissions', () {
    test('status', () async {
      reply = (_) => {'audio': 'denied', 'notifications': 'granted', 'manageAllFiles': 'notApplicable'};
      final s = await StoragePermissions().status();
      expect(s.audio, PermissionState.denied);
      expect(s.notifications, PermissionState.granted);
      expect(calls.single.method, 'status');
    });

    test('request passes the notification flag', () async {
      reply = (_) => {'audio': 'permanentlyDenied', 'notifications': 'granted', 'manageAllFiles': 'denied'};
      final s = await StoragePermissions().request(notifications: true);
      expect(s.audio, PermissionState.permanentlyDenied);
      expect(calls.single.method, 'request');
      expect(calls.single.arguments, {'notifications': true});
      await StoragePermissions().request();
      expect(calls.last.arguments, {'notifications': false});
    });

    test('request errors propagate', () async {
      reply = (_) => throw PlatformException(code: 'busy');
      expect(StoragePermissions().request(), throwsA(isA<PlatformException>().having((e) => e.code, 'code', 'busy')));
    });

    test('settings screens', () async {
      reply = (call) => call.method == 'openManageAllFilesSettings';
      final p = StoragePermissions(channel: channel);
      expect(await p.openManageAllFilesSettings(), isTrue);
      expect(await p.openAppSettings(), isFalse);
      reply = (_) => null;
      expect(await p.openManageAllFilesSettings(), isFalse);
      expect(await p.openAppSettings(), isFalse);
      expect(calls.map((c) => c.method), [
        'openManageAllFilesSettings',
        'openAppSettings',
        'openManageAllFilesSettings',
        'openAppSettings',
      ]);
    });
  });
}
