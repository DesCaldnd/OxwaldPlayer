import 'fetcher.dart';

class SimilarArtist {
  const SimilarArtist({required this.mbid, required this.name, required this.score});

  final String mbid;
  final String name;

  /// Similarity as returned by the service (higher = closer; scale depends on the algorithm).
  final double score;
}

/// ListenBrainz Labs «similar artists» — public and keyless.
class ListenBrainzClient {
  ListenBrainzClient(this.fetcher, {this.host = 'labs.api.listenbrainz.org'});

  final DiscoverFetcher fetcher;
  final String host;

  static const String algorithm = 'session_based_days_9000_session_300_contribution_5_threshold_15_limit_50_skip_30';

  Future<List<SimilarArtist>> similarArtists(String mbid) async {
    final url = Uri.https(host, '/similar-artists/json', {'artist_mbids': mbid, 'algorithm': algorithm});
    return parse(await fetcher.getJson(url), selfMbid: mbid);
  }

  /// Accepts a bare list or `{data: [...]}`; skips the seed itself and malformed rows.
  static List<SimilarArtist> parse(Object? json, {String? selfMbid}) {
    final raw = json is Map ? json['data'] : json;
    if (raw is! List) return const [];
    final out = <SimilarArtist>[];
    for (final e in raw) {
      if (e is! Map) continue;
      final id = e['artist_mbid'];
      final name = e['name'];
      final score = e['score'];
      if (id is! String || name is! String || score is! num || id == selfMbid) continue;
      out.add(SimilarArtist(mbid: id, name: name, score: score.toDouble()));
    }
    return out;
  }
}
