/// Playlist cover: custom image or a collage of item covers (§10.1).
library;

import 'package:oxwald_core/oxwald_core.dart';

/// What to draw as a playlist cover.
class PlaylistCover {
  const PlaylistCover.custom(String this.custom) : refs = const [];
  const PlaylistCover.collage(this.refs) : custom = null;

  /// User-chosen image (wins over the collage).
  final String? custom;

  /// Up to four distinct track cover refs for a 2×2 collage (fewer when the
  /// playlist has fewer distinct covers; empty → placeholder).
  final List<String> refs;

  bool get isCustom => custom != null;
  bool get isEmpty => custom == null && refs.isEmpty;

  @override
  bool operator ==(Object other) =>
      other is PlaylistCover &&
      other.custom == custom &&
      other.refs.length == refs.length &&
      Iterable<int>.generate(refs.length).every((i) => other.refs[i] == refs[i]);

  @override
  int get hashCode => Object.hash(custom, Object.hashAll(refs));

  @override
  String toString() => isCustom ? 'PlaylistCover.custom($custom)' : 'PlaylistCover.collage($refs)';
}

/// Picks the cover for a playlist whose items are [tracks] (in order).
///
/// A non-empty [custom] wins. Otherwise up to [count] distinct cover refs are
/// taken in item order, one per album first (album key: album artist or
/// artist + album, case-insensitive; tracks without an album count as their
/// own album), then — if albums run out — further distinct refs from albums
/// already used.
PlaylistCover selectPlaylistCover(Iterable<Track> tracks, {String? custom, int count = 4}) {
  if (custom != null && custom.isNotEmpty) return PlaylistCover.custom(custom);
  final refs = <String>[];
  final usedRefs = <String>{};
  final usedAlbums = <String>{};
  final leftovers = <String>[];
  for (final t in tracks) {
    if (refs.length >= count) break;
    final ref = t.coverRef;
    if (ref == null || ref.isEmpty || usedRefs.contains(ref)) continue;
    final album = t.album.trim().toLowerCase();
    final key = album.isEmpty
        ? '\u0000$ref'
        : '${(t.albumArtist.isNotEmpty ? t.albumArtist : t.artist).trim().toLowerCase()}\u0000$album';
    if (usedAlbums.add(key)) {
      usedRefs.add(ref);
      refs.add(ref);
    } else if (!leftovers.contains(ref)) {
      leftovers.add(ref);
    }
  }
  for (final ref in leftovers) {
    if (refs.length >= count) break;
    if (usedRefs.add(ref)) refs.add(ref);
  }
  return PlaylistCover.collage(List.unmodifiable(refs));
}
