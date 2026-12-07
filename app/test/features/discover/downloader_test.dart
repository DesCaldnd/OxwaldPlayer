import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/discover.dart';
import 'package:oxwald_app/features/discover/data/io_ports.dart';
import 'package:oxwald_app/integration/discover/platform_discover_downloader.dart';
import 'package:oxwald_platform/oxwald_platform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('IoDiscoverDownloader.splitMediaStorePath', () {
    test('strips /storage/emulated/<n>/ and /sdcard/ prefixes', () {
      expect(
        IoDiscoverDownloader.splitMediaStorePath(
          '/storage/emulated/0/Music/OxwaldPlayer/Artist/Album/01 - Track.mp3',
        ),
        (relativeDir: 'Music/OxwaldPlayer/Artist/Album', fileName: '01 - Track.mp3'),
      );
      expect(
        IoDiscoverDownloader.splitMediaStorePath('/sdcard/Music/OxwaldPlayer/A/Singles/Song.flac'),
        (relativeDir: 'Music/OxwaldPlayer/A/Singles', fileName: 'Song.flac'),
      );
    });

    test('handles custom roots containing /Music/ or relative paths', () {
      expect(
        IoDiscoverDownloader.splitMediaStorePath('/mnt/ext/Music/OxwaldPlayer/A/B/c.mp3'),
        (relativeDir: 'Music/OxwaldPlayer/A/B', fileName: 'c.mp3'),
      );
      expect(
        IoDiscoverDownloader.splitMediaStorePath('Music/OxwaldPlayer/A/B/c.mp3'),
        (relativeDir: 'Music/OxwaldPlayer/A/B', fileName: 'c.mp3'),
      );
      expect(
        IoDiscoverDownloader.splitMediaStorePath('song.mp3'),
        (relativeDir: 'Music/OxwaldPlayer', fileName: 'song.mp3'),
      );
    });
  });

  group('IoDiscoverDownloader with commit callback (Scoped Storage)', () {
    late HttpServer server;
    late Uri base;
    HttpOverrides? previousHttpOverrides;

    setUp(() async {
      // TestWidgetsFlutterBinding installs an HttpOverrides that returns 400 for all requests.
      // Disable it for loopback HttpServer tests.
      previousHttpOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      base = Uri.parse('http://${server.address.host}:${server.port}');
      unawaited(
        server.forEach((req) async {
          switch (req.uri.path) {
            case '/file':
              req.response
                ..contentLength = 4096
                ..add(List<int>.filled(4096, 42));
            case '/redirect':
              req.response
                ..statusCode = HttpStatus.found
                ..headers.set(HttpHeaders.locationHeader, '/file');
            case '/error':
              req.response.statusCode = HttpStatus.internalServerError;
            case '/abort':
              final socket = await req.response.detachSocket(writeHeaders: false);
              socket.write('HTTP/1.1 200 OK\r\nContent-Length: 100\r\n\r\nabc');
              await socket.flush();
              socket.destroy();
              return;
          }
          await req.response.close();
        }),
      );
    });

    tearDown(() async {
      await server.close(force: true);
      HttpOverrides.global = previousHttpOverrides;
    });

    test('downloads to temp, follows redirects, reports progress, commits and cleans up temp file', () async {
      final tempDir = Directory.systemTemp.createTempSync('oxwald_dl_commit_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      String? capturedSource;
      String? capturedDir;
      String? capturedName;
      int? capturedBytes;
      final progress = <(int, int?)>[];

      final downloader = IoDiscoverDownloader(
        tempDir: tempDir,
        commit: ({required sourcePath, required relativeDir, required fileName}) async {
          capturedSource = sourcePath;
          capturedDir = relativeDir;
          capturedName = fileName;
          capturedBytes = File(sourcePath).lengthSync();
          return '/storage/emulated/0/$relativeDir/$fileName';
        },
      );

      await downloader.download(
        base.replace(path: '/redirect'),
        '/storage/emulated/0/Music/OxwaldPlayer/Artist/Album/01 - Song.mp3',
        onProgress: (r, t) => progress.add((r, t)),
      );

      expect(capturedSource, isNotNull);
      expect(capturedDir, 'Music/OxwaldPlayer/Artist/Album');
      expect(capturedName, '01 - Song.mp3');
      expect(capturedBytes, 4096);
      expect(progress, isNotEmpty);
      expect(progress.last, (4096, 4096));
      expect(File(capturedSource!).existsSync(), isFalse, reason: 'temp file must be deleted after commit');
      expect(tempDir.listSync(), isEmpty);
    });

    test('cleans up temp file on HTTP error, stream abort, and commit failure', () async {
      final tempDir = Directory.systemTemp.createTempSync('oxwald_dl_fail_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      var commitCalled = false;
      final httpErrDownloader = IoDiscoverDownloader(
        tempDir: tempDir,
        commit: ({required sourcePath, required relativeDir, required fileName}) async {
          commitCalled = true;
          return null;
        },
      );

      await expectLater(
        httpErrDownloader.download(base.replace(path: '/error'), '/storage/emulated/0/Music/OxwaldPlayer/a/b/c.mp3'),
        throwsA(isA<DiscoverException>()),
      );
      expect(commitCalled, isFalse);
      expect(tempDir.listSync(), isEmpty);

      await expectLater(
        httpErrDownloader.download(base.replace(path: '/abort'), '/storage/emulated/0/Music/OxwaldPlayer/a/b/c.mp3'),
        throwsA(isA<DiscoverException>()),
      );
      expect(commitCalled, isFalse);
      expect(tempDir.listSync(), isEmpty);

      String? failedTempPath;
      final commitErrDownloader = IoDiscoverDownloader(
        tempDir: tempDir,
        commit: ({required sourcePath, required relativeDir, required fileName}) async {
          failedTempPath = sourcePath;
          throw PlatformException(code: 'failed', message: 'MediaStore insert failed');
        },
      );

      await expectLater(
        commitErrDownloader.download(base.replace(path: '/file'), '/storage/emulated/0/Music/OxwaldPlayer/a/b/c.mp3'),
        throwsA(isA<DiscoverException>()),
      );
      expect(failedTempPath, isNotNull);
      expect(File(failedTempPath!).existsSync(), isFalse);
      expect(tempDir.listSync(), isEmpty);
    });

    test('PlatformDiscoverDownloader calls MediaFilesPlatform.saveDownloadedAudio when useMediaStore is true', () async {
      final tempDir = Directory.systemTemp.createTempSync('oxwald_dl_platform_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const channel = MethodChannel(MediaFilesPlatform.channelName);
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        final args = call.arguments as Map<Object?, Object?>;
        expect(File(args['sourcePath'] as String).lengthSync(), 4096);
        return '/storage/emulated/0/${args['relativeDir']}/${args['fileName']}';
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final downloader = PlatformDiscoverDownloader(
        MediaFilesPlatform(channel: channel),
        tempDir: tempDir,
        useMediaStore: true,
      );

      await downloader.download(
        base.replace(path: '/file'),
        '/storage/emulated/0/Music/OxwaldPlayer/Band/LP/02 - Track.mp3',
      );

      expect(calls, hasLength(1));
      expect(calls.single.method, 'saveDownloadedAudio');
      final args = calls.single.arguments as Map<Object?, Object?>;
      expect(args['relativeDir'], 'Music/OxwaldPlayer/Band/LP');
      expect(args['fileName'], '02 - Track.mp3');
      expect(tempDir.listSync(), isEmpty);
    });
  });
}
