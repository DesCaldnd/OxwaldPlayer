import 'dart:convert';

import 'package:oxwald_core/oxwald_core.dart';

import '../../../domain/lyrics.dart';
import 'lrc.dart';

/// Embedded tags of a file: lyrics text and whether it is LRC.
typedef EmbeddedLyrics = ({String? lyrics, bool synced});

/// Reads embedded lyrics (wrap `TagReaderPlatform.readFull`); may throw.
typedef EmbeddedLyricsReader = Future<EmbeddedLyrics?> Function(String path);

/// Text files next to tracks.
abstract interface class LyricsFiles {
  /// Content of [path] or null when missing/unreadable.
  Future<String?> readText(String path);

  /// Writes [content] to [path]; returns false on failure.
  Future<bool> writeText(String path, String content);
}

class HttpResponse {
  const HttpResponse(this.status, this.body);

  final int status;
  final String body;
}

/// Minimal GET; throws on network errors.
abstract interface class HttpGetPort {
  Future<HttpResponse> get(Uri uri, {Map<String, String> headers = const {}});
}

/// Optional persistent string store for the negative cache.
abstract interface class LyricsKv {
  Future<String?> get(String key);
  Future<void> set(String key, String value);
}

/// [LyricsRepository] over embedded tags, sidecar files and LRCLIB.
class LyricsService implements LyricsRepository {
  LyricsService({
    required this.embedded,
    required this.files,
    required this.http,
    required this.isOnline,
    required this.autoOnWifi,
    this.kv,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  static const userAgent = 'OxwaldPlayer/0.1 (https://github.com/DesCaldnd/OxwaldPlayer)';
  static const negativeTtl = Duration(days: 7);
  static const _host = 'lrclib.net';

  final EmbeddedLyricsReader embedded;
  final LyricsFiles files;
  final HttpGetPort http;

  /// Network reachable at all.
  final Future<bool> Function() isOnline;

  /// Setting `autoLyricsOnWifi` is on AND the connection is Wi-Fi.
  final Future<bool> Function() autoOnWifi;
  final LyricsKv? kv;
  final DateTime Function() _now;
  final Map<String, int> _negative = {};

  /// Path of the sidecar `.lrc` for [trackPath].
  static String sidecarPath(String trackPath, [String ext = 'lrc']) {
    final slash = trackPath.lastIndexOf('/');
    final dot = trackPath.lastIndexOf('.');
    final base = dot > slash ? trackPath.substring(0, dot) : trackPath;
    return '$base.$ext';
  }

  @override
  Future<bool> onlineLookupAllowed() => isOnline();

  @override
  Future<LyricsResult?> local(Track track) async {
    try {
      final e = await embedded(track.path);
      final text = e?.lyrics;
      if (text != null && text.trim().isNotEmpty) {
        final l = parseLrc(text).lyrics;
        if (!l.isEmpty) return LyricsResult(l, LyricsSource.embedded);
      }
    } on Object {
      // unreadable tags: fall through to the sidecar
    }
    for (final ext in const ['lrc', 'txt']) {
      final text = await files.readText(sidecarPath(track.path, ext));
      if (text == null || text.trim().isEmpty) continue;
      final l = parseLrc(text).lyrics;
      if (!l.isEmpty) return LyricsResult(l, LyricsSource.sidecar);
    }
    return null;
  }

  @override
  Future<LyricsLookup> resolve(Track track, {bool userInitiated = false}) async {
    final loc = await local(track);
    if (loc != null) return LyricsLookup(LyricsLookupStatus.found, loc);
    if (!await isOnline()) return const LyricsLookup(LyricsLookupStatus.skipped);
    if (!userInitiated && !await autoOnWifi()) return const LyricsLookup(LyricsLookupStatus.skipped);
    if (!userInitiated && await _isNegative(track)) return const LyricsLookup(LyricsLookupStatus.notFound);
    return _online(track);
  }

  String _negKey(Track t) => 'lyrics.neg.${t.path}';

  Future<bool> _isNegative(Track t) async {
    final key = _negKey(t);
    var at = _negative[key];
    if (at == null && kv != null) {
      at = int.tryParse(await kv!.get(key) ?? '');
      if (at != null) _negative[key] = at;
    }
    return at != null && _now().millisecondsSinceEpoch - at < negativeTtl.inMilliseconds;
  }

  Future<void> _markNegative(Track t) async {
    final at = _now().millisecondsSinceEpoch;
    _negative[_negKey(t)] = at;
    await kv?.set(_negKey(t), '$at');
  }

  Future<LyricsLookup> _online(Track track) async {
    try {
      final body = await _lrclib(track);
      if (body == null) {
        await _markNegative(track);
        return const LyricsLookup(LyricsLookupStatus.notFound);
      }
      final synced = (body['syncedLyrics'] as String?)?.trim() ?? '';
      final plain = (body['plainLyrics'] as String?)?.trim() ?? '';
      final text = synced.isNotEmpty ? synced : plain;
      final lyrics = text.isEmpty ? null : parseLrc(text).lyrics;
      if (lyrics == null || lyrics.isEmpty) {
        await _markNegative(track);
        return const LyricsLookup(LyricsLookupStatus.notFound);
      }
      final saved = await files.writeText(sidecarPath(track.path), text);
      return LyricsLookup(LyricsLookupStatus.found, LyricsResult(lyrics, LyricsSource.lrclib, savedAsLrc: saved));
    } on Object {
      return const LyricsLookup(LyricsLookupStatus.failed);
    }
  }

  static const _headers = {'User-Agent': userAgent, 'Accept': 'application/json'};

  /// Best LRCLIB record or null when definitively not found; throws on failures.
  Future<Map<String, dynamic>?> _lrclib(Track t) async {
    final params = {
      'artist_name': t.displayArtist,
      'track_name': t.title,
      if (t.album.isNotEmpty) 'album_name': t.album,
      if (t.durationMs > 0) 'duration': '${(t.durationMs / 1000).round()}',
    };
    final res = await http.get(Uri.https(_host, '/api/get', params), headers: _headers);
    if (res.status == 200) {
      final j = jsonDecode(res.body);
      if (j is Map<String, dynamic>) return j;
    } else if (res.status != 404) {
      throw StateError('LRCLIB ${res.status}');
    }
    final search = await http.get(
      Uri.https(_host, '/api/search', {'track_name': t.title, 'artist_name': t.displayArtist}),
      headers: _headers,
    );
    if (search.status == 404) return null;
    if (search.status != 200) throw StateError('LRCLIB ${search.status}');
    final list = jsonDecode(search.body);
    if (list is! List) return null;
    Map<String, dynamic>? best;
    var bestScore = -1;
    for (final e in list.whereType<Map<String, dynamic>>()) {
      final hasSynced = ((e['syncedLyrics'] as String?) ?? '').trim().isNotEmpty;
      final hasPlain = ((e['plainLyrics'] as String?) ?? '').trim().isNotEmpty;
      if (!hasSynced && !hasPlain) continue;
      final d = (e['duration'] as num?)?.toDouble();
      final close = d != null && t.durationMs > 0 && (d * 1000 - t.durationMs).abs() <= 3000;
      final score = (hasSynced ? 2 : 0) + (close ? 4 : 0);
      if (score > bestScore) {
        best = e;
        bestScore = score;
      }
    }
    return best;
  }
}
