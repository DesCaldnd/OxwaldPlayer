import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';

import '../../domain/library_repository.dart';
import 'file_deleter.dart';
import 'library_collation.dart';
import 'track_list_view.dart';

/// [LibraryRepository] over the drift database.
///
/// Filtering, joins and aggregation run in SQL; text ordering runs in Dart
/// with [LibraryCollator] (`#` → А–Я → A–Z, case-insensitive, ё = е), which
/// SQLite cannot do without a custom collation. Tracks whose file is missing
/// are never listed. Every `watch*` stream re-emits when the tables it reads
/// change.
class DbLibraryRepository implements LibraryRepository {
  DbLibraryRepository(this._db, {FileDeleter fileDeleter = const IoFileDeleter(), LibraryCollator? collator})
    : _deleter = fileDeleter,
      _collator = collator ?? LibraryCollator();

  final OxwaldDatabase _db;
  final FileDeleter _deleter;
  final LibraryCollator _collator;

  /// Kind whose tracks the folder, artist and album views show.
  static const _groupingKind = TrackKind.music;

  // ------------------------------------------------------------------ tracks

  /// Tracks come from a `track`-only query; plays/ratings and analysis
  /// state are separate small queries joined in Dart (see [TrackListView]),
  /// so a rating or a finished analysis does not re-read 20 000 rows.
  @override
  Stream<List<TrackListItem>> watchTracks(TrackQuery query) => TrackListView.watch(
    query: query,
    collator: _collator,
    tracks: _db.tracksDao.watchListingTracks(
      kind: query.kind,
      hidden: query.filter == TrackFilterKind.hidden,
      search: query.search,
      folderId: query.folderId,
      artist: query.artist,
      album: query.album,
    ),
    stats: _db.statsDao.watchPlaysAndRatings(),
    analyzed: _db.embeddingsDao.watchAnalyzedIds(),
  );

  // ----------------------------------------------------------------- folders

  /// Children of [parentId] (null = top level) that contain visible music,
  /// with recursive counts. Chains of folders without own tracks and with a
  /// single non-empty subfolder are collapsed to the deepest one, and the top
  /// level skips wrappers like `/storage/emulated/0` that only hold folders.
  @override
  Stream<List<FolderNode>> watchFolders(int? parentId, {bool sortByCount = false}) =>
      _db.foldersDao.watchWithTrackCounts(kind: _groupingKind).map((all) => _folderLevel(all, parentId, sortByCount));

  @override
  Stream<List<FolderNode>> watchMusicFolders({bool sortByCount = false}) =>
      _db.foldersDao.watchWithDirectTrackCounts(kind: _groupingKind).map((all) {
        final nodes = [
          for (final f in all)
            FolderNode(id: f.folder.id, path: f.folder.path, name: _baseName(f.folder.path), trackCount: f.direct),
        ];
        nodes.sort((a, b) => _compareFolders(a, b, sortByCount));
        return nodes;
      });

  int _compareFolders(FolderNode a, FolderNode b, bool sortByCount) {
    if (sortByCount) {
      final c = b.trackCount.compareTo(a.trackCount);
      if (c != 0) return c;
    }
    final c = _collator.compare(a.name, b.name);
    return c != 0 ? c : a.path.compareTo(b.path);
  }

  List<FolderNode> _folderLevel(List<FolderWithCount> all, int? parentId, bool sortByCount) {
    final byParent = <int?, List<FolderWithCount>>{};
    for (final f in all) {
      if (f.total > 0) byParent.putIfAbsent(f.folder.parentId, () => []).add(f);
    }
    FolderWithCount collapse(FolderWithCount f) {
      var cur = f;
      while (cur.direct == 0) {
        final kids = byParent[cur.folder.id] ?? const [];
        if (kids.length != 1) break;
        cur = kids.single;
      }
      return cur;
    }

    var level = [for (final f in byParent[parentId] ?? const <FolderWithCount>[]) collapse(f)];
    if (parentId == null) {
      while (level.length == 1 && level.single.direct == 0) {
        level = [for (final f in byParent[level.single.folder.id]!) collapse(f)];
      }
    }
    final nodes = [
      for (final f in level)
        FolderNode(id: f.folder.id, path: f.folder.path, name: _baseName(f.folder.path), trackCount: f.total),
    ];
    nodes.sort((a, b) => _compareFolders(a, b, sortByCount));
    return nodes;
  }

  static String _baseName(String path) {
    final i = path.lastIndexOf('/');
    return i < 0 ? path : path.substring(i + 1);
  }

  // --------------------------------------------------------- artists / albums

  @override
  Stream<List<ArtistSummary>> watchArtists({ArtistSort sort = ArtistSort.name}) =>
      _db.tracksDao.watchArtistAggregates(kind: _groupingKind).map((rows) {
        final list = [
          for (final r in rows)
            ArtistSummary(name: r.name, albumCount: r.albumCount, trackCount: r.trackCount, plays: r.plays),
        ];
        list.sort((a, b) {
          final c = switch (sort) {
            ArtistSort.name => 0,
            ArtistSort.trackCount => b.trackCount.compareTo(a.trackCount),
            ArtistSort.plays => b.plays.compareTo(a.plays),
          };
          return c != 0 ? c : _collator.compare(a.name, b.name);
        });
        return list;
      });

  @override
  Stream<List<AlbumSummary>> watchAlbums({AlbumSort sort = AlbumSort.title, String? artist}) =>
      _db.tracksDao.watchAlbumAggregates(kind: _groupingKind, artist: artist).map((rows) {
        final list = [
          for (final r in rows)
            AlbumSummary(
              title: r.title,
              artist: r.artist,
              trackCount: r.trackCount,
              year: r.year,
              coverRef: r.coverRef,
              coverPath: r.coverPath,
              coverSeedTrackId: r.seedTrackId,
            ),
        ];
        int byTitle(AlbumSummary a, AlbumSummary b) {
          final c = _collator.compare(a.title, b.title);
          return c != 0 ? c : _collator.compare(a.artist, b.artist);
        }

        list.sort(
          (a, b) => switch (sort) {
            AlbumSort.title => byTitle(a, b),
            // Newest first, undated last.
            AlbumSort.year => switch ((b.year ?? -1).compareTo(a.year ?? -1)) {
              0 => byTitle(a, b),
              final c => c,
            },
            AlbumSort.artist => switch (_collator.compare(a.artist, b.artist)) {
              0 => byTitle(a, b),
              final c => c,
            },
          },
        );
        return list;
      });

  @override
  Stream<LibraryCounts> watchCounts(TrackKind kind) => _db.tracksDao
      .watchTotals(kind)
      .map((t) => LibraryCounts(tracks: t.count, totalMs: t.totalMs, analyzed: t.analyzed));

  // ------------------------------------------------------------------ writes

  @override
  Future<List<Track>> tracksByIds(List<int> ids) => _db.tracksDao.byIds(ids);

  @override
  Future<int?> lastPlayedTrackId() async {
    final row = await _db
        .customSelect(
          'SELECT s.track_id AS id FROM track_stats s JOIN track t ON t.id = s.track_id '
          "WHERE s.last_played IS NOT NULL AND t.kind = 'music' AND NOT t.hidden AND t.missing_since IS NULL "
          'ORDER BY s.last_played DESC LIMIT 1',
          readsFrom: {_db.trackStats, _db.tracks},
        )
        .getSingleOrNull();
    return row?.read<int>('id');
  }

  @override
  Future<void> setHidden(List<int> ids, bool hidden) async {
    if (ids.isEmpty) return;
    await _db.tracksDao.setHidden(ids, hidden);
  }

  @override
  Future<void> setRating(int trackId, Rating rating) => _db.statsDao.setRating(trackId, rating);

  @override
  Future<void> setKind(List<int> ids, TrackKind kind) async {
    if (ids.isEmpty) return;
    await _db.tracksDao.setKindManual(ids, kind);
  }

  /// Deletes the files through the [FileDeleter], then the rows of the
  /// tracks whose file is gone (declined or failed files keep their track).
  @override
  Future<void> deleteFiles(List<int> ids) async {
    if (ids.isEmpty) return;
    final tracks = await _db.tracksDao.byIds(ids, includeMissing: true);
    if (tracks.isEmpty) return;
    final gone = await _deleter.delete([for (final t in tracks) t.path]);
    final doomed = [
      for (final t in tracks)
        if (gone.contains(t.path)) t.id,
    ];
    if (doomed.isNotEmpty) await _db.tracksDao.deleteByIds(doomed);
  }
}
