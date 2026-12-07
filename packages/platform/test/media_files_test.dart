import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_platform/oxwald_platform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel(MediaFilesPlatform.channelName);
  final calls = <MethodCall>[];
  Object? Function(MethodCall) reply = (_) => null;

  /// Native side: `.bad` → unsupported, `.no` → declined, `/gone` → not found, others ok.
  Object? fakeNative(MethodCall call) {
    final args = call.arguments as Map;
    final paths = call.method == 'writeTags'
        ? [for (final e in args['edits'] as List) (e as Map)['path'] as String]
        : (args['paths'] as List).cast<String>();
    if (call.method == 'resolveUris') {
      return {for (final (i, p) in paths.indexed) p: 'content://media/external/audio/media/$i'};
    }
    return [
      for (final p in paths)
        if (p.endsWith('.bad'))
          {'path': p, 'ok': false, 'code': 'unsupported', 'error': 'Tag writing is not supported'}
        else if (p.endsWith('.no'))
          {'path': p, 'ok': false, 'code': 'declined', 'error': 'Declined by the user'}
        else if (p.startsWith('/gone'))
          {'path': p, 'ok': false, 'code': 'not_found', 'error': 'Not a file'}
        else
          {'path': p, 'ok': true},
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

  group('TagEdit', () {
    test('toMap: fields, removals, cover set / remove / keep', () {
      final cover = Uint8List.fromList([0xFF, 0xD8]);
      final e = TagEdit(
        '/a.mp3',
        fields: {
          TagField.title: 'T',
          TagField.artist: 'A',
          TagField.albumArtist: null,
          TagField.album: 'Al',
          TagField.year: 1999,
          TagField.genre: 'Jazz',
          TagField.trackNo: 3,
          TagField.discNo: null,
        },
        cover: CoverEdit.set(cover),
      );
      expect(e.toMap(), {
        'path': '/a.mp3',
        'fields': {
          'title': 'T',
          'artist': 'A',
          'albumArtist': null,
          'album': 'Al',
          'year': 1999,
          'genre': 'Jazz',
          'trackNo': 3,
          'discNo': null,
        },
        'cover': cover,
      });
      expect(TagEdit('/b', cover: CoverEdit.remove).toMap(), {'path': '/b', 'fields': {}, 'removeCover': true});
      final keep = TagEdit('/c');
      expect(keep.toMap(), {'path': '/c', 'fields': {}});
      expect(keep.cover, same(CoverEdit.keep));
      expect(() => keep.fields[TagField.title] = 'x', throwsUnsupportedError);
    });

    test('rejects values of the wrong type', () {
      expect(() => TagEdit('/a', fields: {TagField.year: '1999'}), throwsArgumentError);
      expect(() => TagEdit('/a', fields: {TagField.title: 5}), throwsArgumentError);
      expect(TagField.trackNo.numeric, isTrue);
      expect(TagField.genre.numeric, isFalse);
    });
  });

  group('FileOpResult', () {
    test('fromMap', () {
      expect(FileOpResult.fromMap({'path': '/a', 'ok': true}, '/x').ok, isTrue);
      final f = FileOpResult.fromMap({'path': '/a', 'ok': false, 'code': 'declined', 'error': 'no'}, '/x');
      expect(f.ok, isFalse);
      expect(f.error, FileOpError.declined);
      expect(f.message, 'no');
      expect(f.toString(), 'FileOpResult(/a: declined, no)');
      expect(const FileOpResult.ok('/b').toString(), 'FileOpResult(/b: ok)');
      final weird = FileOpResult.fromMap({'path': 3, 'code': 'alien'}, '/x');
      expect(weird.path, '/x');
      expect(weird.error, FileOpError.failed);
      expect(weird.message, 'unknown error');
      expect(FileOpResult.fromMap('junk', '/y').message, 'malformed result');
      expect(FileOpError.fromWire('not_found'), FileOpError.notFound);
      expect(FileOpError.fromWire('unsupported'), FileOpError.unsupported);
    });
  });

  group('MediaFilesPlatform', () {
    test('writeTags sends every edit in one call and maps per-file results', () async {
      final files = MediaFilesPlatform();
      final r = await files.writeTags([
        TagEdit('/m/a.mp3', fields: {TagField.title: 'x'}),
        TagEdit('/m/b.bad', fields: {TagField.title: 'y'}),
        TagEdit('/m/c.no', cover: CoverEdit.remove),
        TagEdit('/gone.flac'),
      ]);
      expect(calls.single.method, 'writeTags');
      expect((calls.single.arguments as Map)['edits'], hasLength(4));
      expect(r.map((e) => e.ok), [true, false, false, false]);
      expect(r.map((e) => e.error), [null, FileOpError.unsupported, FileOpError.declined, FileOpError.notFound]);
      expect(await files.writeTags(const []), isEmpty);
      expect(calls, hasLength(1));
    });

    test('short or null replies become failures', () async {
      reply = (_) => [
        {'path': '/a', 'ok': true},
      ];
      final files = MediaFilesPlatform(channel: channel);
      final r = await files.deleteFilesDetailed(['/a', '/b']);
      expect(r[0].ok, isTrue);
      expect(r[1].message, 'no result');
      reply = (_) => null;
      expect((await files.writeTags([TagEdit('/c')])).single.message, 'no result');
    });

    test('whole-batch failures surface as PlatformException', () async {
      reply = (_) => throw PlatformException(code: 'no_activity');
      final files = MediaFilesPlatform();
      await expectLater(files.writeTags([TagEdit('/a')]), throwsA(isA<PlatformException>()));
      await expectLater(files.deleteFilesDetailed(['/a']), throwsA(isA<PlatformException>()));
    });

    test('delete returns the paths that are gone', () async {
      final files = MediaFilesPlatform();
      expect(await files.delete(['/m/a.mp3', '/m/b.no', '/m/c.flac']), {'/m/a.mp3', '/m/c.flac'});
      expect(calls.single.method, 'deleteFiles');
      expect(calls.single.arguments, {
        'paths': ['/m/a.mp3', '/m/b.no', '/m/c.flac'],
      });
      expect(await files.delete(const []), isEmpty);
      expect(calls, hasLength(1));
      reply = (_) => throw PlatformException(code: 'busy');
      expect(await files.delete(['/x']), isEmpty);
    });

    test('resolveUris', () async {
      final files = MediaFilesPlatform();
      expect(await files.resolveUris(['/a', '/b']), {
        '/a': 'content://media/external/audio/media/0',
        '/b': 'content://media/external/audio/media/1',
      });
      expect(await files.resolveUris(const []), isEmpty);
      reply = (_) => null;
      expect(await files.resolveUris(['/c']), isEmpty);
    });

    test('saveDownloadedAudio sends arguments and returns saved path or throws', () async {
      reply = (_) => '/storage/emulated/0/Music/OxwaldPlayer/Artist/Album/01 - Track.mp3';
      final files = MediaFilesPlatform();
      final saved = await files.saveDownloadedAudio(
        sourcePath: '/tmp/dl.part',
        relativeDir: 'Music/OxwaldPlayer/Artist/Album',
        fileName: '01 - Track.mp3',
        mimeType: 'audio/mpeg',
      );
      expect(saved, '/storage/emulated/0/Music/OxwaldPlayer/Artist/Album/01 - Track.mp3');
      expect(calls.single.method, 'saveDownloadedAudio');
      expect(calls.single.arguments, {
        'sourcePath': '/tmp/dl.part',
        'relativeDir': 'Music/OxwaldPlayer/Artist/Album',
        'fileName': '01 - Track.mp3',
        'mimeType': 'audio/mpeg',
      });

      calls.clear();
      await files.saveDownloadedAudio(
        sourcePath: '/tmp/dl2.part',
        relativeDir: 'Music/OxwaldPlayer/A/B',
        fileName: 'song.flac',
      );
      expect(calls.single.arguments, {
        'sourcePath': '/tmp/dl2.part',
        'relativeDir': 'Music/OxwaldPlayer/A/B',
        'fileName': 'song.flac',
      });

      reply = (_) => throw PlatformException(code: 'failed', message: 'disk full');
      await expectLater(
        files.saveDownloadedAudio(sourcePath: '/tmp/x', relativeDir: 'Music', fileName: 'x.mp3'),
        throwsA(isA<PlatformException>()),
      );
    });
  });
}
