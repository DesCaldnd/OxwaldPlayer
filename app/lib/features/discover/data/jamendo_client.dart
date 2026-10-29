import '../../../domain/discover.dart';
import 'fetcher.dart';

/// Build-time Jamendo API client id: `--dart-define=JAMENDO_CLIENT_ID=...`. Empty disables Jamendo.
const String jamendoClientIdFromEnv = String.fromEnvironment('JAMENDO_CLIENT_ID');

class JamendoTrack {
  const JamendoTrack({
    required this.id,
    required this.name,
    required this.artist,
    this.albumName,
    this.albumId,
    this.position,
    this.licenseUrl,
    this.downloadUrl,
    this.downloadAllowed = true,
    this.image,
    this.year,
  });

  final String id;
  final String name;
  final String artist;
  final String? albumName;
  final String? albumId;
  final int? position;
  final String? licenseUrl;
  final String? downloadUrl;
  final bool downloadAllowed;
  final String? image;
  final int? year;

  /// Free CC licence, download allowed by the artist and a URL is present.
  DiscoverLicense? get freeLicense =>
      downloadAllowed && (downloadUrl?.isNotEmpty ?? false) ? DiscoverLicense.fromUrl(licenseUrl) : null;
}

class JamendoAlbum {
  const JamendoAlbum({
    required this.id,
    required this.name,
    required this.artist,
    required this.tracks,
    this.image,
    this.year,
  });

  final String id;
  final String name;
  final String artist;
  final String? image;
  final int? year;
  final List<JamendoTrack> tracks;
}

/// Jamendo API v3 (tracks / albums by artist or tags). Needs a client id; [enabled] is false without one.
class JamendoClient {
  JamendoClient(this.fetcher, {String? clientId, this.host = 'api.jamendo.com'})
    : clientId = clientId ?? jamendoClientIdFromEnv;

  final DiscoverFetcher fetcher;
  final String clientId;
  final String host;

  bool get enabled => clientId.isNotEmpty;

  Future<List<JamendoTrack>> tracks({String? artistName, List<String> tags = const [], int limit = 10}) async {
    if (!enabled) return const [];
    final url = Uri.https(host, '/v3.0/tracks/', {
      'client_id': clientId,
      'format': 'json',
      'limit': '$limit',
      'imagesize': '300',
      'audiodownload_allowed': 'true',
      'audiodlformat': 'mp32',
      if (artistName != null) 'artist_name': artistName,
      if (tags.isNotEmpty) 'tags': tags.join('+'),
    });
    return parseTracks(await fetcher.getJson(url));
  }

  Future<List<JamendoAlbum>> albums({required String artistName, int limit = 3}) async {
    if (!enabled) return const [];
    final url = Uri.https(host, '/v3.0/albums/tracks/', {
      'client_id': clientId,
      'format': 'json',
      'limit': '$limit',
      'imagesize': '300',
      'audiodlformat': 'mp32',
      'artist_name': artistName,
    });
    return parseAlbums(await fetcher.getJson(url));
  }

  static List<Object?> _results(Object? json) {
    final r = json is Map ? json['results'] : null;
    return r is List ? r : const [];
  }

  static JamendoTrack? _track(Object? e, {String? albumName, String? albumId, String? albumImage, String? albumDate}) {
    if (e is! Map || e['id'] == null || e['name'] is! String) return null;
    final date = (e['releasedate'] as String?) ?? albumDate;
    return JamendoTrack(
      id: '${e['id']}',
      name: e['name'] as String,
      artist: (e['artist_name'] as String?) ?? '',
      albumName: (e['album_name'] as String?) ?? albumName,
      albumId: e['album_id'] == null ? albumId : '${e['album_id']}',
      position: e['position'] is num ? (e['position'] as num).toInt() : int.tryParse('${e['position']}'),
      licenseUrl: e['license_ccurl'] as String?,
      downloadUrl: e['audiodownload'] as String?,
      downloadAllowed: e['audiodownload_allowed'] != false,
      image: (e['image'] as String?) ?? (e['album_image'] as String?) ?? albumImage,
      year: _year(date),
    );
  }

  static List<JamendoTrack> parseTracks(Object? json) => [
    for (final e in _results(json))
      if (_track(e) case final t?) t,
  ];

  static List<JamendoAlbum> parseAlbums(Object? json) {
    final out = <JamendoAlbum>[];
    for (final a in _results(json)) {
      if (a is! Map || a['id'] == null || a['name'] is! String) continue;
      final artist = (a['artist_name'] as String?) ?? '';
      final tracks = [
        for (final t in (a['tracks'] is List ? a['tracks'] as List : const []))
          if (_track(
                t is Map ? {...t, 'artist_name': t['artist_name'] ?? artist} : t,
                albumName: a['name'] as String,
                albumId: '${a['id']}',
                albumImage: a['image'] as String?,
                albumDate: a['releasedate'] as String?,
              )
              case final tr?)
            tr,
      ];
      out.add(
        JamendoAlbum(
          id: '${a['id']}',
          name: a['name'] as String,
          artist: artist,
          image: a['image'] as String?,
          year: _year(a['releasedate'] as String?),
          tracks: tracks,
        ),
      );
    }
    return out;
  }
}

int? _year(String? date) => date != null && date.length >= 4 ? int.tryParse(date.substring(0, 4)) : null;
