import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart' show normalizeForSearch;
import 'package:oxwald_library/oxwald_library.dart';

import 'format.dart';

/// How a source track was found on the target device.
enum MatchMethod { path, hash, tags }

class TrackMatch {
  const TrackMatch(this.source, this.target, this.method);

  final CatalogTrack source;
  final Track target;
  final MatchMethod method;
}

/// Result of matching a catalog against a library.
class MatchResult {
  const MatchResult({required this.matches, required this.unmatched});

  final List<TrackMatch> matches;
  final List<CatalogTrack> unmatched;

  /// Source track id → target track id.
  Map<int, int> get idMap => {for (final m in matches) m.source.id: m.target.id};

  int count(MatchMethod m) => matches.where((x) => x.method == m).length;

  int get total => matches.length + unmatched.length;
}

/// Matches transferred tracks to the tracks of this device (§11.2.2) with the
/// cascade
///
/// 1. normalized path (accepted only if it is plausibly the same file: the
///    duration differs by ≤ [tagToleranceMs] or the head hashes are equal),
/// 2. head hash (first 64 KiB) + duration within [hashToleranceMs],
/// 3. artist + title (case/ё-insensitive) + duration within [tagToleranceMs].
///
/// For hash and tag matches, targets already claimed by another source track are
/// used only when no free candidate is left.
class TrackMatcher {
  TrackMatcher(
    Iterable<Track> targets, {
    this.paths = const PathNormalizer(),
    this.hashToleranceMs = 1000,
    this.tagToleranceMs = 2000,
  }) {
    for (final t in targets) {
      _byPath.putIfAbsent(paths.normalize(t.path), () => t);
      final h = t.headHash;
      if (h != null && h.isNotEmpty) _byHash.putIfAbsent(h, () => []).add(t);
      if (t.title.isNotEmpty) _byTags.putIfAbsent(_tagKey(t.artist, t.title), () => []).add(t);
    }
  }

  final PathNormalizer paths;
  final int hashToleranceMs;
  final int tagToleranceMs;
  final _byPath = <String, Track>{};
  final _byHash = <String, List<Track>>{};
  final _byTags = <String, List<Track>>{};

  static String _tagKey(String artist, String title) =>
      '${normalizeForSearch(artist)}\u0001${normalizeForSearch(title)}';

  MatchResult match(Iterable<CatalogTrack> sources) {
    final taken = <int>{};
    final matches = <TrackMatch>[];
    final unmatched = <CatalogTrack>[];
    for (final s in sources) {
      final r = _find(s, taken);
      if (r == null) {
        unmatched.add(s);
      } else {
        taken.add(r.target.id);
        matches.add(r);
      }
    }
    return MatchResult(matches: matches, unmatched: unmatched);
  }

  TrackMatch? _find(CatalogTrack s, Set<int> taken) {
    final byPath = _byPath[paths.normalize(s.path)];
    if (byPath != null) {
      final sameHash = s.headHash != null && s.headHash == byPath.headHash;
      if (sameHash || (byPath.durationMs - s.durationMs).abs() <= tagToleranceMs) {
        return TrackMatch(s, byPath, MatchMethod.path);
      }
    }
    final h = s.headHash;
    if (h != null && h.isNotEmpty) {
      final t = _closest(_byHash[h], s.durationMs, hashToleranceMs, taken);
      if (t != null) return TrackMatch(s, t, MatchMethod.hash);
    }
    if (s.title.isNotEmpty) {
      final t = _closest(_byTags[_tagKey(s.artist, s.title)], s.durationMs, tagToleranceMs, taken);
      if (t != null) return TrackMatch(s, t, MatchMethod.tags);
    }
    return null;
  }

  static Track? _closest(List<Track>? candidates, int durationMs, int tolerance, Set<int> taken) {
    if (candidates == null) return null;
    Track? best;
    var bestKey = 1 << 62;
    for (final t in candidates) {
      final d = (t.durationMs - durationMs).abs();
      if (d > tolerance) continue;
      // Free candidates sort before claimed ones, then by duration distance.
      final key = (taken.contains(t.id) ? tolerance + 1 : 0) + d;
      if (key < bestKey) {
        bestKey = key;
        best = t;
      }
    }
    return best;
  }
}
