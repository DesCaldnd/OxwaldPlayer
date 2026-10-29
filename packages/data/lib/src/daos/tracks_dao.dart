import 'package:drift/drift.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../database.dart';
import '../mappers.dart';
import '../tables.dart';

part 'tracks_dao.g.dart';

/// Filter for library listings.
class TrackFilter {
  const TrackFilter({
    this.kind,
    this.hidden = false,
    this.likedOnly = false,
    this.neverPlayed = false,
  });

  /// Only tracks of this kind; null = any.
  final TrackKind? kind;

  /// `false` (default) hides hidden tracks, `true` returns only hidden ones,
  /// null returns both.
  final bool? hidden;

  /// Only tracks rated [Rating.like].
  final bool likedOnly;

  /// Only tracks without counted plays.
  final bool neverPlayed;
}

/// Escapes `%`, `_` and `\` for a LIKE pattern used with `ESCAPE '\'`.
String escapeLike(String s) => s
    .replaceAll(r'\', r'\\')
    .replaceAll('%', r'\%')
    .replaceAll('_', r'\_');

@DriftAccessor(tables: [Tracks, TrackStats, Folders])
class TracksDao extends DatabaseAccessor<OxwaldDatabase> with _$TracksDaoMixin {
  TracksDao(super.attachedDatabase);

  static const _chunk = 500;

  /// Inserts new tracks or updates existing ones matched by `path`.
  ///
  /// For existing rows `id`, `added_at`, `hidden` and `kind_manual` are kept,
  /// and `kind` is kept when it was set manually. Ids of new tracks are always
  /// assigned by the database. Returns the row ids in input order.
  Future<List<int>> upsertAll(Iterable<Track> input) {
    final list = input.toList();
    return transaction(() async {
      final existing = <String, TrackRow>{};
      final paths = list.map((t) => t.path).toSet().toList();
      for (var i = 0; i < paths.length; i += _chunk) {
        final part = paths.sublist(
          i,
          i + _chunk > paths.length ? paths.length : i + _chunk,
        );
        final rows = await (select(
          tracks,
        )..where((t) => t.path.isIn(part))).get();
        for (final r in rows) {
          existing[r.path] = r;
        }
      }
      final ids = <int>[];
      for (final t in list) {
        final old = existing[t.path];
        final c = t.toCompanion().copyWith(id: const Value.absent());
        if (old == null) {
          final row = await into(tracks).insertReturning(c);
          existing[row.path] = row;
          ids.add(row.id);
        } else {
          await (update(
            tracks,
          )..where((r) => r.id.equals(old.id))).write(
            c.copyWith(
              addedAt: const Value.absent(),
              hidden: const Value.absent(),
              kindManual: const Value.absent(),
              kind: old.kindManual ? const Value.absent() : c.kind,
            ),
          );
          ids.add(old.id);
        }
      }
      return ids;
    });
  }

  /// Replaces all columns of the row with `track.id` (e.g. after a move was
  /// detected and the path changed). Returns false when no such row.
  Future<bool> updateTrack(Track track) async {
    final n = await (update(tracks)..where((t) => t.id.equals(track.id)))
        .write(track.toCompanion().copyWith(id: const Value.absent()));
    return n > 0;
  }

  Future<Track?> byId(int id) async => (await (select(
    tracks,
  )..where((t) => t.id.equals(id))).getSingleOrNull())?.toModel();

  /// Tracks for [ids], in the order of [ids] (missing ids are skipped).
  Future<List<Track>> byIds(List<int> ids) async {
    final found = <int, Track>{};
    for (var i = 0; i < ids.length; i += _chunk) {
      final part = ids.sublist(
        i,
        i + _chunk > ids.length ? ids.length : i + _chunk,
      );
      final rows = await (select(tracks)..where((t) => t.id.isIn(part))).get();
      for (final r in rows) {
        found[r.id] = r.toModel();
      }
    }
    return [
      for (final id in ids)
        if (found[id] case final t?) t,
    ];
  }

  Future<Track?> byPath(String path) async => (await (select(
    tracks,
  )..where((t) => t.path.equals(path))).getSingleOrNull())?.toModel();

  /// Candidates for move detection (§3.1.3): same head hash and duration
  /// within [toleranceMs].
  Future<List<Track>> byHeadHash(
    String headHash,
    int durationMs, {
    int toleranceMs = 1000,
  }) async {
    final rows =
        await (select(tracks)..where(
              (t) =>
                  t.headHash.equals(headHash) &
                  t.durationMs.isBetweenValues(
                    durationMs - toleranceMs,
                    durationMs + toleranceMs,
                  ),
            ))
            .get();
    return rows.map((r) => r.toModel()).toList();
  }

  JoinedSelectStatement<HasResultSet, dynamic> _filtered(TrackFilter f) {
    final q = select(tracks).join([
      leftOuterJoin(trackStats, trackStats.trackId.equalsExp(tracks.id)),
    ]);
    final conds = <Expression<bool>>[];
    if (f.kind case final k?) conds.add(tracks.kind.equalsValue(k));
    if (f.hidden case final h?) conds.add(tracks.hidden.equals(h));
    if (f.likedOnly) conds.add(trackStats.rating.equalsValue(Rating.like));
    if (f.neverPlayed) {
      conds.add(trackStats.plays.isNull() | trackStats.plays.equals(0));
    }
    if (conds.isNotEmpty) q.where(conds.reduce((a, b) => a & b));
    q.orderBy([
      OrderingTerm.asc(tracks.artist),
      OrderingTerm.asc(tracks.album),
      OrderingTerm.asc(tracks.discNo),
      OrderingTerm.asc(tracks.trackNo),
      OrderingTerm.asc(tracks.title),
      OrderingTerm.asc(tracks.id),
    ]);
    return q;
  }

  List<Track> _map(List<TypedResult> rows) =>
      rows.map((r) => r.readTable(tracks).toModel()).toList();

  /// All tracks matching [filter], ordered by artist/album/disc/track/title.
  Future<List<Track>> all([TrackFilter filter = const TrackFilter()]) async =>
      _map(await _filtered(filter).get());

  /// Reactive variant of [all].
  Stream<List<Track>> watchAll([TrackFilter filter = const TrackFilter()]) =>
      _filtered(filter).watch().map(_map);

  /// Case-insensitive (Unicode/Cyrillic-safe) search over title, artist,
  /// album artist, album and path. Every whitespace-separated word of [query]
  /// must match. An empty query returns nothing.
  Future<List<Track>> search(
    String query, {
    TrackFilter filter = const TrackFilter(),
    int? limit,
  }) async {
    final words = normalizeForSearch(
      query,
    ).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return const [];
    final q = _filtered(filter);
    for (final w in words) {
      q.where(tracks.searchText.like('%${escapeLike(w)}%', escapeChar: r'\'));
    }
    if (limit != null) q.limit(limit);
    return _map(await q.get());
  }

  /// Sets the kind manually (§4.1) — later scans won't override it.
  Future<void> setKindManual(List<int> ids, TrackKind kind) =>
      (update(tracks)..where((t) => t.id.isIn(ids))).write(
        TracksCompanion(kind: Value(kind), kindManual: const Value(true)),
      );

  /// Drops the manual flag so the classifier decides again.
  Future<void> clearKindManual(List<int> ids) =>
      (update(tracks)..where((t) => t.id.isIn(ids))).write(
        const TracksCompanion(kindManual: Value(false)),
      );

  Future<void> setHidden(List<int> ids, bool hidden) =>
      (update(tracks)..where(
            (t) => t.id.isIn(ids),
          ))
          .write(TracksCompanion(hidden: Value(hidden)));

  /// Deletes tracks; embeddings, stats, play events and playlist items
  /// cascade. Returns the number of deleted rows.
  Future<int> deleteByIds(List<int> ids) =>
      (delete(tracks)..where((t) => t.id.isIn(ids))).go();

  /// Tracks directly in [folderId], or also in sub-folders when [recursive].
  Future<List<Track>> tracksInFolder(
    int folderId, {
    bool recursive = false,
  }) async {
    final SimpleSelectStatement<$TracksTable, TrackRow> q;
    if (!recursive) {
      q = select(tracks)..where((t) => t.folderId.equals(folderId));
    } else {
      final folder = await (select(
        folders,
      )..where((f) => f.id.equals(folderId))).getSingleOrNull();
      if (folder == null) return const [];
      // Binary range: every path starting with "<folder>/" sorts between
      // "<folder>/" and "<folder>0" ('0' is the code point after '/').
      final p = folder.path;
      q = select(tracks)
        ..where(
          (t) =>
              t.folderId.equals(folderId) |
              (t.path.isBiggerThanValue('$p/') &
                  t.path.isSmallerThanValue('${p}0')),
        );
    }
    q.orderBy([(t) => OrderingTerm.asc(t.path)]);
    return (await q.get()).map((r) => r.toModel()).toList();
  }

  /// All paths with their mtime/size — for fast incremental scans.
  Future<Map<String, ({int id, int size, int mtime})>> fileIndex() async {
    final rows = await select(tracks).get();
    return {
      for (final r in rows) r.path: (id: r.id, size: r.size, mtime: r.mtime),
    };
  }
}
