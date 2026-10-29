import 'package:oxwald_core/oxwald_core.dart';

/// Sort options of the "All tracks" view (§3.3).
enum TrackSort { title, artist, dateAdded, plays, duration, rating }

/// Quick filters (§3.3).
enum TrackFilterKind { all, neverPlayed, liked, hidden }

/// What a track list should show.
class TrackQuery {
  const TrackQuery({
    this.kind = TrackKind.music,
    this.sort = TrackSort.title,
    this.descending = false,
    this.filter = TrackFilterKind.all,
    this.search = '',
    this.folderId,
    this.artist,
    this.album,
  });

  final TrackKind kind;
  final TrackSort sort;
  final bool descending;
  final TrackFilterKind filter;
  final String search;
  final int? folderId;
  final String? artist;
  final String? album;

  TrackQuery copyWith({TrackSort? sort, bool? descending, TrackFilterKind? filter, String? search}) => TrackQuery(
    kind: kind,
    sort: sort ?? this.sort,
    descending: descending ?? this.descending,
    filter: filter ?? this.filter,
    search: search ?? this.search,
    folderId: folderId,
    artist: artist,
    album: album,
  );
}

/// A track with the per-track numbers lists need.
class TrackListItem {
  const TrackListItem({required this.track, this.plays = 0, this.rating = Rating.none, this.analyzed = false});
  final Track track;
  final int plays;
  final Rating rating;
  final bool analyzed;
}

class FolderNode {
  const FolderNode({required this.id, required this.path, required this.name, required this.trackCount});
  final int id;
  final String path;
  final String name;

  /// Tracks in this folder and all subfolders.
  final int trackCount;
}

enum ArtistSort { name, trackCount, plays }

class ArtistSummary {
  const ArtistSummary({required this.name, required this.albumCount, required this.trackCount, this.plays = 0});
  final String name;
  final int albumCount;
  final int trackCount;
  final int plays;
}

enum AlbumSort { title, year, artist }

class AlbumSummary {
  const AlbumSummary({
    required this.title,
    required this.artist,
    required this.trackCount,
    this.year,
    this.coverRef,
    this.coverPath,
    this.coverSeedTrackId,
  });
  final String title;
  final String artist;
  final int trackCount;
  final int? year;
  final String? coverRef;

  /// File of the cover's track (source of an `embedded` [coverRef]).
  final String? coverPath;
  final int? coverSeedTrackId;
}

/// Totals for the header line "4 830 треков · 312 ч" and the analysis card.
class LibraryCounts {
  const LibraryCounts({required this.tracks, required this.totalMs, this.analyzed = 0});
  final int tracks;
  final int totalMs;
  final int analyzed;
}

/// Read/write access to the music library for UI (implemented in app/lib/integration).
abstract interface class LibraryRepository {
  Stream<List<TrackListItem>> watchTracks(TrackQuery query);
  Stream<List<FolderNode>> watchFolders(int? parentId, {bool sortByCount = false});

  /// Flat list of the folders that directly contain visible music tracks (hidden, missing and books excluded);
  /// [FolderNode.trackCount] is the number of tracks directly in the folder. Sorted by name, or by count (desc).
  Stream<List<FolderNode>> watchMusicFolders({bool sortByCount = false});
  Stream<List<ArtistSummary>> watchArtists({ArtistSort sort = ArtistSort.name});
  Stream<List<AlbumSummary>> watchAlbums({AlbumSort sort = AlbumSort.title, String? artist});
  Stream<LibraryCounts> watchCounts(TrackKind kind);

  Future<List<Track>> tracksByIds(List<int> ids);

  /// Visible music track with the latest counted play, or null when nothing was played yet.
  Future<int?> lastPlayedTrackId();
  Future<void> setHidden(List<int> ids, bool hidden);
  Future<void> setRating(int trackId, Rating rating);
  Future<void> setKind(List<int> ids, TrackKind kind);

  /// Deletes files from storage (platform confirmation may be shown) and the DB.
  Future<void> deleteFiles(List<int> ids);
}
