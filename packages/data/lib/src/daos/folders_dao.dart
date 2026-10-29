import 'package:drift/drift.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../database.dart';

part 'folders_dao.g.dart';

/// A folder with the number of visible track directly in it ([direct]) and
/// in it plus all descendants ([total]).
class FolderWithCount {
  const FolderWithCount(this.folder, {required this.direct, required this.total});
  final FolderRow folder;
  final int direct;
  final int total;
}

@DriftAccessor(include: {'../schema.drift'})
class FoldersDao extends DatabaseAccessor<OxwaldDatabase> with _$FoldersDaoMixin {
  FoldersDao(super.attachedDatabase);

  /// Normalizes a folder path: no duplicate or trailing slashes.
  static String normalize(String path) {
    final abs = path.startsWith('/');
    final segs = path.split('/').where((s) => s.isNotEmpty).join('/');
    return abs ? '/$segs' : segs;
  }

  /// Returns the id of the folder at [path], creating it and every missing
  /// ancestor (`/a`, `/a/b`, …) with correct `parent_id` links.
  Future<int> ensurePath(String path) {
    final norm = normalize(path);
    if (norm.isEmpty || norm == '/') {
      throw ArgumentError.value(path, 'path', 'must name a folder');
    }
    final abs = norm.startsWith('/');
    final segs = norm.split('/').where((s) => s.isNotEmpty).toList();
    return transaction(() async {
      int? parent;
      var prefix = abs ? '' : null;
      for (final s in segs) {
        prefix = prefix == null ? s : '$prefix/$s';
        final p = prefix;
        final existing = await (select(folders)..where((f) => f.path.equals(p))).getSingleOrNull();
        parent = existing?.id ?? await into(folders).insert(FoldersCompanion.insert(path: p, parentId: Value(parent)));
      }
      return parent!;
    });
  }

  Future<FolderRow?> byPath(String path) =>
      (select(folders)..where((f) => f.path.equals(normalize(path)))).getSingleOrNull();

  Future<FolderRow?> byId(int id) => (select(folders)..where((f) => f.id.equals(id))).getSingleOrNull();

  /// Direct children of [parentId]; null returns root folder.
  Future<List<FolderRow>> children(int? parentId) {
    final q = select(folders)
      ..where((f) => parentId == null ? f.parentId.isNull() : f.parentId.equals(parentId))
      ..orderBy([(f) => OrderingTerm.asc(f.path)]);
    return q.get();
  }

  /// Every folder with counts of non-hidden, present track (optionally of one
  /// [kind]), ordered by path.
  Future<List<FolderWithCount>> withTrackCounts({TrackKind? kind}) async {
    final count = tracks.id.count();
    final q = selectOnly(tracks)
      ..addColumns([tracks.folderId, count])
      ..where(
        tracks.hidden.equals(false) &
            tracks.missingSince.isNull() &
            tracks.folderId.isNotNull() &
            (kind == null ? const Constant(true) : tracks.kind.equalsValue(kind)),
      )
      ..groupBy([tracks.folderId]);
    final direct = {for (final r in await q.get()) r.read(tracks.folderId)!: r.read(count)!};
    final all = await (select(folders)..orderBy([(f) => OrderingTerm.asc(f.path)])).get();
    final total = <int, int>{};
    final byId = {for (final f in all) f.id: f};
    for (final f in all) {
      final n = direct[f.id] ?? 0;
      if (n == 0) continue;
      FolderRow? cur = f;
      final seen = <int>{};
      while (cur != null && seen.add(cur.id)) {
        total[cur.id] = (total[cur.id] ?? 0) + n;
        cur = cur.parentId == null ? null : byId[cur.parentId];
      }
    }
    return [for (final f in all) FolderWithCount(f, direct: direct[f.id] ?? 0, total: total[f.id] ?? 0)];
  }

  /// Folders that directly contain at least one non-hidden, present track of [kind] (null = any), each with that
  /// direct count (also in [FolderWithCount.total]); one grouped SQL join, ordered by path.
  Future<List<FolderWithCount>> withDirectTrackCounts({TrackKind? kind}) async {
    final count = tracks.id.count();
    final q = select(folders).join([innerJoin(tracks, tracks.folderId.equalsExp(folders.id), useColumns: false)])
      ..addColumns([count])
      ..where(
        tracks.hidden.equals(false) &
            tracks.missingSince.isNull() &
            (kind == null ? const Constant(true) : tracks.kind.equalsValue(kind)),
      )
      ..groupBy([folders.id])
      ..orderBy([OrderingTerm.asc(folders.path)]);
    return [
      for (final r in await q.get())
        FolderWithCount(r.readTable(folders), direct: r.read(count)!, total: r.read(count)!),
    ];
  }

  /// Folder path → stored mtime (ms), for folders walked by a scan.
  Future<Map<String, int>> mtimes() async {
    final rows = await (select(folders)..where((f) => f.mtime.isNotNull())).get();
    return {for (final r in rows) r.path: r.mtime!};
  }

  /// Stores the mtime of [folderId]; null clears it.
  Future<void> setMtime(int folderId, int? mtime) =>
      (update(folders)..where((f) => f.id.equals(folderId))).write(FoldersCompanion(mtime: Value(mtime)));

  /// Deletes folder (descendants cascade; track get `folder_id = NULL`).
  Future<int> deleteByIds(List<int> ids) => (delete(folders)..where((f) => f.id.isIn(ids))).go();
}
