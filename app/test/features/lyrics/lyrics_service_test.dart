import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/lyrics.dart';
import 'package:oxwald_app/features/lyrics/data/io_ports.dart';
import 'package:oxwald_app/features/lyrics/logic/lyrics_service.dart';
import 'package:oxwald_core/oxwald_core.dart';

class FakeFiles implements LyricsFiles {
  final Map<String, String> store = {};
  final List<String> reads = [];
  bool failWrite = false;

  @override
  Future<String?> readText(String path) async {
    reads.add(path);
    return store[path];
  }

  @override
  Future<bool> writeText(String path, String content) async {
    if (failWrite) return false;
    store[path] = content;
    return true;
  }
}

class FakeHttp implements HttpGetPort {
  final List<Uri> requests = [];
  final List<Map<String, String>> sentHeaders = [];
  final Map<String, HttpResponse> byPath = {};
  bool throws = false;

  @override
  Future<HttpResponse> get(Uri uri, {Map<String, String> headers = const {}}) async {
    requests.add(uri);
    sentHeaders.add(headers);
    if (throws) throw const SocketException('down');
    return byPath[uri.path] ?? const HttpResponse(404, '{}');
  }
}

class FakeKv implements LyricsKv {
  final Map<String, String> m = {};
  @override
  Future<String?> get(String key) async => m[key];
  @override
  Future<void> set(String key, String value) async => m[key] = value;
}

Track track({String path = '/Music/a/song.mp3', String album = 'Alb', int durationMs = 200000}) => Track(
  id: 1,
  path: path,
  size: 1,
  mtime: 0,
  durationMs: durationMs,
  title: 'Song',
  artist: 'Art',
  album: album,
  addedAt: 0,
);

void main() {
  late FakeFiles files;
  late FakeHttp http;
  late EmbeddedLyrics? emb;
  late bool online;
  late bool auto;
  late DateTime now;
  FakeKv? kv;
  late LyricsService svc;

  LyricsService make() => LyricsService(
    embedded: (p) async => emb,
    files: files,
    http: http,
    isOnline: () async => online,
    autoOnWifi: () async => auto,
    kv: kv,
    now: () => now,
  );

  setUp(() {
    files = FakeFiles();
    http = FakeHttp();
    emb = null;
    online = true;
    auto = false;
    now = DateTime(2026, 10, 29);
    kv = null;
    svc = make();
  });

  const lrcBody = '{"syncedLyrics":"[00:01.00]hi\\n[00:02.00]there","plainLyrics":"hi\\nthere"}';

  test('sidecarPath', () {
    expect(LyricsService.sidecarPath('/a/b/song.mp3'), '/a/b/song.lrc');
    expect(LyricsService.sidecarPath('/a.b/song'), '/a.b/song.lrc');
    expect(LyricsService.sidecarPath('/a/b/song.tar.mp3', 'txt'), '/a/b/song.tar.txt');
  });

  test('embedded wins over sidecar and online', () async {
    emb = (lyrics: '[00:01.00]emb', synced: true);
    files.store['/Music/a/song.lrc'] = '[00:01.00]side';
    final r = await svc.resolve(track(), userInitiated: true);
    expect(r.status, LyricsLookupStatus.found);
    expect(r.result!.source, LyricsSource.embedded);
    expect(r.result!.lyrics.synced!.single.text, 'emb');
    expect(files.reads, isEmpty);
    expect(http.requests, isEmpty);
  });

  test('embedded plain text and throwing reader fall through', () async {
    emb = (lyrics: 'just words', synced: false);
    expect((await svc.local(track()))!.lyrics.plain, 'just words');
    final bad = LyricsService(
      embedded: (_) async => throw StateError('x'),
      files: files,
      http: http,
      isOnline: () async => false,
      autoOnWifi: () async => false,
    );
    files.store['/Music/a/song.lrc'] = '[00:01.00]side';
    expect((await bad.local(track()))!.source, LyricsSource.sidecar);
  });

  test('sidecar is second, .lrc before .txt, blank files skipped', () async {
    files.store['/Music/a/song.lrc'] = '   ';
    files.store['/Music/a/song.txt'] = 'plain from txt';
    emb = (lyrics: '  ', synced: false);
    final r = await svc.local(track());
    expect(r!.source, LyricsSource.sidecar);
    expect(r.lyrics.plain, 'plain from txt');
    files.store['/Music/a/song.lrc'] = '[00:01.00]x';
    expect((await svc.local(track()))!.lyrics.isSynced, isTrue);
    expect(http.requests, isEmpty);
  });

  test('online is third, saved as .lrc, found offline afterwards', () async {
    auto = true;
    http.byPath['/api/get'] = const HttpResponse(200, lrcBody);
    final r = await svc.resolve(track());
    expect(r.status, LyricsLookupStatus.found);
    expect(r.result!.source, LyricsSource.lrclib);
    expect(r.result!.savedAsLrc, isTrue);
    expect(files.store['/Music/a/song.lrc'], '[00:01.00]hi\n[00:02.00]there');
    final q = http.requests.single.queryParameters;
    expect(http.requests.single.host, 'lrclib.net');
    expect(q, {'artist_name': 'Art', 'track_name': 'Song', 'album_name': 'Alb', 'duration': '200'});
    expect(http.sentHeaders.single['User-Agent'], LyricsService.userAgent);
    online = false;
    expect((await svc.resolve(track())).result!.source, LyricsSource.sidecar);
  });

  test('saving failure reflected; plain-only response; album/duration omitted', () async {
    files.failWrite = true;
    http.byPath['/api/get'] = HttpResponse(200, jsonEncode({'plainLyrics': 'words', 'syncedLyrics': null}));
    final r = await svc.resolve(track(album: '', durationMs: 0), userInitiated: true);
    expect(r.result!.savedAsLrc, isFalse);
    expect(r.result!.lyrics.plain, 'words');
    expect(http.requests.single.queryParameters.keys, ['artist_name', 'track_name']);
  });

  test('not allowed: offline, or automatic without Wi-Fi setting', () async {
    online = false;
    expect((await svc.resolve(track(), userInitiated: true)).status, LyricsLookupStatus.skipped);
    expect(await svc.onlineLookupAllowed(), isFalse);
    online = true;
    expect(await svc.onlineLookupAllowed(), isTrue);
    auto = false;
    expect((await svc.resolve(track())).status, LyricsLookupStatus.skipped);
    expect(http.requests, isEmpty);
  });

  test('falls back to /api/search choosing synced close-duration record', () async {
    http.byPath['/api/search'] = HttpResponse(
      200,
      jsonEncode([
        {'duration': 300, 'syncedLyrics': '[00:01.00]far', 'plainLyrics': ''},
        {'duration': 201, 'syncedLyrics': '', 'plainLyrics': 'close plain'},
        {'duration': 200, 'syncedLyrics': '[00:01.00]best', 'plainLyrics': 'best'},
        {'duration': 200, 'syncedLyrics': '', 'plainLyrics': ''},
        'junk',
      ]),
    );
    final r = await svc.resolve(track(), userInitiated: true);
    expect(r.result!.lyrics.synced!.single.text, 'best');
    expect(http.requests.map((u) => u.path), ['/api/get', '/api/search']);
  });

  test('negative result cached 7 days (memory), manual search bypasses', () async {
    auto = true;
    expect((await svc.resolve(track())).status, LyricsLookupStatus.notFound);
    expect(http.requests, hasLength(2));
    expect((await svc.resolve(track())).status, LyricsLookupStatus.notFound);
    expect(http.requests, hasLength(2));
    now = now.add(const Duration(days: 6));
    await svc.resolve(track());
    expect(http.requests, hasLength(2));
    await svc.resolve(track(), userInitiated: true);
    expect(http.requests, hasLength(4));
    now = now.add(const Duration(days: 8));
    await svc.resolve(track());
    expect(http.requests, hasLength(6));
  });

  test('negative cache persists through kv', () async {
    auto = true;
    kv = FakeKv();
    svc = make();
    await svc.resolve(track());
    expect(kv!.m, isNotEmpty);
    final other = make();
    expect((await other.resolve(track())).status, LyricsLookupStatus.notFound);
    expect(http.requests, hasLength(2));
    kv!.m.updateAll((k, v) => 'bad');
    final third = make();
    await third.resolve(track());
    expect(http.requests, hasLength(4));
  });

  test('empty search results and empty bodies are negative', () async {
    http.byPath['/api/get'] = const HttpResponse(200, '{"instrumental":true,"plainLyrics":"","syncedLyrics":""}');
    expect((await svc.resolve(track(), userInitiated: true)).status, LyricsLookupStatus.notFound);
    http.byPath['/api/get'] = const HttpResponse(200, '[]');
    http.byPath['/api/search'] = const HttpResponse(200, '{"not":"list"}');
    expect((await svc.resolve(track(), userInitiated: true)).status, LyricsLookupStatus.notFound);
  });

  test('network and server errors fail without caching', () async {
    auto = true;
    http.throws = true;
    expect((await svc.resolve(track())).status, LyricsLookupStatus.failed);
    http.throws = false;
    http.byPath['/api/get'] = const HttpResponse(500, '');
    expect((await svc.resolve(track())).status, LyricsLookupStatus.failed);
    http.byPath['/api/get'] = const HttpResponse(404, '');
    http.byPath['/api/search'] = const HttpResponse(503, '');
    expect((await svc.resolve(track())).status, LyricsLookupStatus.failed);
    http.byPath['/api/search'] = const HttpResponse(404, '');
    expect((await svc.resolve(track())).status, LyricsLookupStatus.notFound);
  });

  test('NoLyricsRepository', () async {
    const r = NoLyricsRepository();
    expect(await r.local(track()), isNull);
    expect((await r.resolve(track())).status, LyricsLookupStatus.skipped);
    expect(await r.onlineLookupAllowed(), isFalse);
    expect(const LyricLine(1, 'a').hashCode, const LyricLine(1, 'a').hashCode);
    expect(const LyricLine(1, 'a').toString(), contains('a'));
  });

  group('io ports', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('lyr'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('files read/write', () async {
      const f = IoLyricsFiles();
      final p = '${dir.path}/x.lrc';
      expect(await f.readText(p), isNull);
      expect(await f.writeText(p, 'привет'), isTrue);
      expect(await f.readText(p), 'привет');
      expect(await f.writeText('${dir.path}/nope/x.lrc', 'a'), isFalse);
      Directory('${dir.path}/d').createSync();
      expect(await f.readText('${dir.path}/d'), isNull);
    });

    test('http get against a local server', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((req) {
        req.response
          ..statusCode = 200
          ..write('ua=${req.headers.value('user-agent')}');
        req.response.close();
      });
      final res = await const IoHttpGet().get(
        Uri.parse('http://127.0.0.1:${server.port}/x'),
        headers: {'User-Agent': 'T/1'},
      );
      expect(res.status, 200);
      expect(res.body, 'ua=T/1');
      await expectLater(const IoHttpGet().get(Uri.parse('http://127.0.0.1:1/')), throwsA(anything));
    });
  });
}
