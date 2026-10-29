import 'package:drift/drift.dart';

import '../database.dart';
import '../tables.dart';

part 'tag_backup_dao.g.dart';

/// Backups of tags before batch edits (undo, §3.4).
@DriftAccessor(tables: [TagBackups])
class TagBackupDao extends DatabaseAccessor<OxwaldDatabase>
    with _$TagBackupDaoMixin {
  TagBackupDao(super.attachedDatabase);

  /// Stores old tags (JSON per track id) under [batchId], replacing entries
  /// with the same (batch, track).
  Future<void> saveBatch(String batchId, Map<int, String> oldTagsJson) {
    final now = attachedDatabase.clock.nowMs();
    return batch((b) {
      b.insertAllOnConflictUpdate(tagBackups, [
        for (final e in oldTagsJson.entries)
          TagBackupsCompanion.insert(
            batchId: batchId,
            trackId: e.key,
            oldTagsJson: e.value,
            createdAt: now,
          ),
      ]);
    });
  }

  /// Old tags of a batch: track id → JSON. Empty when unknown.
  Future<Map<int, String>> batchById(String batchId) async => {
    for (final r in await (select(
      tagBackups,
    )..where((t) => t.batchId.equals(batchId))).get())
      r.trackId: r.oldTagsJson,
  };

  /// Batch ids, newest first.
  Future<List<String>> batchIds() async {
    final created = tagBackups.createdAt.max();
    final q = selectOnly(tagBackups)
      ..addColumns([tagBackups.batchId, created])
      ..groupBy([tagBackups.batchId])
      ..orderBy([OrderingTerm.desc(created)]);
    return [for (final r in await q.get()) r.read(tagBackups.batchId)!];
  }

  Future<int> deleteBatch(String batchId) =>
      (delete(tagBackups)..where((t) => t.batchId.equals(batchId))).go();

  /// Deletes backups created before [ms]. Returns the number of rows removed.
  Future<int> purgeOlderThan(int ms) => (delete(
    tagBackups,
  )..where((t) => t.createdAt.isSmallerThanValue(ms))).go();
}
