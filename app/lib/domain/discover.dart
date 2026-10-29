/// Contract of the «Обзор / Что скачать» feature (§11.1, screen 19).
///
/// Pure Dart: network, cache, file system and library access are ports; the implementation lives in
/// `features/discover` and is wired through the providers in `providers.dart`. Privacy: only artist and album
/// names ever leave the device, and only after the user consented (`AppSettings.onlineRecommendations`).
library;

/// Where a suggestion comes from (shown on the card: «Jamendo · CC BY-SA»).
enum DiscoverSource {
  jamendo('Jamendo'),
  internetArchive('Internet Archive'),
  musicBrainz('MusicBrainz'),
  listenBrainz('ListenBrainz');

  const DiscoverSource(this.label);

  final String label;
}

enum DiscoverKind { artist, album, track }

/// A Creative Commons (or public domain) licence that allows free download.
class DiscoverLicense {
  const DiscoverLicense(this.label, this.url);

  /// `CC BY-SA`, `CC0`, …
  final String label;
  final String url;

  static final RegExp _cc = RegExp(r'creativecommons\.org/licenses/(by(?:-nc)?(?:-sa|-nd)?)/', caseSensitive: false);

  /// Licence from a licence URL; null for anything that is not clearly CC / public domain
  /// (empty, «all rights reserved», unknown) — such items are never offered for download.
  static DiscoverLicense? fromUrl(String? url) {
    if (url == null) return null;
    final u = url.trim();
    final m = _cc.firstMatch(u);
    if (m != null) return DiscoverLicense('CC ${m.group(1)!.toUpperCase()}', u);
    final lower = u.toLowerCase();
    if (lower.contains('creativecommons.org/publicdomain/zero')) return DiscoverLicense('CC0', u);
    if (lower.contains('creativecommons.org/publicdomain/mark')) return DiscoverLicense('Public Domain', u);
    return null;
  }

  @override
  bool operator ==(Object other) => other is DiscoverLicense && other.label == label && other.url == url;

  @override
  int get hashCode => Object.hash(label, url);
}

/// One downloadable audio file of a free track / album.
class RemoteAudio {
  const RemoteAudio({required this.url, required this.title, this.trackNo, this.ext = 'mp3'});

  final Uri url;
  final String title;
  final int? trackNo;

  /// File extension without the dot.
  final String ext;
}

enum DiscoverReasonKind {
  /// «Похоже на A и B» ([DiscoverReason.names]).
  similarTo,

  /// «У вас 2 из 5 альбомов» ([DiscoverReason.owned] / [DiscoverReason.total]).
  haveAlbums,

  /// «Слушают вместе с X» ([DiscoverReason.names]).
  listenedWith,
  newRelease,
  earlyAlbum,
}

/// Why something is suggested (localized by the UI).
class DiscoverReason {
  const DiscoverReason(this.kind, {this.names = const [], this.owned = 0, this.total = 0});

  final DiscoverReasonKind kind;
  final List<String> names;
  final int owned;
  final int total;
}

/// A card / suggestion tile.
class DiscoverItem {
  const DiscoverItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.artist,
    required this.reason,
    required this.source,
    this.album,
    this.year,
    this.coverUrl,
    this.license,
    this.files = const [],
    this.isSingle = false,
  });

  /// Stable id (`source:key`) used for download state.
  final String id;
  final DiscoverKind kind;

  /// Album / track title, or the artist name for [DiscoverKind.artist].
  final String title;
  final String artist;

  /// Album the track belongs to (folder name of the download).
  final String? album;
  final int? year;
  final String? coverUrl;
  final DiscoverReason reason;
  final DiscoverSource source;
  final DiscoverLicense? license;
  final List<RemoteAudio> files;
  final bool isSingle;

  /// Only items with a free licence and real files can be downloaded; the rest is text only.
  bool get canDownload => license != null && files.isNotEmpty;
}

/// The three blocks of the screen.
class DiscoverFeed {
  const DiscoverFeed({
    this.artists = const [],
    this.albums = const [],
    this.tracks = const [],
    this.generatedAt,
    this.offline = false,
  });

  static const empty = DiscoverFeed();

  /// Исполнители: similar to your top artists, none you already have.
  final List<DiscoverItem> artists;

  /// Альбомы: missing albums of your artists.
  final List<DiscoverItem> albums;

  /// Треки (and free albums): legally downloadable.
  final List<DiscoverItem> tracks;
  final DateTime? generatedAt;

  /// Some requests failed (no network): the feed was built from the cache only.
  final bool offline;

  bool get isEmpty => artists.isEmpty && albums.isEmpty && tracks.isEmpty;
}

/// A top artist weighted by plays and likes.
class SeedArtist {
  const SeedArtist(this.name, this.weight);

  final String name;
  final double weight;
}

/// What the engine knows about the local library.
class DiscoverLibrary {
  const DiscoverLibrary({
    this.topArtists = const [],
    this.ownedArtists = const {},
    this.ownedAlbums = const {},
  });

  /// Top artists, heaviest first (the engine takes the first 20).
  final List<SeedArtist> topArtists;

  /// Every artist name in the library.
  final Set<String> ownedArtists;

  /// Artist name → album titles in the library.
  final Map<String, List<String>> ownedAlbums;
}

class DiscoverException implements Exception {
  const DiscoverException(this.message);

  final String message;

  @override
  String toString() => 'DiscoverException: $message';
}

class DiscoverHttpResponse {
  const DiscoverHttpResponse(this.status, this.body);

  final int status;
  final String body;

  bool get ok => status >= 200 && status < 300;
}

/// HTTP GET port (dart:io in the app, fakes in tests). Throws on connection failure.
abstract interface class DiscoverHttp {
  Future<DiscoverHttpResponse> get(Uri url, {Map<String, String> headers = const {}});
}

/// Key-value cache of response bodies (`download_cache` table in the app).
abstract interface class DiscoverCacheStore {
  /// The stored JSON; with [maxAge] only if fetched no earlier than that ago, otherwise (stale allowed) any.
  Future<String?> read(String key, {Duration? maxAge});

  Future<void> write(String key, String json);
}

/// In-memory [DiscoverCacheStore] (default and tests).
class MemoryDiscoverCache implements DiscoverCacheStore {
  MemoryDiscoverCache({DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;
  final Map<String, ({String json, DateTime at})> _data = {};

  @override
  Future<String?> read(String key, {Duration? maxAge}) async {
    final e = _data[key];
    if (e == null) return null;
    if (maxAge != null && _now().difference(e.at) > maxAge) return null;
    return e.json;
  }

  @override
  Future<void> write(String key, String json) async => _data[key] = (json: json, at: _now());
}

/// Streams [url] to [destPath] (parent directories are created, the file appears only when complete).
abstract interface class DiscoverDownloader {
  Future<void> download(Uri url, String destPath, {void Function(int received, int? total)? onProgress});
}

/// Called with the saved paths after a successful download: rescan the library + run analysis.
typedef DiscoverAfterDownload = Future<void> Function(List<String> savedPaths);

/// Builds the feed and downloads free items.
abstract interface class DiscoverRepository {
  /// True when at least the Jamendo client id is set; without it only IA / MusicBrainz data is shown.
  bool get jamendoEnabled;

  /// Builds the three blocks from the library, the network and the 7-day cache. [refresh] re-requests anything
  /// cached more than an hour ago. Never throws for network failures (sets [DiscoverFeed.offline]).
  Future<DiscoverFeed> load({bool refresh = false});

  /// Downloads [item] into `Music/OxwaldPlayer/<artist>/<album>/`; [onProgress] is 0..1. Returns saved paths.
  /// Throws [DiscoverException] for items that [DiscoverItem.canDownload] rejects.
  Future<List<String>> download(DiscoverItem item, {void Function(double fraction)? onProgress});
}
