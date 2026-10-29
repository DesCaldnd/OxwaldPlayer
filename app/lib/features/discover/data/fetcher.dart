import 'dart:convert';

import '../../../domain/discover.dart';
import 'rate_limiter.dart';

/// User-Agent required by MusicBrainz (and polite everywhere).
const String discoverUserAgent = 'OxwaldPlayer/0.1 ( https://github.com/DesCaldnd/OxwaldPlayer )';

/// Responses are cached for a week; an offline start works from the cache (stale entries included).
const Duration discoverCacheTtl = Duration(days: 7);

/// «Refresh» only re-requests what is older than this.
const Duration discoverRefreshAge = Duration(hours: 1);

/// GET + JSON + cache: fresh cache → network (rate limited) → stale cache → [DiscoverException].
class DiscoverFetcher {
  DiscoverFetcher({required this.http, required this.cache});

  final DiscoverHttp http;
  final DiscoverCacheStore cache;

  /// Requests that failed since the last [resetFailures] (answered from stale cache or not at all).
  int failures = 0;

  /// Cache age limit; lowered by «Обновить».
  Duration maxAge = discoverCacheTtl;

  void resetFailures() => failures = 0;

  /// Cache key of [url]: the API key is not part of it.
  static String cacheKey(Uri url) {
    final q = Map<String, dynamic>.of(url.queryParametersAll)..remove('client_id');
    return 'discover:${url.replace(queryParameters: q.isEmpty ? null : q)}';
  }

  Future<Object?> getJson(Uri url, {Map<String, String> headers = const {}, RateLimiter? limiter}) async {
    final key = cacheKey(url);
    final cached = await cache.read(key, maxAge: maxAge);
    if (cached != null) {
      final v = _decode(cached);
      if (v != null) return v.value;
    }
    try {
      await limiter?.acquire();
      final r = await http.get(
        url,
        headers: {'User-Agent': discoverUserAgent, 'Accept': 'application/json', ...headers},
      );
      if (!r.ok) throw DiscoverException('HTTP ${r.status} for ${url.host}');
      final v = _decode(r.body);
      if (v == null) throw DiscoverException('Bad JSON from ${url.host}');
      await cache.write(key, r.body);
      return v.value;
    } on Object catch (e) {
      failures++;
      final stale = await cache.read(key);
      final v = stale == null ? null : _decode(stale);
      if (v != null) return v.value;
      throw e is DiscoverException ? e : DiscoverException('Request to ${url.host} failed: $e');
    }
  }

  static ({Object? value})? _decode(String s) {
    try {
      return (value: jsonDecode(s));
    } on FormatException {
      return null;
    }
  }
}
