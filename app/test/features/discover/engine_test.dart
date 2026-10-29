import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/domain/discover.dart';
import 'package:oxwald_app/features/discover/data/archive_client.dart';
import 'package:oxwald_app/features/discover/data/jamendo_client.dart';
import 'package:oxwald_app/features/discover/data/listenbrainz_client.dart';
import 'package:oxwald_app/features/discover/data/musicbrainz_client.dart';
import 'package:oxwald_app/features/discover/logic/engine.dart';

import 'fixtures.dart';

SimilarArtist _s(String name, double score) => SimilarArtist(mbid: 'id-$name', name: name, score: score);

const _reason = DiscoverReason(DiscoverReasonKind.similarTo, names: ['A']);

void main() {
  group('normalisation', () {
    test('names and albums', () {
      expect(normalizeName('The Серый  Шёлк!'), normalizeName('серый шелк'));
      expect(normalizeName('AC/DC'), 'acdc');
      expect(normalizeAlbum('Окалина (Deluxe Edition)'), normalizeAlbum('окалина'));
      expect(normalizeAlbum('Depo [Remastered]'), 'depo');
      expect(normalizeAlbum('Пыль - Single'), 'пыль');
    });
  });

  group('selectSeeds', () {
    test('top 20 by weight, zero weights and blanks dropped', () {
      final lib = DiscoverLibrary(
        topArtists: [
          for (var i = 1; i <= 25; i++) SeedArtist('A$i', i.toDouble()),
          const SeedArtist('Zero', 0),
          const SeedArtist(' ', 99),
        ],
      );
      final seeds = selectSeeds(lib);
      expect(seeds, hasLength(discoverSeedCount));
      expect(seeds.first.name, 'A25');
      expect(seeds.last.name, 'A6');
      expect(selectSeeds(lib, count: 2).map((s) => s.name), ['A25', 'A24']);
    });
  });

  group('rankSimilarArtists', () {
    final seeds = [const SeedArtist('Heavy', 10), const SeedArtist('Light', 1)];

    test('weights by likes/plays, excludes owned artists and seeds, explains with the two strongest seeds', () {
      final ranked = rankSimilarArtists(
        seeds: seeds,
        similar: {
          'Heavy': [_s('Light', 5), _s('X', 100), _s('Y', 50), _s('Owned', 90)],
          'Light': [_s('Y', 10), _s('Z', 10), _s('x', 1), _s('Heavy', 3)],
        },
        ownedArtists: {'owned'},
      );
      expect(ranked.map((r) => r.name), ['X', 'Y', 'Z']);
      // X: 1.0*1.0 + 0.1*(1/10)  ; Y: 1.0*0.5 + 0.1*1.0 ; Z: 0.1
      expect(ranked[0].score, closeTo(1.01, 1e-9));
      expect(ranked[1].score, closeTo(0.6, 1e-9));
      expect(ranked[1].because, ['Heavy', 'Light']);
      expect(ranked[2].because, ['Light']);
    });

    test('ties break by name, limit applies, junk scores and empty seeds yield nothing', () {
      final r = rankSimilarArtists(
        seeds: [const SeedArtist('S', 1)],
        similar: {
          'S': [_s('B', 1), _s('A', 1), _s('C', 1), _s('', 1), _s('Neg', -1)],
        },
        ownedArtists: const {},
        limit: 2,
      );
      expect(r.map((e) => e.name), ['A', 'B']);
      expect(rankSimilarArtists(seeds: const [], similar: const {}, ownedArtists: const {}), isEmpty);
      expect(
        rankSimilarArtists(
          seeds: [const SeedArtist('S', 1)],
          similar: {
            'S': [_s('A', 0)],
            'Missing': [],
          },
          ownedArtists: const {},
        ),
        isEmpty,
      );
    });
  });

  group('missingAlbums', () {
    final groups = MusicBrainzClient.parseReleaseGroups(jsonDecode(mbReleaseGroups));
    final now = DateTime(2026, 10, 29);

    test('«У вас 1 из 3 альбомов», new single first, live/compilations ignored', () {
      final items = missingAlbums(
        artist: 'Тихий Порт',
        groups: groups,
        ownedTitles: ['Дым (Deluxe)'],
        now: now,
        limit: 5,
      );
      expect(items.map((i) => i.title), ['Пыль', 'Окалина', 'Depo']);
      expect(items[0].reason.kind, DiscoverReasonKind.newRelease);
      expect(items[0].isSingle, isTrue);
      expect(items[0].year, 2026);
      expect(items[1].reason.kind, DiscoverReasonKind.haveAlbums);
      expect((items[1].reason.owned, items[1].reason.total), (1, 3));
      expect(items[1].source, DiscoverSource.musicBrainz);
      expect(items[1].canDownload, isFalse);
      expect(items[1].kind, DiscoverKind.album);
    });

    test('nothing owned: only the early album and new releases are suggested', () {
      final items = missingAlbums(artist: 'Тихий Порт', groups: groups, ownedTitles: const [], now: now, limit: 5);
      expect(items.map((i) => i.title), ['Пыль', 'Дым']);
      expect(items[1].reason.kind, DiscoverReasonKind.earlyAlbum);
    });

    test('limit, dedupe and everything owned', () {
      final dup = [
        const MbReleaseGroup(id: '1', title: 'Same', primaryType: 'Album', firstReleaseDate: '2010'),
        const MbReleaseGroup(id: '2', title: 'Same (Remastered)', primaryType: 'Album', firstReleaseDate: '2011'),
        const MbReleaseGroup(id: '3', title: 'Other', primaryType: 'Album', firstReleaseDate: '2012'),
        const MbReleaseGroup(id: '4', title: 'Undated', primaryType: 'EP'),
      ];
      expect(missingAlbums(artist: 'A', groups: dup, ownedTitles: ['Other'], now: now).map((i) => i.id), ['mb:2']);
      expect(missingAlbums(artist: 'A', groups: dup, ownedTitles: ['Other'], now: now, limit: 1), hasLength(1));
      expect(missingAlbums(artist: 'A', groups: dup, ownedTitles: ['Same', 'Other', 'Undated'], now: now), isEmpty);
      expect(missingAlbums(artist: 'A', groups: const [], ownedTitles: const [], now: now), isEmpty);
    });

    test('release type filter', () {
      bool ok(String p, [List<String> s = const []]) =>
          isSuggestibleRelease(MbReleaseGroup(id: 'x', title: 't', primaryType: p, secondaryTypes: s));
      expect(ok('Album'), isTrue);
      expect(ok('EP'), isTrue);
      expect(ok('single'), isTrue);
      expect(ok('Broadcast'), isFalse);
      expect(ok('Album', ['Compilation']), isFalse);
      expect(ok('Album', ['Live']), isFalse);
      expect(ok('Album', ['Remix']), isFalse);
      expect(ok(''), isFalse);
    });

    test('release dates with year only / month only', () {
      final g = [
        const MbReleaseGroup(id: '1', title: 'Fresh', primaryType: 'Album', firstReleaseDate: '2026-06'),
        const MbReleaseGroup(id: '2', title: 'Fresh2', primaryType: 'Album', firstReleaseDate: '2026'),
        const MbReleaseGroup(id: '3', title: 'Old', primaryType: 'Album', firstReleaseDate: '2001'),
      ];
      final items = missingAlbums(artist: 'A', groups: g, ownedTitles: const [], now: DateTime(2026, 10, 29), limit: 5);
      expect(items.first.reason.kind, DiscoverReasonKind.newRelease);
      expect(items.map((i) => i.title), contains('Fresh'));
    });
  });

  group('free items (licence filtering)', () {
    test('Jamendo track needs a free licence and allowed download', () {
      final tracks = JamendoClient.parseTracks(jsonDecode(jamendoTracks));
      final items = [for (final t in tracks) jamendoTrackItem(t, _reason)];
      expect(items.map((i) => i?.id), ['jamendo:t1001', null, null]);
      final i = items.first!;
      expect(i.license?.label, 'CC BY-SA');
      expect(i.canDownload, isTrue);
      expect(i.kind, DiscoverKind.track);
      expect(i.isSingle, isTrue);
      expect(i.album, 'Берег');
    });

    test('Jamendo album must be free in full', () {
      final albums = JamendoClient.parseAlbums(jsonDecode(jamendoAlbums));
      final items = [for (final a in albums) jamendoAlbumItem(a, _reason)];
      expect(items.map((i) => i?.id), ['jamendo:a55', null, null]);
      expect(items.first!.files.map((f) => f.trackNo), [1, 2]);
      expect(items.first!.kind, DiscoverKind.album);
    });

    test('Internet Archive item needs a CC licence and files', () {
      final found = ArchiveClient.parseSearch(jsonDecode(iaSearch));
      final files = [RemoteAudio(url: Uri.parse('https://a/b.mp3'), title: 'b')];
      final ok = archiveItem(found[0], files, _reason)!;
      expect(ok.id, 'ia:polyn-temny-les');
      expect(ok.kind, DiscoverKind.track);
      expect(ok.license?.label, 'CC BY-NC');
      expect(ok.source, DiscoverSource.internetArchive);
      expect(archiveItem(found[0], [...files, ...files], _reason)!.kind, DiscoverKind.album);
      expect(archiveItem(found[1], files, _reason), isNull); // not CC
      expect(archiveItem(found[0], const [], _reason), isNull); // no files
      const noCreator = ArchiveItem(
        identifier: 'i',
        title: 't',
        licenseUrl: 'https://creativecommons.org/licenses/by/4.0/',
      );
      expect(archiveItem(noCreator, files, _reason, fallbackArtist: 'FB')!.artist, 'FB');
      expect(archiveItem(noCreator, files, _reason)!.artist, '');
    });

    test('items without licence are text only', () {
      const item = DiscoverItem(
        id: 'x',
        kind: DiscoverKind.album,
        title: 't',
        artist: 'a',
        reason: _reason,
        source: DiscoverSource.musicBrainz,
      );
      expect(item.canDownload, isFalse);
      expect(const DiscoverFeed().isEmpty, isTrue);
      expect(DiscoverFeed.empty.offline, isFalse);
      expect(DiscoverSource.jamendo.label, 'Jamendo');
      expect(const DiscoverException('x').toString(), contains('x'));
    });
  });
}
