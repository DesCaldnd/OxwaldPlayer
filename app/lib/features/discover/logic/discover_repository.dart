import '../../../domain/discover.dart';
import '../data/archive_client.dart';
import '../data/fetcher.dart';
import '../data/jamendo_client.dart';
import '../data/listenbrainz_client.dart';
import '../data/musicbrainz_client.dart';
import 'engine.dart';
import 'paths.dart';

/// Supplies the library snapshot (names only).
typedef DiscoverLibrarySource = Future<DiscoverLibrary> Function();

/// [DiscoverRepository] over MusicBrainz + ListenBrainz (taste graph), Jamendo + Internet Archive (free audio).
///
/// Only artist and album names are sent. Every response goes through [DiscoverFetcher] (7-day cache).
class DefaultDiscoverRepository implements DiscoverRepository {
  DefaultDiscoverRepository({
    required this.fetcher,
    required this.musicBrainz,
    required this.listenBrainz,
    required this.jamendo,
    required this.archive,
    required this.library,
    required this.downloader,
    required this.musicRoot,
    this.afterDownload,
    DateTime Function()? now,
    this.freeArtistsLimit = 5,
    this.archiveArtistsLimit = 3,
    this.albumSeedsLimit = 8,
    this.maxFreeItems = 12,
  }) : _now = now ?? DateTime.now;

  final DiscoverFetcher fetcher;
  final MusicBrainzClient musicBrainz;
  final ListenBrainzClient listenBrainz;
  final JamendoClient jamendo;
  final ArchiveClient archive;
  final DiscoverLibrarySource library;
  final DiscoverDownloader downloader;

  /// `Music` directory; files go to `<musicRoot>/OxwaldPlayer/<artist>/<album>/`.
  final String musicRoot;

  /// Rescan + analysis hook (called once per finished download).
  final DiscoverAfterDownload? afterDownload;
  final DateTime Function() _now;
  final int freeArtistsLimit;
  final int archiveArtistsLimit;
  final int albumSeedsLimit;
  final int maxFreeItems;

  @override
  bool get jamendoEnabled => jamendo.enabled;

  @override
  Future<DiscoverFeed> load({bool refresh = false}) async {
    fetcher
      ..resetFailures()
      ..maxAge = refresh ? discoverRefreshAge : discoverCacheTtl;
    final lib = await library();
    final seeds = selectSeeds(lib);

    final similar = <String, List<SimilarArtist>>{};
    final groups = <String, List<MbReleaseGroup>>{};
    for (final (i, seed) in seeds.indexed) {
      final mb = await _safe(() => musicBrainz.searchArtist(seed.name));
      if (mb == null) continue;
      final sim = await _safe(() => listenBrainz.similarArtists(mb.mbid));
      if (sim != null) similar[seed.name] = sim;
      if (i < albumSeedsLimit) {
        final g = await _safe(() => musicBrainz.releaseGroups(mb.mbid));
        if (g != null) groups[seed.name] = g;
      }
    }

    final ranked = rankSimilarArtists(seeds: seeds, similar: similar, ownedArtists: lib.ownedArtists);
    DiscoverReason because(List<String> names) => DiscoverReason(DiscoverReasonKind.similarTo, names: names);

    final artists = [
      for (final r in ranked)
        DiscoverItem(
          id: 'lb:${r.mbid}',
          kind: DiscoverKind.artist,
          title: r.name,
          artist: r.name,
          reason: because(r.because),
          source: DiscoverSource.listenBrainz,
        ),
    ];

    final now = _now();
    final albums = <DiscoverItem>[];
    for (final seed in seeds) {
      final g = groups[seed.name];
      if (g == null) continue;
      final owned = lib.ownedAlbums[seed.name] ?? const <String>[];
      albums.addAll(missingAlbums(artist: seed.name, groups: g, ownedTitles: owned, now: now));
    }

    final free = <DiscoverItem>[];
    for (final (i, r) in ranked.take(freeArtistsLimit).indexed) {
      final reason = because(r.because);
      if (jamendo.enabled) {
        final al = await _safe(() => jamendo.albums(artistName: r.name, limit: 2));
        for (final a in al ?? const <JamendoAlbum>[]) {
          final item = jamendoAlbumItem(a, reason);
          if (item != null) free.add(item);
        }
        if (al == null || al.isEmpty) {
          final tr = await _safe(() => jamendo.tracks(artistName: r.name, limit: 3));
          for (final t in tr ?? const <JamendoTrack>[]) {
            final item = jamendoTrackItem(t, reason);
            if (item != null) free.add(item);
          }
        }
      }
      if (i < archiveArtistsLimit) {
        final found = await _safe(() => archive.searchByCreator(r.name, rows: 2));
        for (final it in found ?? const <ArchiveItem>[]) {
          if (it.license == null) continue;
          final files = await _safe(() => archive.audioFiles(it.identifier));
          final item = archiveItem(it, files ?? const [], reason, fallbackArtist: r.name);
          if (item != null) free.add(item);
        }
      }
    }
    final seenIds = <String>{};
    final tracks = [
      for (final f in free)
        if (seenIds.add(f.id)) f,
    ].take(maxFreeItems).toList();

    return DiscoverFeed(
      artists: artists,
      albums: albums.take(12).toList(),
      tracks: tracks,
      generatedAt: now,
      offline: fetcher.failures > 0,
    );
  }

  /// Network failures degrade a block instead of failing the whole feed.
  Future<T?> _safe<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on DiscoverException {
      return null;
    }
  }

  @override
  Future<List<String>> download(DiscoverItem item, {void Function(double fraction)? onProgress}) async {
    if (!item.canDownload) throw DiscoverException('"${item.title}" is not a free download');
    final saved = <String>[];
    final n = item.files.length;
    final album = item.album ?? (item.kind == DiscoverKind.album ? item.title : null);
    for (final (i, f) in item.files.indexed) {
      final dest = downloadPath(
        musicRoot: musicRoot,
        artist: item.artist,
        album: album ?? 'Singles',
        title: f.title,
        trackNo: n > 1 ? f.trackNo : null,
        ext: f.ext,
      );
      await downloader.download(
        f.url,
        dest,
        onProgress: (received, total) {
          final part = total == null || total == 0 ? 0.0 : (received / total).clamp(0.0, 1.0);
          onProgress?.call((i + part) / n);
        },
      );
      saved.add(dest);
      onProgress?.call((i + 1) / n);
    }
    await afterDownload?.call(saved);
    return saved;
  }
}
