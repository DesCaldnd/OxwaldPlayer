// drift is a dependency of oxwald_data (same pub workspace); only the test imports it directly.
// ignore_for_file: depend_on_referenced_packages
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/discover.dart';
import 'package:oxwald_app/features/discover/data/archive_client.dart';
import 'package:oxwald_app/features/discover/data/dao_cache.dart';
import 'package:oxwald_app/features/discover/data/fetcher.dart';
import 'package:oxwald_app/features/discover/data/io_ports.dart';
import 'package:oxwald_app/features/discover/data/jamendo_client.dart';
import 'package:oxwald_app/features/discover/data/listenbrainz_client.dart';
import 'package:oxwald_app/features/discover/data/musicbrainz_client.dart';
import 'package:oxwald_app/features/discover/data/rate_limiter.dart';
import 'package:oxwald_app/features/discover/logic/paths.dart';
import 'package:oxwald_core/oxwald_core.dart' show FakeClock;
import 'package:oxwald_data/oxwald_data.dart';

import 'fixtures.dart';
import 'harness.dart';

void main() {
  group('RateLimiter (fake clock)', () {
    test('spaces calls by the interval and serialises concurrent callers', () async {
      var now = DateTime.utc(2026, 1, 1);
      final sleeps = <Duration>[];
      final limiter = RateLimiter(
        const Duration(seconds: 1),
        now: () => now,
        sleep: (d) async {
          sleeps.add(d);
          now = now.add(d);
        },
      );
      await limiter.acquire(); // first call is immediate
      expect(sleeps, isEmpty);
      await Future.wait([limiter.acquire(), limiter.acquire()]);
      expect(sleeps, [const Duration(seconds: 1), const Duration(seconds: 1)]);
      now = now.add(const Duration(seconds: 5)); // idle longer than the interval: no wait
      await limiter.acquire();
      expect(sleeps.length, 2);
      now = now.add(const Duration(milliseconds: 400));
      await limiter.acquire();
      expect(sleeps.last, const Duration(milliseconds: 600));
    });

    test('defaults use the real clock', () async {
      final l = RateLimiter(const Duration(milliseconds: 5));
      await l.acquire();
      await l.acquire();
    });
  });

  group('MemoryDiscoverCache / DaoDiscoverCache freshness', () {
    test('memory cache honours maxAge but returns stale without it', () async {
      var now = DateTime.utc(2026, 1, 1);
      final c = MemoryDiscoverCache(now: () => now);
      expect(await c.read('k'), isNull);
      await c.write('k', '{}');
      now = now.add(const Duration(days: 6));
      expect(await c.read('k', maxAge: discoverCacheTtl), '{}');
      now = now.add(const Duration(days: 2));
      expect(await c.read('k', maxAge: discoverCacheTtl), isNull);
      expect(await c.read('k'), '{}');
      expect(await MemoryDiscoverCache().read('x'), isNull);
    });

    test('download_cache adapter: fresh vs stale', () async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      final clock = FakeClock(DateTime.utc(2026, 1, 1));
      final db = OxwaldDatabase(NativeDatabase.memory(), clock: clock);
      addTearDown(db.close);
      final c = DaoDiscoverCache(db.downloadCacheDao);
      expect(await c.read('k'), isNull);
      await c.write('k', '[1]');
      clock.advance(const Duration(days: 3));
      expect(await c.read('k', maxAge: discoverCacheTtl), '[1]');
      clock.advance(const Duration(days: 5));
      expect(await c.read('k', maxAge: discoverCacheTtl), isNull);
      expect(await c.read('k'), '[1]');
    });
  });

  group('DiscoverFetcher', () {
    final url = Uri.https('api.jamendo.com', '/v3.0/tracks/', {'client_id': 'SECRET', 'artist_name': 'A'});

    test('cache key drops the client id', () {
      expect(DiscoverFetcher.cacheKey(url), isNot(contains('SECRET')));
      expect(DiscoverFetcher.cacheKey(url), contains('artist_name=A'));
      expect(DiscoverFetcher.cacheKey(Uri.https('a.b', '/x')), 'discover:https://a.b/x');
    });

    test('second call is served from the cache, request carries the User-Agent', () async {
      final http = FakeDiscoverHttp()..onPath('tracks', '{"a":1}');
      final f = DiscoverFetcher(http: http, cache: MemoryDiscoverCache());
      expect(await f.getJson(url), {'a': 1});
      expect(await f.getJson(url), {'a': 1});
      expect(http.requests, hasLength(1));
      expect(
        http.requests.single.headers['User-Agent'],
        'OxwaldPlayer/0.1 ( https://github.com/DesCaldnd/OxwaldPlayer )',
      );
      expect(f.failures, 0);
    });

    test('stale cache answers when offline; failures counted; no cache throws', () async {
      var now = DateTime.utc(2026, 1, 1);
      final cache = MemoryDiscoverCache(now: () => now);
      final http = FakeDiscoverHttp()..onPath('tracks', '{"a":1}');
      final f = DiscoverFetcher(http: http, cache: cache);
      await f.getJson(url);
      now = now.add(const Duration(days: 30));
      http.offline = true;
      expect(await f.getJson(url), {'a': 1});
      expect(f.failures, 1);
      f.resetFailures();
      expect(f.failures, 0);
      await expectLater(f.getJson(Uri.https('x.y', '/never')), throwsA(isA<DiscoverException>()));
    });

    test('HTTP errors and bad JSON fall back to cache or throw', () async {
      final http = FakeDiscoverHttp()
        ..onPath('err', 'oops', status: 503)
        ..onPath('bad', '<html>');
      final f = DiscoverFetcher(http: http, cache: MemoryDiscoverCache());
      await expectLater(f.getJson(Uri.https('h', '/err')), throwsA(isA<DiscoverException>()));
      await expectLater(f.getJson(Uri.https('h', '/bad')), throwsA(isA<DiscoverException>()));
      expect(f.failures, 2);
    });

    test('corrupt cached text is ignored and refetched', () async {
      final cache = MemoryDiscoverCache();
      await cache.write(DiscoverFetcher.cacheKey(url), 'not json');
      final http = FakeDiscoverHttp()..onPath('tracks', '[2]');
      final f = DiscoverFetcher(http: http, cache: cache);
      expect(await f.getJson(url), [2]);
    });

    test('limiter is acquired only for network requests', () async {
      var acquired = 0;
      final limiter = RateLimiter(Duration.zero, sleep: (_) async => acquired += 100);
      final http = FakeDiscoverHttp()..onPath('tracks', '1');
      final f = DiscoverFetcher(http: http, cache: MemoryDiscoverCache());
      await f.getJson(url, limiter: limiter);
      await f.getJson(url, limiter: limiter);
      expect(http.requests, hasLength(1));
      expect(acquired, 0);
    });

    test('shorter maxAge (refresh) re-requests older entries', () async {
      var now = DateTime.utc(2026, 1, 1);
      final http = FakeDiscoverHttp()..onPath('tracks', '1');
      final f = DiscoverFetcher(
        http: http,
        cache: MemoryDiscoverCache(now: () => now),
      );
      await f.getJson(url);
      now = now.add(const Duration(hours: 2));
      f.maxAge = discoverRefreshAge;
      await f.getJson(url);
      expect(http.requests, hasLength(2));
    });
  });

  group('API clients parse recorded fixtures', () {
    DiscoverFetcher fetcherFor(FakeDiscoverHttp http) => DiscoverFetcher(http: http, cache: MemoryDiscoverCache());

    test('MusicBrainz artist search picks the exact match; escapes the query', () async {
      final http = FakeDiscoverHttp()..onPath('/ws/2/artist', mbArtistSearch);
      final mb = MusicBrainzClient(fetcherFor(http), limiter: RateLimiter(Duration.zero));
      final a = await mb.searchArtist('тихий порт');
      expect(a?.mbid, '11111111-1111-1111-1111-111111111111');
      expect(http.requests.single.url.queryParameters['query'], 'artist:"тихий порт"');
      expect(MusicBrainzClient.escapeQuery('AC/DC (live) "x"'), r'AC\/DC \(live\) \"x\"');
      expect(
        MusicBrainzClient.pickArtist(MusicBrainzClient.parseArtists(jsonDecode(mbArtistSearch)), 'Nobody'),
        isNotNull,
      ); // 100 score
      expect(MusicBrainzClient.pickArtist([const MbArtist(mbid: 'x', name: 'Y', score: 70)], 'Nobody'), isNull);
      expect(MusicBrainzClient.pickArtist(const [], 'Nobody'), isNull);
      expect(MusicBrainzClient.parseArtists({'artists': 1}), isEmpty);
      expect(MusicBrainzClient.parseArtists(null), isEmpty);
    });

    test('MusicBrainz release groups', () async {
      final http = FakeDiscoverHttp()..onPath('release-group', mbReleaseGroups);
      final mb = MusicBrainzClient(fetcherFor(http), limiter: RateLimiter(Duration.zero));
      final g = await mb.releaseGroups('mbid');
      expect(g.map((e) => e.title), ['Окалина', 'Пыль', 'Depo', 'Live at Home', 'Дым', 'Broken']);
      expect(g[0].year, 2020);
      expect(g[2].year, 2017);
      expect(g[3].secondaryTypes, ['Live']);
      expect(g[5].year, isNull);
      expect(g[5].primaryType, '');
      expect(MusicBrainzClient.parseReleaseGroups('x'), isEmpty);
    });

    test('ListenBrainz similar artists', () async {
      final http = FakeDiscoverHttp()..onPath('similar-artists', lbSimilar);
      final lb = ListenBrainzClient(fetcherFor(http));
      final s = await lb.similarArtists('11111111-1111-1111-1111-111111111111');
      expect(s.map((e) => e.name), ['Серый Шёлк', 'Дальние Огни']); // self + malformed skipped
      expect(s.first.score, 800);
      expect(http.requests.single.url.host, 'labs.api.listenbrainz.org');
      expect(ListenBrainzClient.parse({'data': []}), isEmpty);
      expect(ListenBrainzClient.parse('x'), isEmpty);
    });

    test('Jamendo tracks: licence + download permission', () async {
      final http = FakeDiscoverHttp()..onPath('/tracks/', jamendoTracks);
      final j = JamendoClient(fetcherFor(http), clientId: 'cid');
      final t = await j.tracks(artistName: 'Солёный Ветер', tags: ['rock', 'indie'], limit: 5);
      expect(t.map((e) => e.id), ['1001', '1002', '1003']);
      expect(t[0].freeLicense?.label, 'CC BY-SA');
      expect(t[0].year, 2024);
      expect(t[0].albumName, 'Берег');
      expect(t[1].freeLicense, isNull); // download not allowed
      expect(t[2].freeLicense, isNull); // no licence
      final q = http.requests.single.url.queryParameters;
      expect(q['client_id'], 'cid');
      expect(q['tags'], 'rock+indie');
      expect(q['artist_name'], 'Солёный Ветер');
      expect(JamendoClient.parseTracks(null), isEmpty);
    });

    test('Jamendo albums with nested tracks', () async {
      final http = FakeDiscoverHttp()..onPath('albums/tracks', jamendoAlbums);
      final j = JamendoClient(fetcherFor(http), clientId: 'cid');
      final a = await j.albums(artistName: 'Солёный Ветер');
      expect(a.map((e) => e.name), ['Берег', 'Платный', 'Пустой']);
      expect(a[0].tracks.map((t) => t.position), [1, 2]);
      expect(a[0].tracks.first.artist, 'Солёный Ветер');
      expect(a[0].tracks.first.albumName, 'Берег');
      expect(a[0].year, 2024);
    });

    test('Jamendo is disabled without a client id (build-time constant is empty in tests)', () async {
      final http = FakeDiscoverHttp();
      final j = JamendoClient(fetcherFor(http));
      expect(jamendoClientIdFromEnv, isEmpty);
      expect(j.enabled, isFalse);
      expect(await j.tracks(artistName: 'x'), isEmpty);
      expect(await j.albums(artistName: 'x'), isEmpty);
      expect(http.requests, isEmpty);
    });

    test('Internet Archive search + mp3 file listing', () async {
      final http = FakeDiscoverHttp()
        ..onPath('advancedsearch', iaSearch)
        ..onPath('/metadata/', iaMetadata);
      final ia = ArchiveClient(fetcherFor(http));
      final items = await ia.searchByCreator('Нетлейбл "Полынь"');
      expect(items.map((e) => e.identifier), ['polyn-temny-les', 'proprietary']);
      expect(items[0].license?.label, 'CC BY-NC');
      expect(items[0].year, 2023);
      expect(items[0].coverUrl, 'https://archive.org/services/img/polyn-temny-les');
      expect(items[1].license, isNull);
      expect(items[1].title, 'Closed');
      expect(items[1].creator, 'X');
      final q = http.requests.single.url.queryParametersAll;
      expect(q['q']!.single, contains(r'creator:"Нетлейбл \"Полынь\""'));
      expect(q['fl[]'], contains('licenseurl'));
      final files = await ia.audioFiles('polyn-temny-les');
      expect(files.map((f) => f.title), ['01 - First', 'Second', 'extra']);
      expect(files.map((f) => f.trackNo), [1, 2, 3]);
      expect(files.first.url.toString(), 'https://archive.org/download/polyn-temny-les/01%20-%20First.mp3');
      expect(ArchiveClient.parseFiles({'files': []}, 'x'), isEmpty);
      expect(ArchiveClient.parseFiles(null, 'x'), isEmpty);
      expect(ArchiveClient.parseFiles(jsonDecodeFiles(), 'x', max: 1), hasLength(1));
      expect(ArchiveClient.parseSearch(null), isEmpty);
    });
  });

  group('licence filtering', () {
    test('accepts CC / public domain only', () {
      expect(DiscoverLicense.fromUrl('http://creativecommons.org/licenses/by/3.0/')?.label, 'CC BY');
      expect(DiscoverLicense.fromUrl('https://creativecommons.org/licenses/by-nc-nd/4.0/')?.label, 'CC BY-NC-ND');
      expect(DiscoverLicense.fromUrl('https://creativecommons.org/licenses/by-nc-sa/4.0')?.label, 'CC BY-NC-SA');
      expect(DiscoverLicense.fromUrl('https://creativecommons.org/publicdomain/zero/1.0/')?.label, 'CC0');
      expect(DiscoverLicense.fromUrl('https://creativecommons.org/publicdomain/mark/1.0/')?.label, 'Public Domain');
      expect(DiscoverLicense.fromUrl(null), isNull);
      expect(DiscoverLicense.fromUrl(''), isNull);
      expect(DiscoverLicense.fromUrl('All rights reserved'), isNull);
      expect(DiscoverLicense.fromUrl('http://example.com/creativecommons.org-fake'), isNull);
      expect(
        DiscoverLicense.fromUrl('http://a/b'),
        isNot(DiscoverLicense.fromUrl('http://creativecommons.org/licenses/by/3.0/')),
      );
      expect(
        DiscoverLicense.fromUrl('http://creativecommons.org/licenses/by/3.0/').hashCode,
        DiscoverLicense.fromUrl('http://creativecommons.org/licenses/by/3.0/').hashCode,
      );
    });
  });

  group('path sanitization', () {
    test('illegal characters, dots, length, empties', () {
      expect(sanitizeFileName('AC/DC: Back <in> "Black"?'), 'AC_DC_ Back _in_ _Black__');
      expect(sanitizeFileName('  ..hidden.. '), 'hidden');
      expect(sanitizeFileName('..'), '_');
      expect(sanitizeFileName('', fallback: 'x'), 'x');
      expect(sanitizeFileName('a\u0000b\tc'), 'a_b_c');
      expect(sanitizeFileName('Ё' * 200).runes.length, maxSegmentLength);
      expect(sanitizeFileName('a   b'), 'a b');
    });

    test('download path', () {
      expect(
        downloadPath(
          musicRoot: '/storage/emulated/0/Music/',
          artist: 'Солёный Ветер',
          album: 'Берег/1',
          title: 'Береговая: линия',
          trackNo: 3,
        ),
        '/storage/emulated/0/Music/OxwaldPlayer/Солёный Ветер/Берег_1/03 - Береговая_ линия.mp3',
      );
      expect(
        downloadPath(musicRoot: '/m', artist: '', album: '', title: '', ext: '../x'),
        '/m/OxwaldPlayer/Unknown artist/Singles/track._x',
      );
    });
  });

  group('dart:io ports (loopback server, no real network)', () {
    late HttpServer server;
    late Uri base;
    final seenUa = <String?>[];

    setUp(() async {
      seenUa.clear();
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      base = Uri.parse('http://${server.address.host}:${server.port}');
      unawaited(
        server.forEach((req) async {
          seenUa.add(req.headers.value('user-agent'));
          switch (req.uri.path) {
            case '/json':
              req.response
                ..headers.contentType = ContentType.json
                ..write('{"ok":true}');
            case '/file':
              req.response.add(List<int>.filled(5000, 7));
            case '/missing':
              req.response.statusCode = 404;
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
    tearDown(() => server.close(force: true));

    test('IoDiscoverHttp returns status and body, passes headers', () async {
      final r = await IoDiscoverHttp().get(base.replace(path: '/json'), headers: {'User-Agent': 'ua-test'});
      expect(r.ok, isTrue);
      expect(r.body, '{"ok":true}');
      expect(seenUa.single, 'ua-test');
      final nf = await IoDiscoverHttp().get(base.replace(path: '/missing'));
      expect(nf.status, 404);
      expect(nf.ok, isFalse);
    });

    test('IoDiscoverDownloader writes atomically with progress and cleans up on errors', () async {
      final dir = Directory.systemTemp.createTempSync('oxwald_dl_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final dest = '${dir.path}/Artist/Album/01 - a.mp3';
      final progress = <int>[];
      await IoDiscoverDownloader().download(base.replace(path: '/file'), dest, onProgress: (r, t) => progress.add(r));
      expect(File(dest).lengthSync(), 5000);
      expect(File('$dest.part').existsSync(), isFalse);
      expect(progress.last, 5000);
      expect(seenUa.single, contains('OxwaldPlayer/0.1'));

      final bad = '${dir.path}/Artist/Album/bad.mp3';
      await expectLater(
        IoDiscoverDownloader().download(base.replace(path: '/missing'), bad),
        throwsA(isA<DiscoverException>()),
      );
      expect(File(bad).existsSync(), isFalse);
      expect(File('$bad.part').existsSync(), isFalse);

      final cut = '${dir.path}/Artist/Album/cut.mp3';
      await expectLater(
        IoDiscoverDownloader().download(base.replace(path: '/abort'), cut),
        throwsA(isA<DiscoverException>()),
      );
      expect(File('$cut.part').existsSync(), isFalse);
      expect(File(cut).existsSync(), isFalse);
    });
  });
}

Object? jsonDecodeFiles() => {
  'files': [
    {'name': 'a.mp3', 'format': 'VBR MP3'},
    {'name': 'b.mp3', 'format': 'VBR MP3'},
  ],
};
