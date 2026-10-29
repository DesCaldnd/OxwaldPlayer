import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/discover.dart';
import 'package:oxwald_app/domain/library_repository.dart';
import 'package:oxwald_app/features/discover/data/archive_client.dart';
import 'package:oxwald_app/features/discover/data/fetcher.dart';
import 'package:oxwald_app/features/discover/data/jamendo_client.dart';
import 'package:oxwald_app/features/discover/data/listenbrainz_client.dart';
import 'package:oxwald_app/features/discover/data/library_source.dart';
import 'package:oxwald_app/features/discover/data/rate_limiter.dart';
import 'package:oxwald_app/features/discover/data/musicbrainz_client.dart';
import 'package:oxwald_app/features/discover/logic/discover_repository.dart';
import 'package:oxwald_app/features/discover/logic/discover_wiring.dart';
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_stats/oxwald_stats.dart' show RankedEntry;

import '../../fakes/fakes.dart';
import 'fixtures.dart';
import 'harness.dart';

const _lib = DiscoverLibrary(
  topArtists: [SeedArtist('Тихий Порт', 50), SeedArtist('Неизвестный', 10)],
  ownedArtists: {'Тихий Порт', 'Неизвестный'},
  ownedAlbums: {
    'Тихий Порт': ['Дым'],
  },
);

FakeDiscoverHttp _http() => FakeDiscoverHttp()
  ..on((u) => u.path == '/ws/2/artist' && u.queryParameters['query']!.contains('Неизвестный'), '{"artists":[]}')
  ..onPath('/ws/2/artist', mbArtistSearch)
  ..onPath('release-group', mbReleaseGroups)
  ..onPath('similar-artists', lbSimilar)
  ..onPath('albums/tracks', jamendoAlbums)
  ..onPath('/v3.0/tracks/', jamendoTracks)
  ..onPath('advancedsearch', iaSearch)
  ..onPath('/metadata/', iaMetadata);

class _Env {
  _Env({String? jamendo = 'cid', DateTime Function()? now, DiscoverLibrary lib = _lib, FakeDiscoverHttp? http})
    : http = http ?? _http() {
    cache = MemoryDiscoverCache(now: now);
    fetcher = DiscoverFetcher(http: this.http, cache: cache);
    repo = DefaultDiscoverRepository(
      fetcher: fetcher,
      musicBrainz: MusicBrainzClient(fetcher, limiter: RateLimiter(Duration.zero)),
      listenBrainz: ListenBrainzClient(fetcher),
      jamendo: JamendoClient(fetcher, clientId: jamendo),
      archive: ArchiveClient(fetcher),
      library: () async => lib,
      downloader: downloader,
      musicRoot: '/m',
      afterDownload: (p) async => after.add(p),
      now: now,
    );
  }

  final FakeDiscoverHttp http;
  late final MemoryDiscoverCache cache;
  late final DiscoverFetcher fetcher;
  final downloader = FakeDiscoverDownloader();
  final after = <List<String>>[];
  late final DefaultDiscoverRepository repo;
}

void main() {
  test('builds the three blocks from the library and the APIs', () async {
    final env = _Env(now: () => DateTime(2026, 10, 29));
    final feed = await env.repo.load();
    expect(env.repo.jamendoEnabled, isTrue);
    expect(feed.offline, isFalse);
    expect(feed.generatedAt, DateTime(2026, 10, 29));

    expect(feed.artists.map((a) => a.title), ['Серый Шёлк', 'Дальние Огни']);
    expect(feed.artists.first.reason.names, ['Тихий Порт']);
    expect(feed.artists.first.kind, DiscoverKind.artist);

    expect(feed.albums.map((a) => a.title), ['Пыль', 'Окалина']);

    expect(feed.tracks.map((t) => t.id), ['jamendo:a55', 'ia:polyn-temny-les']);
    expect(feed.tracks.every((t) => t.canDownload), isTrue);
    expect(feed.tracks[1].files.map((f) => f.title), ['01 - First', 'Second', 'extra']);

    // privacy: only names are sent; every MusicBrainz request has the User-Agent
    for (final r in env.http.requests) {
      expect(r.headers['User-Agent'], discoverUserAgent);
      expect('${r.url}', isNot(contains('/storage')));
    }
    expect(env.http.requests.where((r) => r.url.host == 'musicbrainz.org'), isNotEmpty);
  });

  test('second load is served from the 7-day cache, offline too', () async {
    var now = DateTime(2026, 10, 29);
    final env = _Env(now: () => now);
    final first = await env.repo.load();
    final calls = env.http.requests.length;
    env.http.offline = true;
    now = now.add(const Duration(days: 6));
    final second = await env.repo.load();
    expect(env.http.requests.length, calls);
    expect(second.offline, isFalse);
    expect(second.tracks.map((t) => t.id), first.tracks.map((t) => t.id));
  });

  test('offline after the cache expired: stale data is shown and flagged offline', () async {
    var now = DateTime(2026, 10, 29);
    final env = _Env(now: () => now);
    final first = await env.repo.load();
    env.http.offline = true;
    now = now.add(const Duration(days: 30));
    final feed = await env.repo.load();
    expect(feed.offline, isTrue);
    expect(feed.artists.map((a) => a.title), first.artists.map((a) => a.title));
    expect(feed.tracks, hasLength(first.tracks.length));
  });

  test('refresh re-requests only entries older than an hour', () async {
    var now = DateTime(2026, 10, 29);
    final env = _Env(now: () => now);
    await env.repo.load();
    final calls = env.http.requests.length;
    now = now.add(const Duration(minutes: 20));
    await env.repo.load(refresh: true);
    expect(env.http.requests.length, calls);
    now = now.add(const Duration(hours: 2));
    await env.repo.load(refresh: true);
    expect(env.http.requests.length, greaterThan(calls));
  });

  test('empty network and no cache: empty offline feed, never throws', () async {
    final http = FakeDiscoverHttp()..offline = true;
    final env = _Env(http: http);
    final feed = await env.repo.load();
    expect(feed.isEmpty, isTrue);
    expect(feed.offline, isTrue);
  });

  test('without a Jamendo client id Jamendo is never called', () async {
    final env = _Env(jamendo: '');
    final feed = await env.repo.load();
    expect(env.repo.jamendoEnabled, isFalse);
    expect(env.http.requests.where((r) => r.url.host == 'api.jamendo.com'), isEmpty);
    expect(feed.tracks.map((t) => t.id), ['ia:polyn-temny-les']);
  });

  test('Jamendo falls back to single tracks when the artist has no albums', () async {
    final http = FakeDiscoverHttp()
      ..onPath('/ws/2/artist', mbArtistSearch)
      ..onPath('similar-artists', lbSimilar)
      ..onPath('albums/tracks', '{"results":[]}')
      ..onPath('/v3.0/tracks/', jamendoTracks);
    final env = _Env(http: http);
    final feed = await env.repo.load();
    expect(feed.tracks.map((t) => t.id), ['jamendo:t1001']);
  });

  test('download: files go to Music/OxwaldPlayer/<artist>/<album>/ with progress, then the rescan hook', () async {
    final env = _Env();
    final feed = await env.repo.load();
    final album = feed.tracks.first;
    final progress = <double>[];
    final saved = await env.repo.download(album, onProgress: progress.add);
    expect(saved, [
      '/m/OxwaldPlayer/Солёный Ветер/Берег/01 - Береговая линия.mp3',
      '/m/OxwaldPlayer/Солёный Ветер/Берег/02 - Отлив.mp3',
    ]);
    expect(env.downloader.calls.map((c) => c.dest), saved);
    expect(progress.first, closeTo(0.25, 1e-9));
    expect(progress.last, 1.0);
    expect(progress, orderedEquals([...progress]..sort()));
    expect(env.after, [saved]);
  });

  test('download: a single track has no number prefix; unknown size reports no partial progress', () async {
    final env = _Env();
    final single = DiscoverItem(
      id: 'x',
      kind: DiscoverKind.track,
      title: 'Song?',
      artist: 'A/B',
      reason: const DiscoverReason(DiscoverReasonKind.newRelease),
      source: DiscoverSource.jamendo,
      license: DiscoverLicense.fromUrl('https://creativecommons.org/licenses/by/4.0/'),
      files: [RemoteAudio(url: Uri.parse('https://x/y'), title: 'Song?', trackNo: 4, ext: 'mp3')],
    );
    env.downloader.onStart = (p) => p(10, null);
    final progress = <double>[];
    expect(await env.repo.download(single, onProgress: progress.add), ['/m/OxwaldPlayer/A_B/Singles/Song_.mp3']);
    expect(progress, contains(0.0));
    await env.repo.download(single); // no progress callback is fine
  });

  test('download refuses non-free items and does not rescan after a failure', () async {
    final env = _Env();
    const text = DiscoverItem(
      id: 't',
      kind: DiscoverKind.album,
      title: 't',
      artist: 'a',
      reason: DiscoverReason(DiscoverReasonKind.earlyAlbum),
      source: DiscoverSource.musicBrainz,
    );
    await expectLater(env.repo.download(text), throwsA(isA<DiscoverException>()));
    final feed = await env.repo.load();
    env.downloader.failWith = const DiscoverException('disk full');
    await expectLater(env.repo.download(feed.tracks.first), throwsA(isA<DiscoverException>()));
    expect(env.after, isEmpty);
  });

  test('wiring builds the default repository', () {
    final repo = buildDiscoverRepository(
      http: FakeDiscoverHttp(),
      cache: MemoryDiscoverCache(),
      downloader: FakeDiscoverDownloader(),
      library: () async => _lib,
      musicRoot: '/m',
      jamendoClientId: 'x',
    );
    expect(repo.jamendoEnabled, isTrue);
  });

  group('loadDiscoverLibrary', () {
    test('weights = plays + 3 × likes; owned artists and albums from the library', () async {
      final repo = FakeLibraryRepository(
        items: [
          TrackListItem(
            track: fakeTrack(1, artist: 'A', album: 'A1'),
            rating: Rating.like,
          ),
          TrackListItem(
            track: fakeTrack(2, artist: 'A', album: 'A1'),
            rating: Rating.like,
          ),
          TrackListItem(
            track: fakeTrack(3, artist: 'B', album: 'B1'),
          ),
          TrackListItem(
            track: fakeTrack(4, artist: 'C', album: 'C1'),
            rating: Rating.like,
          ),
        ],
      );
      final stats = FakeStatsRepository(
        userStatsFor: (p, s) => fakeUserStats(
          period: p,
          topArtists: [
            const RankedEntry(key: 'B', listens: 20, listenedMs: 1),
            const RankedEntry(key: 'A', listens: 2, listenedMs: 1),
          ],
        ),
      );
      final lib = await loadDiscoverLibrary(repo, stats);
      expect([for (final s in lib.topArtists) (s.name, s.weight)], [('B', 20.0), ('A', 8.0), ('C', 3.0)]);
      expect(lib.ownedArtists, {'A', 'B', 'C'});
      expect(lib.ownedAlbums['A'], ['A1']);
    });

    test('library without plays or likes has no seeds', () async {
      final repo = FakeLibraryRepository.ofTracks([fakeTrack(1, artist: '')]);
      final lib = await loadDiscoverLibrary(
        repo,
        FakeStatsRepository(userStatsFor: (p, s) => fakeUserStats(period: p)),
      );
      expect(lib.topArtists, isEmpty);
    });
  });
}
