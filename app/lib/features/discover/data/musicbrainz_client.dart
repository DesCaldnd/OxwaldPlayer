import 'fetcher.dart';
import 'rate_limiter.dart';

class MbArtist {
  const MbArtist({required this.mbid, required this.name, this.score = 0});

  final String mbid;
  final String name;

  /// MusicBrainz search score 0..100.
  final int score;
}

class MbReleaseGroup {
  const MbReleaseGroup({
    required this.id,
    required this.title,
    required this.primaryType,
    this.secondaryTypes = const [],
    this.firstReleaseDate,
  });

  final String id;
  final String title;

  /// `Album`, `Single`, `EP`, …
  final String primaryType;
  final List<String> secondaryTypes;

  /// `2020`, `2020-05` or `2020-05-17`.
  final String? firstReleaseDate;

  int? get year => firstReleaseDate != null && firstReleaseDate!.length >= 4
      ? int.tryParse(firstReleaseDate!.substring(0, 4))
      : null;
}

/// MusicBrainz: artist name → MBID and discography. Keyless; 1 request per second, proper User-Agent.
class MusicBrainzClient {
  MusicBrainzClient(this.fetcher, {RateLimiter? limiter, this.host = 'musicbrainz.org'})
    : limiter = limiter ?? RateLimiter(const Duration(seconds: 1));

  final DiscoverFetcher fetcher;
  final RateLimiter limiter;
  final String host;

  static final RegExp _lucene = RegExp(r'([+\-&|!(){}\[\]^"~*?:\\/])');

  /// Escapes Lucene query syntax characters in [s].
  static String escapeQuery(String s) => s.replaceAllMapped(_lucene, (m) => '\\${m[1]}');

  /// Best match for [name]: an exact (case-insensitive) name with score ≥ 80, else the top hit with score ≥ 95.
  Future<MbArtist?> searchArtist(String name) async {
    final url = Uri.https(host, '/ws/2/artist', {
      'query': 'artist:"${escapeQuery(name)}"',
      'fmt': 'json',
      'limit': '5',
    });
    return pickArtist(parseArtists(await fetcher.getJson(url, limiter: limiter)), name);
  }

  Future<List<MbReleaseGroup>> releaseGroups(String mbid) async {
    final url = Uri.https(host, '/ws/2/release-group', {'artist': mbid, 'fmt': 'json', 'limit': '100'});
    return parseReleaseGroups(await fetcher.getJson(url, limiter: limiter));
  }

  static List<MbArtist> parseArtists(Object? json) {
    final list = json is Map ? json['artists'] : null;
    if (list is! List) return const [];
    return [
      for (final a in list)
        if (a is Map && a['id'] is String && a['name'] is String)
          MbArtist(mbid: a['id'] as String, name: a['name'] as String, score: _int(a['score']) ?? 0),
    ];
  }

  static MbArtist? pickArtist(List<MbArtist> hits, String name) {
    final want = name.trim().toLowerCase();
    for (final h in hits) {
      if (h.name.trim().toLowerCase() == want && h.score >= 80) return h;
    }
    if (hits.isNotEmpty && hits.first.score >= 95) return hits.first;
    return null;
  }

  static List<MbReleaseGroup> parseReleaseGroups(Object? json) {
    final list = json is Map ? json['release-groups'] : null;
    if (list is! List) return const [];
    return [
      for (final g in list)
        if (g is Map && g['id'] is String && g['title'] is String)
          MbReleaseGroup(
            id: g['id'] as String,
            title: g['title'] as String,
            primaryType: (g['primary-type'] as String?) ?? '',
            secondaryTypes: [
              for (final s in (g['secondary-types'] is List ? g['secondary-types'] as List : const []))
                if (s is String) s,
            ],
            firstReleaseDate: (g['first-release-date'] as String?)?.isEmpty ?? true
                ? null
                : g['first-release-date'] as String,
          ),
    ];
  }
}

int? _int(Object? v) => v is int ? v : (v is num ? v.toInt() : int.tryParse('$v'));
