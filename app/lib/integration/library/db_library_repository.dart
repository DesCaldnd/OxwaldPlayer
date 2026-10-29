import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';

import '../../domain/library_repository.dart';
import 'file_deleter.dart';
import 'library_collation.dart';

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

  @override
  Stream<List<TrackListItem>> watchTracks(TrackQuery query) {
    final filter = switch (query.filter) {
      TrackFilterKind.all => TrackFilter(kind: query.kind),
      TrackFilterKind.neverPlayed => TrackFilter(kind: query.kind, neverPlayed: true),
      TrackFilterKind.liked => TrackFilter(kind: query.kind, likedOnly: true),
      TrackFilterKind.hidden => TrackFilter(kind: query.kind, hidden: true),
    };
    return _db.tracksDao
        .watchListing(
          filter: filter,
          search: query.search,
          folderId: query.folderId,
          artist: query.artist,
          album: query.album,
        )
        .map((rows) => sortTracks(rows, query.sort, descending: query.descending));
  }

  /// Orders [rows] by [sort]; ties fall back to title, then id (ascending
  /// whatever [descending] says). Exposed for benchmarks and tests.
  List<TrackListItem> sortTracks(List<TrackListRow> rows, TrackSort sort, {bool descending = false}) {
    final entries = [for (final r in rows) _Entry(r, _collator.key(r.track.title))];
    final sign = descending ? -1 : 1;
    int byTitle(_Entry a, _Entry b) {
      final c = a.title.compareTo(b.title);
      return c != 0 ? c : a.row.track.id.compareTo(b.row.track.id);
    }

    int Function(_Entry, _Entry) primary(int Function(TrackListRow) value) => (a, b) {
      final c = value(a.row).compareTo(value(b.row)) * sign;
      return c != 0 ? c : byTitle(a, b);
    };

    final int Function(_Entry, _Entry) compare;
    switch (sort) {
      case TrackSort.title:
        compare = (a, b) {
          final c = a.title.compareTo(b.title) * sign;
          return c != 0 ? c : a.row.track.id.compareTo(b.row.track.id);
        };
      case TrackSort.artist:
        for (final e in entries) {
          e.artist = _collator.key(e.row.track.displayArtist);
          e.album = _collator.key(e.row.track.album);
        }
        compare = (a, b) {
          var c = a.artist.compareTo(b.artist) * sign;
          if (c != 0) return c;
          c = a.album.compareTo(b.album);
          if (c != 0) return c;
          c = (a.row.track.discNo ?? 0).compareTo(b.row.track.discNo ?? 0);
          if (c != 0) return c;
          c = (a.row.track.trackNo ?? 0).compareTo(b.row.track.trackNo ?? 0);
          return c != 0 ? c : byTitle(a, b);
        };
      case TrackSort.dateAdded:
        compare = primary((r) => r.track.addedAt);
      case TrackSort.plays:
        compare = primary((r) => r.plays);
      case TrackSort.duration:
        compare = primary((r) => r.track.durationMs);
      case TrackSort.rating:
        compare = primary((r) => r.rating.value);
    }
    entries.sort(compare);
    return [
      for (final e in entries)
        TrackListItem(track: e.row.track, plays: e.row.plays, rating: e.row.rating, analyzed: e.row.analyzed),
    ];
  }

  // ----------------------------------------------------------------- folders

  /// Children of [parentId] (null = top level) that contain visible music,
  /// with recursive counts. Chains of folders without own tracks and with a
  /// single non-empty subfolder are collapsed to the deepest one, and the top
  /// level skips wrappers like `/storage/emulated/0` that only hold folders.
  @override
  Stream<List<FolderNode>> watchFolders(int? parentId, {bool sortByCount = false}) =>
      _db.foldersDao.watchWithTrackCounts(kind: _groupingKind).map((all) => _folderLevel(all, parentId, sortByCount));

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
    nodes.sort((a, b) {
      if (sortByCount) {
        final c = b.trackCount.compareTo(a.trackCount);
        if (c != 0) return c;
      }
      final c = _collator.compare(a.name, b.name);
      return c != 0 ? c : a.path.compareTo(b.path);
    });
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
            AlbumSort.year => switch ((a.year, b.year)) {
              (final x?, final y?) when x != y => y.compareTo(x),
              (null, _?) => 1,
              (_?, null) => -1,
              _ => byTitle(a, b),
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

class _Entry {
  _Entry(this.row, this.title);

  final TrackListRow row;
  final String title;
  String artist = '';
  String album = '';
}
