import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_library/oxwald_library.dart';
import 'package:oxwald_platform/oxwald_platform.dart';

const _codec = StandardMethodCodec();

Map<String, Object?> _row(int id, {String? path}) => {
  'id': id,
  'path': path ?? '/storage/emulated/0/Music/$id.mp3',
  'size': 1000 + id,
  'mtimeMs': 1700000000000,
  'durationMs': 180000,
  'title': 'T$id',
  'artist': null,
  'album': 'A',
  'mimeType': 'audio/mpeg',
  'isMusic': true,
  'isAudiobook': false,
  'isPodcast': false,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const methods = MethodChannel(MediaStorePlatform.methodChannelName);

  void mock(Future<Object?> Function(MethodCall call) handler) {
    messenger.setMockMethodCallHandler(methods, handler);
    addTearDown(() => messenger.setMockMethodCallHandler(methods, null));
  }

  group('MediaStoreRow.fromMap', () {
    test('maps every field', () {
      final r = MediaStoreRow.fromMap({..._row(5), 'isAudiobook': true, 'isPodcast': true})!;
      expect(r.id, 5);
      expect(r.isMusic, isTrue);
      expect(r.isAudiobook, isTrue);
      expect(r.isPodcast, isTrue);
      final e = r.entry;
      expect(e.path, '/storage/emulated/0/Music/5.mp3');
      expect(e.size, 1005);
      expect(e.mtimeMs, 1700000000000);
      expect(e.durationMs, 180000);
      expect(e.title, 'T5');
      expect(e.artist, isNull);
      expect(e.album, 'A');
      expect(e.mimeType, 'audio/mpeg');
    });

    test('defaults and rejects', () {
      final r = MediaStoreRow.fromMap({'path': '/x.ogg', 'size': 12.0, 'title': ''})!;
      expect(r.id, 0);
      expect(r.entry.size, 12);
      expect(r.entry.mtimeMs, 0);
      expect(r.entry.title, isNull);
      expect(r.isMusic, isFalse);
      expect(MediaStoreRow.fromMap(null), isNull);
      expect(MediaStoreRow.fromMap({'path': ''}), isNull);
      expect(MediaStoreRow.fromMap({'path': 3}), isNull);
    });
  });

  group('MediaStorePage.fromMap', () {
    test('parses rows and skips bad ones', () {
      final p = MediaStorePage.fromMap({
        'rows': [_row(1), 'junk', _row(2)],
        'lastId': 2,
        'hasMore': true,
      });
      expect(p.rows.map((r) => r.id), [1, 2]);
      expect(p.lastId, 2);
      expect(p.hasMore, isTrue);
    });

    test('malformed input', () {
      final p = MediaStorePage.fromMap(null, afterId: 7);
      expect(p.rows, isEmpty);
      expect(p.lastId, 7);
      expect(p.hasMore, isFalse);
      final q = MediaStorePage.fromMap({'rows': 'x', 'lastId': 'y'}, afterId: 3);
      expect(q.rows, isEmpty);
      expect(q.lastId, 3);
    });
  });

  group('MediaStorePlatform', () {
    test('listAudio pages through _id order', () async {
      final calls = <Object?>[];
      mock((call) async {
        expect(call.method, 'queryAudio');
        calls.add(call.arguments);
        final after = (call.arguments as Map)['afterId'] as int;
        if (after == 0)
          return {
            'rows': [_row(1), _row(2)],
            'lastId': 2,
            'hasMore': true,
          };
        if (after == 2)
          return {
            'rows': [_row(3)],
            'lastId': 3,
            'hasMore': false,
          };
        fail('unexpected afterId $after');
      });
      final entries = await MediaStorePlatform(pageSize: 2).listAudio();
      expect(entries, everyElement(isA<MediaStoreEntry>()));
      expect(entries.map((e) => e.path), [
        '/storage/emulated/0/Music/1.mp3',
        '/storage/emulated/0/Music/2.mp3',
        '/storage/emulated/0/Music/3.mp3',
      ]);
      expect(calls, [
        {'afterId': 0, 'pageSize': 2},
        {'afterId': 2, 'pageSize': 2},
      ]);
    });

    test('stops when a page does not advance', () async {
      var n = 0;
      mock((call) async {
        n++;
        return {
          'rows': [_row(9)],
          'lastId': 0,
          'hasMore': true,
        };
      });
      final rows = await MediaStorePlatform().listRows();
      expect(rows, hasLength(1));
      expect(n, 1);
    });

    test('queryPage passes an explicit page size; null result is an empty page', () async {
      Object? args;
      mock((call) async {
        args = call.arguments;
        return null;
      });
      final page = await MediaStorePlatform().queryPage(afterId: 40, pageSize: 10);
      expect(args, {'afterId': 40, 'pageSize': 10});
      expect(page.rows, isEmpty);
      expect(page.lastId, 40);
      expect(page.hasMore, isFalse);
    });

    test('permission errors surface as PlatformException', () async {
      mock((call) async => throw PlatformException(code: 'permission', message: 'denied'));
      expect(
        MediaStorePlatform().listAudio(),
        throwsA(isA<PlatformException>().having((e) => e.code, 'code', 'permission')),
      );
    });

    test('changes stream maps ContentObserver events to void', () async {
      const name = MediaStorePlatform.changesChannelName;
      final log = <String>[];
      messenger.setMockMethodCallHandler(const MethodChannel(name), (call) async {
        log.add(call.method);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(const MethodChannel(name), null));

      final platform = MediaStorePlatform();
      expect(identical(platform.changes, platform.changes), isTrue);
      var count = 0;
      final sub = platform.changes.listen((_) => count++);
      await pumpEventQueue();
      for (var i = 0; i < 3; i++) {
        await messenger.handlePlatformMessage(name, _codec.encodeSuccessEnvelope(null), (_) {});
      }
      await pumpEventQueue();
      expect(count, 3);
      await sub.cancel();
      await pumpEventQueue();
      expect(log, ['listen', 'cancel']);
    });

    test('accepts injected channels', () {
      final p = MediaStorePlatform(methods: const MethodChannel('m'), changeChannel: const EventChannel('e'));
      expect(p.changes, isA<Stream<void>>());
      expect(p.pageSize, 2000);
    });
  });
}
