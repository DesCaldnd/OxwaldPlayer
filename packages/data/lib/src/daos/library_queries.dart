import 'dart:async';

import 'package:drift/drift.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../mappers.dart';
import 'folders_dao.dart';
import 'tracks_dao.dart';

/// A track plus the per-track numbers library lists show (§3.3).
class TrackListRow {
  const TrackListRow(this.track, {this.plays = 0, this.rating = Rating.none, this.analyzed = false});

  final Track track;

  /// Counted plays (0 without a stats row).
  final int plays;
  final Rating rating;

  /// Has an embedding (of any model version).
  final bool analyzed;
}

/// One artist of the library: tracks grouped by display artist (track
/// artist, else album artist).
class ArtistAggregate {
  const ArtistAggregate({required this.name, required this.albumCount, required this.trackCount, required this.plays});

  final String name;
  final int albumCount;
  final int trackCount;
  final int plays;
}

/// One album: tracks grouped by (album, display artist).
class AlbumAggregate {
  const AlbumAggregate({
    required this.title,
    required this.artist,
    required this.trackCount,
    required this.seedTrackId,
    this.year,
    this.coverRef,
  });

  final String title;
  final String artist;
  final int trackCount;

  /// Newest year among the tracks.
  final int? year;

  /// Cover of [seedTrackId].
  final String? coverRef;

  /// First (lowest id) track that has a cover, else the first track.
  final int seedTrackId;
}

/// Totals of visible tracks of one kind.
class TrackTotals {
  const TrackTotals({required this.count, required this.totalMs, required this.analyzed});

  final int count;
  final int totalMs;

  /// Tracks with an embedding.
  final int analyzed;
}

const _displayArtistSql = "CASE WHEN t.artist <> '' THEN t.artist ELSE t.album_artist END";
const _visibleSql = 't.kind = ? AND t.hidden = 0 AND t.missing_since IS NULL';

/// Reactive listing/aggregation queries for the library UI. Every query skips
/// tracks whose file is missing.
extension LibraryListingQueries on TracksDao {
  /// Tracks matching all given criteria, unordered (callers sort with their
  /// own collation). [search] works like [TracksDao.search] (every word must
  /// match; empty = no constraint). [artist] matches the display artist,
  /// [folderId] only tracks directly in that folder.
  Stream<List<TrackListRow>> watchListing({
    TrackFilter filter = const TrackFilter(),
    String search = '',
    int? folderId,
    String? artist,
    String? album,
  }) {
    final analyzed = embeddings.trackId.isNotNull();
    final q = select(tracks).join([
      leftOuterJoin(trackStats, trackStats.trackId.equalsExp(tracks.id)),
      leftOuterJoin(embeddings, embeddings.trackId.equalsExp(tracks.id), useColumns: false),
    ])..addColumns([analyzed]);
    final conds = <Expression<bool>>[];
    if (!filter.includeMissing) conds.add(tracks.missingSince.isNull());
    if (filter.kind case final k?) conds.add(tracks.kind.equalsValue(k));
    if (filter.hidden case final h?) conds.add(tracks.hidden.equals(h));
    if (filter.likedOnly) conds.add(trackStats.rating.equalsValue(Rating.like));
    if (filter.neverPlayed) conds.add(trackStats.plays.isNull() | trackStats.plays.equals(0));
    if (folderId != null) conds.add(tracks.folderId.equals(folderId));
    if (artist != null) {
      conds.add(tracks.artist.equals(artist) | (tracks.artist.equals('') & tracks.albumArtist.equals(artist)));
    }
    if (album != null) conds.add(tracks.album.equals(album));
    for (final w in normalizeForSearch(search).split(RegExp(r'\s+')).where((w) => w.isNotEmpty)) {
      conds.add(tracks.searchText.like('%${escapeLike(w)}%', escapeChar: r'\'));
    }
    if (conds.isNotEmpty) q.where(conds.reduce((a, b) => a & b));
    return q.watch().map(
      (rows) => [
        for (final r in rows)
          TrackListRow(
            r.readTable(tracks).toModel(),
            plays: r.readTableOrNull(trackStats)?.plays ?? 0,
            rating: r.readTableOrNull(trackStats)?.rating ?? Rating.none,
            analyzed: r.read(analyzed)!,
          ),
      ],
    );
  }

  /// Visible (not hidden) tracks of [kind] grouped by display artist,
  /// unordered.
  Stream<List<ArtistAggregate>> watchArtistAggregates({TrackKind kind = TrackKind.music}) =>
      customSelect(
        'SELECT $_displayArtistSql AS display_name, COUNT(DISTINCT t.album) AS albums, COUNT(*) AS n, '
        'COALESCE(SUM(s.plays), 0) AS plays '
        'FROM track t LEFT JOIN track_stats s ON s.track_id = t.id '
        'WHERE $_visibleSql GROUP BY display_name',
        variables: [Variable.withString(kind.name)],
        readsFrom: {tracks, trackStats},
      ).watch().map(
        (rows) => [
          for (final r in rows)
            ArtistAggregate(
              name: r.read<String>('display_name'),
              albumCount: r.read<int>('albums'),
              trackCount: r.read<int>('n'),
              plays: r.read<int>('plays'),
            ),
        ],
      );

  /// Visible tracks of [kind] grouped by (album, display artist), optionally
  /// only of one display [artist]; unordered.
  Stream<List<AlbumAggregate>> watchAlbumAggregates({TrackKind kind = TrackKind.music, String? artist}) =>
      customSelect(
        'SELECT g.*, c.cover_ref AS cover FROM ('
        'SELECT t.album AS album_title, $_displayArtistSql AS album_artist_name, COUNT(*) AS n, MAX(t.year) AS year, '
        'COALESCE(MIN(CASE WHEN t.cover_ref IS NOT NULL THEN t.id END), MIN(t.id)) AS seed '
        'FROM track t WHERE $_visibleSql${artist == null ? '' : ' AND $_displayArtistSql = ?'} '
        'GROUP BY t.album, $_displayArtistSql) g LEFT JOIN track c ON c.id = g.seed',
        variables: [Variable.withString(kind.name), if (artist != null) Variable.withString(artist)],
        readsFrom: {tracks},
      ).watch().map(
        (rows) => [
          for (final r in rows)
            AlbumAggregate(
              title: r.read<String>('album_title'),
              artist: r.read<String>('album_artist_name'),
              trackCount: r.read<int>('n'),
              year: r.read<int?>('year'),
              coverRef: r.read<String?>('cover'),
              seedTrackId: r.read<int>('seed'),
            ),
        ],
      );

  /// Count, total duration and analyzed count of visible tracks of [kind].
  Stream<TrackTotals> watchTotals(TrackKind kind) =>
      customSelect(
        'SELECT COUNT(*) AS n, COALESCE(SUM(t.duration_ms), 0) AS ms, COUNT(e.track_id) AS analyzed '
        'FROM track t LEFT JOIN embedding e ON e.track_id = t.id WHERE $_visibleSql',
        variables: [Variable.withString(kind.name)],
        readsFrom: {tracks, embeddings},
      ).watchSingle().map(
        (r) => TrackTotals(count: r.read<int>('n'), totalMs: r.read<int>('ms'), analyzed: r.read<int>('analyzed')),
      );
}

/// Reactive folder queries.
extension FolderListingQueries on FoldersDao {
  /// [FoldersDao.withTrackCounts], re-run whenever folders or tracks change.
  /// Bursts of changes that arrive while a query runs are coalesced.
  Stream<List<FolderWithCount>> watchWithTrackCounts({TrackKind? kind}) {
    StreamSubscription<void>? sub;
    late final StreamController<List<FolderWithCount>> out;
    var running = false;
    var dirty = false;
    Future<void> run() async {
      if (running) {
        dirty = true;
        return;
      }
      running = true;
      do {
        dirty = false;
        try {
          final v = await withTrackCounts(kind: kind);
          if (!out.isClosed) out.add(v);
        } catch (e, s) {
          if (!out.isClosed) out.addError(e, s);
        }
      } while (dirty && !out.isClosed);
      running = false;
    }

    out = StreamController<List<FolderWithCount>>(
      onListen: () {
        sub = attachedDatabase.tableUpdates(TableUpdateQuery.onAllTables([folders, tracks])).listen((_) => run());
        run();
      },
      onCancel: () async {
        await sub?.cancel();
        await out.close();
      },
    );
    return out.stream;
  }
}
