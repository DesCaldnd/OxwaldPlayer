/// Resolving M3U entries to library tracks (§10.1). Pure Dart.
library;

import 'package:oxwald_core/oxwald_core.dart';

import '../scan/scan_paths.dart';
import 'm3u.dart';

/// Which step matched an entry.
enum M3uMatchKind {
  /// The (normalized) absolute path is a library track.
  exactPath,

  /// The relative path, joined with the playlist's directory.
  relativePath,

  /// Same file name (case-insensitive) and duration within the tolerance
  /// (or no duration in the playlist).
  fileName,

  /// Artist and title from `#EXTINF` (title alone when the duration matches).
  tags,
}

/// Why an entry was not resolved.
enum M3uUnresolvedReason {
  /// No track matched by any step.
  notFound,

  /// A stream/URL (`http://`, `content://`…), not a local file.
  url,
}

class M3uMatch {
  const M3uMatch(this.index, this.entry, this.track, this.kind);

  /// Position of the entry in the playlist.
  final int index;
  final M3uEntry entry;
  final Track track;
  final M3uMatchKind kind;
}

class M3uUnresolved {
  const M3uUnresolved(this.index, this.entry, this.reason);

  final int index;
  final M3uEntry entry;
  final M3uUnresolvedReason reason;
}

/// Result of [M3uResolver.resolve].
class M3uResolution {
  const M3uResolution({required this.matches, required this.unresolved});

  /// Matched entries, in playlist order.
  final List<M3uMatch> matches;

  /// Entries no step matched, in playlist order.
  final List<M3uUnresolved> unresolved;

  /// Track ids in playlist order (repeats kept).
  List<int> get trackIds => [for (final m in matches) m.track.id];

  int get total => matches.length + unresolved.length;
}

/// Matches playlist entries against library [tracks], in this order:
///
/// 1. exact normalized absolute path (`file://` decoded, `/sdcard` aliases),
///    then the same path case-insensitively when that is unambiguous
///    (FAT/exFAT SD cards are case-insensitive);
/// 2. relative path joined with the playlist file's directory (same two
///    sub-steps);
/// 3. file name (case-insensitive) with duration within [toleranceMs] when
///    the entry has one; candidates are ranked by the number of trailing
///    path segments shared with the entry, then by duration difference,
///    then by id. With a known duration and no candidate within tolerance
///    this step fails;
/// 4. artist + title from `#EXTINF` (normalized: case, `ё`, punctuation),
///    ranked by duration difference; a title alone matches only when the
///    duration is known and within tolerance and exactly one track fits.
class M3uResolver {
  M3uResolver(Iterable<Track> tracks, {this.normalizer = const PathNormalizer(), this.toleranceMs = 2000}) {
    for (final t in tracks) {
      final p = normalizer.normalize(t.path);
      _byPath[p] = t;
      (_byLowerPath[p.toLowerCase()] ??= []).add(t);
      (_byName[baseName(p).toLowerCase()] ??= []).add(t);
      final title = normalizeTag(t.title);
      if (title.isEmpty) continue;
      (_byTitle[title] ??= []).add(t);
      for (final a in {normalizeTag(t.artist), normalizeTag(t.albumArtist)}) {
        if (a.isNotEmpty) (_byArtistTitle['$a\u0000$title'] ??= []).add(t);
      }
    }
  }

  final PathNormalizer normalizer;

  /// Duration tolerance of steps 3 and 4.
  final int toleranceMs;

  final _byPath = <String, Track>{};
  final _byLowerPath = <String, List<Track>>{};
  final _byName = <String, List<Track>>{};
  final _byTitle = <String, List<Track>>{};
  final _byArtistTitle = <String, List<Track>>{};

  static final _nonWord = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

  /// Lower case, `ё`→`е`, punctuation and repeated spaces collapsed.
  static String normalizeTag(String s) =>
      s.toLowerCase().replaceAll('ё', 'е').replaceAll(_nonWord, ' ').trim();

  /// Resolves [playlist] read from [playlistPath] (needed for relative entries).
  M3uResolution resolve(M3uPlaylist playlist, {required String playlistPath}) {
    final dir = parentDir(normalizer.normalize(playlistPath));
    final matches = <M3uMatch>[];
    final unresolved = <M3uUnresolved>[];
    for (var i = 0; i < playlist.entries.length; i++) {
      final e = playlist.entries[i];
      if (e.kind == M3uLocationKind.url) {
        unresolved.add(M3uUnresolved(i, e, M3uUnresolvedReason.url));
        continue;
      }
      final m = _match(e, dir);
      if (m == null) {
        unresolved.add(M3uUnresolved(i, e, M3uUnresolvedReason.notFound));
      } else {
        matches.add(M3uMatch(i, e, m.$1, m.$2));
      }
    }
    return M3uResolution(matches: matches, unresolved: unresolved);
  }

  (Track, M3uMatchKind)? _match(M3uEntry e, String dir) {
    switch (e.kind) {
      case M3uLocationKind.absolute:
        if (_path(normalizer.normalize(e.location)) case final t?) return (t, M3uMatchKind.exactPath);
      case M3uLocationKind.relative:
        if (_path(normalizer.normalize('$dir/${e.location}')) case final t?) return (t, M3uMatchKind.relativePath);
      case M3uLocationKind.foreign || M3uLocationKind.url:
        break;
    }
    if (_fileName(e) case final t?) return (t, M3uMatchKind.fileName);
    if (_tags(e) case final t?) return (t, M3uMatchKind.tags);
    return null;
  }

  Track? _path(String p) {
    if (_byPath[p] case final t?) return t;
    final ci = _byLowerPath[p.toLowerCase()];
    return ci != null && ci.length == 1 ? ci.single : null;
  }

  bool _fits(M3uEntry e, Track t) => e.durationMs == null || (t.durationMs - e.durationMs!).abs() <= toleranceMs;

  int _delta(M3uEntry e, Track t) => e.durationMs == null ? 0 : (t.durationMs - e.durationMs!).abs();

  Track? _fileName(M3uEntry e) {
    final name = e.fileName.toLowerCase();
    if (name.isEmpty) return null;
    final cands = (_byName[name] ?? const <Track>[]).where((t) => _fits(e, t)).toList();
    if (cands.isEmpty) return null;
    final segs = e.location.toLowerCase().split('/');
    int shared(Track t) {
      final ts = t.path.toLowerCase().split('/');
      var n = 0;
      while (n < segs.length && n < ts.length && segs[segs.length - 1 - n] == ts[ts.length - 1 - n]) {
        n++;
      }
      return n;
    }

    cands.sort((a, b) {
      final s = shared(b).compareTo(shared(a));
      if (s != 0) return s;
      final d = _delta(e, a).compareTo(_delta(e, b));
      return d != 0 ? d : a.id.compareTo(b.id);
    });
    return cands.first;
  }

  Track? _tags(M3uEntry e) {
    final title = normalizeTag(e.title ?? '');
    if (title.isEmpty) return null;
    final artist = normalizeTag(e.artist ?? '');
    if (artist.isNotEmpty) {
      final cands = (_byArtistTitle['$artist\u0000$title'] ?? const <Track>[]).where((t) => _fits(e, t)).toList();
      if (cands.isNotEmpty) {
        cands.sort((a, b) {
          final d = _delta(e, a).compareTo(_delta(e, b));
          return d != 0 ? d : a.id.compareTo(b.id);
        });
        return cands.first;
      }
    }
    if (e.durationMs == null) return null;
    final byTitle = (_byTitle[title] ?? const <Track>[]).where((t) => _fits(e, t)).toList();
    return byTitle.length == 1 ? byTitle.single : null;
  }
}
