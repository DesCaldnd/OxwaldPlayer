import 'package:drift/drift.dart';

import '../database.dart';
import '../tables.dart';

part 'queue_state_dao.g.dart';

/// Persisted playback queue (§6, single `queue_state` row). JSON payloads are
/// opaque to this package; the player encodes/decodes them.
class SavedQueue {
  const SavedQueue({
    required this.itemsJson,
    this.shuffleItemsJson,
    required this.currentIdx,
    this.seedsJson,
    this.seenUntil,
    required this.modesJson,
    required this.positionMs,
  });

  /// Original (unshuffled) order.
  final String itemsJson;
  final String? shuffleItemsJson;
  final int currentIdx;
  final String? seedsJson;
  final int? seenUntil;
  final String modesJson;
  final int positionMs;
}

@DriftAccessor(tables: [QueueStates])
class QueueStateDao extends DatabaseAccessor<OxwaldDatabase>
    with _$QueueStateDaoMixin {
  QueueStateDao(super.attachedDatabase);

  Future<void> save(SavedQueue q) => into(queueStates).insertOnConflictUpdate(
    QueueStatesCompanion.insert(
      id: const Value(1),
      itemsJson: q.itemsJson,
      shuffleItemsJson: Value(q.shuffleItemsJson),
      currentIdx: q.currentIdx,
      seedsJson: Value(q.seedsJson),
      seenUntil: Value(q.seenUntil),
      modesJson: q.modesJson,
      positionMs: q.positionMs,
    ),
  );

  /// Updates only the position (cheap periodic save). No-op without a row.
  Future<void> savePosition(int currentIdx, int positionMs) =>
      update(queueStates).write(
        QueueStatesCompanion(
          currentIdx: Value(currentIdx),
          positionMs: Value(positionMs),
        ),
      );

  Future<SavedQueue?> load() async {
    final r = await select(queueStates).getSingleOrNull();
    if (r == null) return null;
    return SavedQueue(
      itemsJson: r.itemsJson,
      shuffleItemsJson: r.shuffleItemsJson,
      currentIdx: r.currentIdx,
      seedsJson: r.seedsJson,
      seenUntil: r.seenUntil,
      modesJson: r.modesJson,
      positionMs: r.positionMs,
    );
  }

  Future<void> clear() => delete(queueStates).go();
}
