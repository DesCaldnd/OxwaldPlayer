import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_library/oxwald_library.dart';
import 'package:oxwald_platform/oxwald_platform.dart';

Map<String, Object?> _tags(String title, {Map<String, Object?> extra = const {}}) => {
  'title': title,
  'artist': 'Artist',
  'albumArtist': 'AA',
  'album': 'Album',
  'year': 2004,
  'genre': 'Rock',
  'trackNo': 3,
  'discNo': 1,
  'durationMs': 2000,
  'bitrate': 320,
  'sampleRate': 44100,
  'codec': 'alac',
  'hasEmbeddedCover': true,
  'chapters': [
    {'title': 'One', 'startMs': 0, 'endMs': 1000},
    {'title': 'Two', 'startMs': 1000, 'endMs': null},
  ],
  'drmProtected': false,
  'lyrics': '[00:01.00]x',
  'lyricsSynced': true,
  'rgTrackGain': -6.5,
  'rgAlbumGain': 2,
  'rgTrackPeak': 0.988,
  'rgAlbumPeak': null,
  'source': 'jaudiotagger',
  ...extra,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel(TagReaderPlatform.channelName);

  final calls = <MethodCall>[];
  Object? Function(MethodCall) reply = (_) => null;

  /// Native side: every path ending in `.bad` fails, others succeed with the file name as title.
  Object? fakeNative(MethodCall call) {
    final paths = ((call.arguments as Map)['paths'] as List).cast<String>();
    return [
      for (final p in paths)
        p.endsWith('.bad') ? {'path': p, 'error': 'Not a file: $p'} : {'path': p, 'tags': _tags(p.split('/').last)},
    ];
  }

  setUp(() {
    calls.clear();
    reply = fakeNative;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return reply(call);
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  group('NativeTags', () {
    test('fromMap parses every field and converts to TagData', () {
      final t = NativeTags.fromMap(_tags('Song'));
      expect(t.title, 'Song');
      expect(t.lyrics, '[00:01.00]x');
      expect(t.lyricsSynced, isTrue);
      expect(t.source, TagSource.jaudiotagger);
      final d = t.toTagData();
      expect(d.title, 'Song');
      expect(d.artist, 'Artist');
      expect(d.albumArtist, 'AA');
      expect(d.album, 'Album');
      expect(d.year, 2004);
      expect(d.genre, 'Rock');
      expect(d.trackNo, 3);
      expect(d.discNo, 1);
      expect(d.durationMs, 2000);
      expect(d.bitrate, 320);
      expect(d.sampleRate, 44100);
      expect(d.codec, 'alac');
      expect(d.hasEmbeddedCover, isTrue);
      expect(d.drmProtected, isFalse);
      expect(d.rgTrackGain, -6.5);
      expect(d.rgAlbumGain, 2.0);
      expect(d.rgTrackPeak, 0.988);
      expect(d.rgAlbumPeak, isNull);
      expect(d.chapters, const [
        EmbeddedChapter(title: 'One', startMs: 0, endMs: 1000),
        EmbeddedChapter(title: 'Two', startMs: 1000),
      ]);
    });

    test('defaults for missing or malformed fields', () {
      final t = NativeTags.fromMap({
        'title': 5,
        'year': 'x',
        'durationMs': 1.9,
        'codec': '',
        'lyrics': '',
        'chapters': [
          'junk',
          {'title': 'no start'},
          {'startMs': 5},
        ],
        'source': 'alien',
        'drmProtected': true,
      });
      expect(t.title, '');
      expect(t.year, isNull);
      expect(t.durationMs, 1);
      expect(t.codec, isNull);
      expect(t.lyrics, isNull);
      expect(t.chapters, const [EmbeddedChapter(title: '', startMs: 5)]);
      expect(t.source, TagSource.path);
      expect(t.drmProtected, isTrue);
      expect(NativeTags.fromMap(const {}).chapters, isEmpty);
      expect(NativeTags.fromMap(const {}).durationMs, 0);
      expect(NativeTags.fromMap(const {'source': 'retriever'}).source, TagSource.retriever);
    });
  });

  group('TagReadResult', () {
    test('success, failure, malformed', () {
      final ok = TagReadResult.fromMap({'path': '/a', 'tags': _tags('a')}, '/x');
      expect(ok.ok, isTrue);
      expect(ok.path, '/a');
      final err = TagReadResult.fromMap({'path': '/b', 'error': 'boom'}, '/x');
      expect(err.ok, isFalse);
      expect(err.error, 'boom');
      final weird = TagReadResult.fromMap({'path': 1}, '/x');
      expect(weird.path, '/x');
      expect(weird.error, 'unknown error');
      expect(TagReadResult.fromMap('junk', '/y').error, 'malformed result');
    });

    test('exception toString', () {
      expect(const TagReadException('/a', 'm').toString(), 'TagReadException(/a: m)');
    });
  });

  group('TagReaderPlatform', () {
    test('read returns TagData via one call', () async {
      final d = await TagReaderPlatform().read('/m/song.mp3');
      expect(d, isA<TagData>());
      expect(d.title, 'song.mp3');
      expect(calls.single.method, 'readTags');
      expect(calls.single.arguments, {
        'paths': ['/m/song.mp3'],
      });
    });

    test('concurrent reads in one turn are coalesced into one batch', () async {
      final reader = TagReaderPlatform();
      final results = await Future.wait([for (var i = 0; i < 4; i++) reader.readFull('/m/$i.flac')]);
      expect(results.map((t) => t.title), ['0.flac', '1.flac', '2.flac', '3.flac']);
      expect(calls, hasLength(1));
      expect((calls.single.arguments as Map)['paths'], hasLength(4));
    });

    test('coalesced batches respect maxBatch', () async {
      final reader = TagReaderPlatform(maxBatch: 2);
      final results = await Future.wait([for (var i = 0; i < 5; i++) reader.readFull('/m/$i.ogg')]);
      expect(results, hasLength(5));
      expect(calls.map((c) => ((c.arguments as Map)['paths'] as List).length), [2, 2, 1]);
    });

    test('per-path errors fail only that read', () async {
      final reader = TagReaderPlatform();
      final good = reader.read('/m/a.mp3');
      final bad = reader.read('/m/gone.bad');
      expect(
        bad,
        throwsA(
          isA<TagReadException>()
              .having((e) => e.path, 'path', '/m/gone.bad')
              .having((e) => e.message, 'message', contains('Not a file')),
        ),
      );
      expect((await good).title, 'a.mp3');
      await pumpEventQueue();
      expect(calls, hasLength(1));
    });

    test('channel failure fails the whole batch with TagReadException', () async {
      reply = (_) => throw PlatformException(code: 'boom');
      final reader = TagReaderPlatform();
      final a = reader.read('/a.mp3');
      final b = reader.read('/b.mp3');
      await expectLater(a, throwsA(isA<TagReadException>().having((e) => e.path, 'path', '/a.mp3')));
      await expectLater(b, throwsA(isA<TagReadException>().having((e) => e.path, 'path', '/b.mp3')));
    });

    test('reads after a flush start a new batch', () async {
      final reader = TagReaderPlatform();
      await reader.read('/1.mp3');
      await reader.read('/2.mp3');
      expect(calls, hasLength(2));
    });

    test('readBatch keeps order and duplicates, splits by maxBatch', () async {
      final reader = TagReaderPlatform(maxBatch: 3);
      final r = await reader.readBatch(['/a.mp3', '/b.bad', '/a.mp3', '/c.mp3']);
      expect(r.map((x) => x.path), ['/a.mp3', '/b.bad', '/a.mp3', '/c.mp3']);
      expect(r.map((x) => x.ok), [true, false, true, true]);
      expect(calls, hasLength(2));
      expect(await reader.readBatch(const []), isEmpty);
      expect(calls, hasLength(2));
    });

    test('readBatch tolerates short or null native replies', () async {
      reply = (_) => [
        {'path': '/a', 'tags': _tags('a')},
      ];
      final r = await TagReaderPlatform().readBatch(['/a', '/b']);
      expect(r[0].ok, isTrue);
      expect(r[1].error, 'no result');
      reply = (_) => null;
      final n = await TagReaderPlatform().readBatch(['/c']);
      expect(n.single.error, 'no result');
    });

    test('extractCover and clearCoverCache', () async {
      reply = (call) => switch (call.method) {
        'extractCover' => '/cache/covers/abc.jpg',
        'clearCoverCache' => 7,
        _ => null,
      };
      final reader = TagReaderPlatform(channel: channel);
      expect(await reader.extractCover('/a.mp3'), '/cache/covers/abc.jpg');
      expect(calls.last.arguments, {'path': '/a.mp3', 'maxPx': 512});
      await reader.extractCover('/b.flac', maxPx: 256);
      expect(calls.last.arguments, {'path': '/b.flac', 'maxPx': 256});
      expect(await reader.clearCoverCache(), 7);
      reply = (_) => null;
      expect(await reader.extractCover('/none.mp3'), isNull);
      expect(await reader.clearCoverCache(), 0);
    });

    test('implements TagReaderPort', () {
      expect(TagReaderPlatform(), isA<TagReaderPort>());
      expect(TagReaderPlatform().maxBatch, 64);
    });
  });
}
