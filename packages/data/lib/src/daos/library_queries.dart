import 'dart:async';

import 'package:drift/drift.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../mappers.dart';
import 'embeddings_dao.dart';
import 'folders_dao.dart';
import 'stats_dao.dart';
import 'tracks_dao.dart';

/// Counted plays and rating of one track.
typedef PlaysAndRating = ({int plays, Rating rating});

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
    this.coverPath,
  });

  final String title;
  final String artist;
  final int trackCount;

  /// Newest year among the tracks.
  final int? year;

  /// Cover of [seedTrackId].
  final String? coverRef;

  /// File of [seedTrackId]: where an `embedded` [coverRef] is extracted from.
  final String? coverPath;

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
const _listColumns =
    't.id, t.path, t.size, t.mtime, t.head_hash, t.duration_ms, t.title, t.artist, t.album_artist, t.album, '
    't.year, t.genre, t.track_no, t.disc_no, t.format, t.bitrate, t.sample_rate, t.cover_ref, t.folder_id, '
    't.kind, t.kind_manual, t.hidden, t.drm_protected, '
    't.rg_track_gain, t.rg_album_gain, t.rg_track_peak, t.rg_album_peak, t.added_at';
final _kinds = {for (final k in TrackKind.values) k.name: k};
final _ratings = {for (final r in Rating.values) r.value: r};

Track _trackOf(Map<String, Object?> d) => Track(
  id: d['id']! as int,
  path: d['path']! as String,
  size: d['size']! as int,
  mtime: d['mtime']! as int,
  headHash: d['head_hash'] as String?,
  durationMs: d['duration_ms']! as int,
  title: d['title']! as String,
  artist: d['artist']! as String,
  albumArtist: d['album_artist']! as String,
  album: d['album']! as String,
  year: d['year'] as int?,
  genre: d['genre']! as String,
  trackNo: d['track_no'] as int?,
  discNo: d['disc_no'] as int?,
  format: d['format']! as String,
  bitrate: d['bitrate'] as int?,
  sampleRate: d['sample_rate'] as int?,
  coverRef: d['cover_ref'] as String?,
  folderId: d['folder_id'] as int?,
  kind: _kinds[d['kind']]!,
  kindManual: d['kind_manual'] != 0,
  hidden: d['hidden'] != 0,
  drmProtected: d['drm_protected'] != 0,
  rgTrackGain: (d['rg_track_gain'] as num?)?.toDouble(),
  rgAlbumGain: (d['rg_album_gain'] as num?)?.toDouble(),
  rgTrackPeak: (d['rg_track_peak'] as num?)?.toDouble(),
  rgAlbumPeak: (d['rg_album_peak'] as num?)?.toDouble(),
  addedAt: d['added_at']! as int,
);

const _visibleSql = 't.kind = ? AND t.hidden = 0 AND t.missing_since IS NULL';

/// Reactive listing/aggregation queries for the library UI. Every query skips
/// tracks whose file is missing.
extension LibraryListingQueries on TracksDao {
  /// Tracks matching all given criteria, unordered (callers sort with their
  /// own collation). [hidden]: false = only visible, true = only hidden,
  /// null = both. [search] works like [TracksDao.search] (every word must
  /// match; empty = no constraint). [artist] matches the display artist,
  /// [folderId] only tracks directly in that folder.
  ///
  /// Reads only the `track` table, so play/rating/analysis updates do not
  /// re-run it; combine with [StatsListingQueries.watchPlaysAndRatings] and
  /// [EmbeddingListingQueries.watchAnalyzedIds]. Raw SQL with direct row
  /// mapping: ~3x faster than a typed select for 20 000 rows.
  Stream<List<Track>> watchListingTracks({
    TrackKind? kind,
    bool? hidden = false,
    bool includeMissing = false,
    String search = '',
    int? folderId,
    String? artist,
    String? album,
  }) {
    final conds = <String>[];
    final vars = <Variable<Object>>[];
    if (!includeMissing) conds.add('t.missing_since IS NULL');
    if (kind != null) {
      conds.add('t.kind = ?');
      vars.add(Variable.withString(kind.name));
    }
    if (hidden != null) conds.add('t.hidden = ${hidden ? 1 : 0}');
    if (folderId != null) {
      conds.add('t.folder_id = ?');
      vars.add(Variable.withInt(folderId));
    }
    if (artist != null) {
      conds.add('$_displayArtistSql = ?');
      vars.add(Variable.withString(artist));
    }
    if (album != null) {
      conds.add('t.album = ?');
      vars.add(Variable.withString(album));
    }
    for (final w in normalizeForSearch(search).split(RegExp(r'\s+')).where((w) => w.isNotEmpty)) {
      conds.add("t.search_text LIKE ? ESCAPE '\\'");
      vars.add(Variable.withString('%${escapeLike(w)}%'));
    }
    return customSelect(
      'SELECT $_listColumns FROM track t${conds.isEmpty ? '' : ' WHERE ${conds.join(' AND ')}'}',
      variables: vars,
      readsFrom: {tracks},
    ).watch().map((rows) => [for (final r in rows) _trackOf(r.data)]);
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
        'SELECT g.*, c.cover_ref AS cover, c.path AS cover_path FROM ('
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
              coverPath: r.read<String?>('cover_path'),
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

/// Reactive stats queries for list views.
extension StatsListingQueries on StatsDao {
  /// Track id → plays and rating, for tracks with a play or a rating
  /// (others are absent: 0 plays, [Rating.none]).
  Stream<Map<int, PlaysAndRating>> watchPlaysAndRatings() =>
      customSelect(
        'SELECT track_id, plays, rating FROM track_stats WHERE plays <> 0 OR rating <> 0',
        readsFrom: {trackStats},
      ).watch().map(
        (rows) => {
          for (final r in rows)
            r.data['track_id']! as int: (
              plays: r.data['plays']! as int,
              rating: _ratings[r.data['rating']] ?? Rating.none,
            ),
        },
      );
}

/// Reactive embedding queries for list views.
extension EmbeddingListingQueries on EmbeddingsDao {
  /// Ids of tracks with an embedding of any model version.
  Stream<Set<int>> watchAnalyzedIds() => customSelect(
    'SELECT track_id FROM embedding',
    readsFrom: {embeddings},
  ).watch().map((rows) => {for (final r in rows) r.data['track_id']! as int});
}

/// Reactive folder queries.
extension FolderListingQueries on FoldersDao {
  /// [FoldersDao.withTrackCounts], re-run whenever folders or tracks change.
  /// Bursts of changes that arrive while a query runs are coalesced.
  Stream<List<FolderWithCount>> watchWithTrackCounts({TrackKind? kind}) =>
      _watchCoalesced(attachedDatabase, [folders, tracks], () => withTrackCounts(kind: kind));

  /// [FoldersDao.withDirectTrackCounts], re-run whenever folders or tracks change (coalesced like
  /// [watchWithTrackCounts]).
  Stream<List<FolderWithCount>> watchWithDirectTrackCounts({TrackKind? kind}) =>
      _watchCoalesced(attachedDatabase, [folders, tracks], () => withDirectTrackCounts(kind: kind));
}

Stream<T> _watchCoalesced<T>(GeneratedDatabase db, List<TableInfo<Table, dynamic>> tables, Future<T> Function() query) {
  StreamSubscription<void>? sub;
  late final StreamController<T> out;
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
        final v = await query();
        if (!out.isClosed) out.add(v);
      } catch (e, s) {
        if (!out.isClosed) out.addError(e, s);
      }
    } while (dirty && !out.isClosed);
    running = false;
  }

  out = StreamController<T>(
    onListen: () {
      sub = db.tableUpdates(TableUpdateQuery.onAllTables(tables)).listen((_) => run());
      run();
    },
    onCancel: () async {
      await sub?.cancel();
      await out.close();
    },
  );
  return out.stream;
}
