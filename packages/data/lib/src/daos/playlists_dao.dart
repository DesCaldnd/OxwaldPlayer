import 'package:drift/drift.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../database.dart';
import '../mappers.dart';
import '../tables.dart';

part 'playlists_dao.g.dart';

/// A playlist item joined with its track.
class PlaylistEntry {
  const PlaylistEntry(this.item, this.track);
  final PlaylistItemRow item;
  final Track track;
}

@DriftAccessor(tables: [Playlists, PlaylistItems, Tracks])
class PlaylistsDao extends DatabaseAccessor<OxwaldDatabase>
    with _$PlaylistsDaoMixin {
  PlaylistsDao(super.attachedDatabase);

  int get _now => attachedDatabase.clock.nowMs();

  Future<int> create(
    String name, {
    bool isAuto = false,
    String? rule,
    String? cover,
  }) {
    final now = _now;
    return into(playlists).insert(
      PlaylistsCompanion.insert(
        name: name,
        isAuto: Value(isAuto),
        rule: Value(rule),
        cover: Value(cover),
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  Future<PlaylistRow?> byId(int id) =>
      (select(playlists)..where((p) => p.id.equals(id))).getSingleOrNull();

  /// All playlists by name.
  Stream<List<PlaylistRow>> watchAll() => (select(
    playlists,
  )..orderBy([(p) => OrderingTerm.asc(p.name)])).watch();

  Future<List<PlaylistRow>> all() => (select(
    playlists,
  )..orderBy([(p) => OrderingTerm.asc(p.name)])).get();

  Future<void> rename(int id, String name) => _touch(
    id,
    PlaylistsCompanion(name: Value(name)),
  );

  Future<void> setCover(int id, String? cover) => _touch(
    id,
    PlaylistsCompanion(cover: Value(cover)),
  );

  Future<void> setRule(int id, String? rule) => _touch(
    id,
    PlaylistsCompanion(rule: Value(rule)),
  );

  Future<void> _touch(int id, PlaylistsCompanion c) =>
      (update(playlists)..where(
            (p) => p.id.equals(id),
          ))
          .write(c.copyWith(updatedAt: Value(_now)));

  /// Deletes the playlist and its items.
  Future<void> deletePlaylist(int id) =>
      (delete(playlists)..where((p) => p.id.equals(id))).go();

  /// Items ordered by `pos`.
  Future<List<PlaylistItemRow>> items(int playlistId) => _itemsQuery(playlistId).get();

  SimpleSelectStatement<$PlaylistItemsTable, PlaylistItemRow> _itemsQuery(
    int playlistId,
  ) => select(playlistItems)
    ..where((i) => i.playlistId.equals(playlistId))
    ..orderBy([(i) => OrderingTerm.asc(i.pos), (i) => OrderingTerm.asc(i.id)]);

  JoinedSelectStatement<HasResultSet, dynamic> _entriesQuery(int playlistId) =>
      select(playlistItems).join([
          innerJoin(tracks, tracks.id.equalsExp(playlistItems.trackId)),
        ])
        ..where(playlistItems.playlistId.equals(playlistId))
        ..orderBy([
          OrderingTerm.asc(playlistItems.pos),
          OrderingTerm.asc(playlistItems.id),
        ]);

  List<PlaylistEntry> _mapEntries(List<TypedResult> rows) => [
    for (final r in rows)
      PlaylistEntry(r.readTable(playlistItems), r.readTable(tracks).toModel()),
  ];

  /// Items with their tracks, ordered by `pos`.
  Future<List<PlaylistEntry>> entries(int playlistId) async =>
      _mapEntries(await _entriesQuery(playlistId).get());

  Stream<List<PlaylistEntry>> watchEntries(int playlistId) =>
      _entriesQuery(playlistId).watch().map(_mapEntries);

  Future<int> count(int playlistId) async {
    final c = playlistItems.id.count();
    final q = selectOnly(playlistItems)
      ..addColumns([c])
      ..where(playlistItems.playlistId.equals(playlistId));
    return (await q.getSingle()).read(c)!;
  }

  /// Appends [trackIds] at the end (LexoRank after the last item).
  /// Returns the new item ids.
  Future<List<int>> addTracks(int playlistId, List<int> trackIds) =>
      transaction(() async {
        final maxPos = playlistItems.pos.max();
        final q = selectOnly(playlistItems)
          ..addColumns([maxPos])
          ..where(playlistItems.playlistId.equals(playlistId));
        String? last = (await q.getSingle()).read(maxPos);
        final ids = <int>[];
        for (final t in trackIds) {
          last = LexoRank.between(last, null);
          ids.add(
            await into(playlistItems).insert(
              PlaylistItemsCompanion.insert(
                playlistId: playlistId,
                trackId: t,
                pos: last,
              ),
            ),
          );
        }
        await _touch(playlistId, const PlaylistsCompanion());
        return ids;
      });

  /// Moves [itemId] between neighbours [afterItemId] and [beforeItemId]
  /// (null = list start / end). Re-spreads positions if the neighbours'
  /// keys leave no room (e.g. equal keys).
  Future<void> moveItem(
    int itemId, {
    int? afterItemId,
    int? beforeItemId,
  }) => transaction(() async {
    final item = await _item(itemId);
    Future<String> pos() async {
      final a = afterItemId == null ? null : (await _item(afterItemId)).pos;
      final b = beforeItemId == null ? null : (await _item(beforeItemId)).pos;
      return LexoRank.between(a, b);
    }

    String p;
    try {
      p = await pos();
    } on ArgumentError {
      await _rebalance(item.playlistId);
      p = await pos();
    }
    await (update(playlistItems)..where(
          (i) => i.id.equals(itemId),
        ))
        .write(PlaylistItemsCompanion(pos: Value(p)));
    await _touch(item.playlistId, const PlaylistsCompanion());
  });

  Future<PlaylistItemRow> _item(int id) =>
      (select(playlistItems)..where((i) => i.id.equals(id))).getSingle();

  /// Reassigns evenly spread keys preserving current order.
  Future<void> _rebalance(int playlistId) async {
    final list = await items(playlistId);
    final keys = LexoRank.initial(list.length);
    for (var k = 0; k < list.length; k++) {
      await (update(playlistItems)..where(
            (i) => i.id.equals(list[k].id),
          ))
          .write(PlaylistItemsCompanion(pos: Value(keys[k])));
    }
  }

  /// Removes items by id. Returns the number removed.
  Future<int> removeItems(List<int> itemIds) =>
      (delete(playlistItems)..where((i) => i.id.isIn(itemIds))).go();

  /// Which of [trackIds] are already in the playlist.
  Future<Set<int>> duplicates(int playlistId, List<int> trackIds) async {
    final q = selectOnly(playlistItems, distinct: true)
      ..addColumns([playlistItems.trackId])
      ..where(
        playlistItems.playlistId.equals(playlistId) &
            playlistItems.trackId.isIn(trackIds),
      );
    return (await q.get()).map((r) => r.read(playlistItems.trackId)!).toSet();
  }
}
