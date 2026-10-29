import 'package:oxwald_core/oxwald_core.dart';

import 'queue_item.dart';

/// Playback status of the queue as a whole.
enum QueueStatus {
  /// There is a current item (or the queue is empty).
  active,

  /// Repeat off and the last item finished: playback should stop (§6.1).
  ended,

  /// Recommendations mode reached the end; waiting for the generator to
  /// append more items (§6.1).
  awaitingMore,
}

/// Immutable snapshot of the queue. Produced by `QueueController`; persisted
/// with [toJson] / [QueueState.fromJson].
class QueueState {
  QueueState({
    List<QueueItem> items = const [],
    List<QueueItem>? shuffled,
    this.currentIndex = -1,
    this.repeat = RepeatMode.off,
    this.source = QueueSourceMode.normal,
    this.sourceLabel,
    List<int> seeds = const [],
    this.seenUntil = -1,
    this.hidden = false,
    this.nextUid = 1,
    this.status = QueueStatus.active,
  })  : items = List.unmodifiable(items),
        shuffled = shuffled == null ? null : List.unmodifiable(shuffled),
        seeds = List.unmodifiable(seeds);

  /// Restores a snapshot written by [toJson]. Throws [FormatException] on
  /// malformed input.
  factory QueueState.fromJson(Map<String, Object?> json) {
    try {
      List<QueueItem> list(Object? raw) => [
            for (final e in raw! as List<Object?>)
              QueueItem.fromJson((e! as Map).cast<String, Object?>()),
          ];
      final items = list(json['items']);
      final shuffled = json['shuffled'] == null ? null : list(json['shuffled']);
      final active = shuffled ?? items;
      final index = json['current_index']! as int;
      if (index < -1 || index >= active.length || (index == -1) != active.isEmpty) {
        throw const FormatException('currentIndex out of range');
      }
      final uids = {for (final i in items) i.uid};
      if (uids.length != items.length ||
          (shuffled != null &&
              (shuffled.length != items.length ||
                  !shuffled.every((i) => uids.contains(i.uid))))) {
        throw const FormatException('shuffled list is not a permutation');
      }
      return QueueState(
        items: items,
        shuffled: shuffled,
        currentIndex: index,
        repeat: RepeatMode.values.byName(json['repeat']! as String),
        source: QueueSourceMode.values.byName(json['source']! as String),
        sourceLabel: json['source_label'] as String?,
        seeds: [for (final s in json['seeds']! as List<Object?>) s! as int],
        seenUntil: json['seen_until']! as int,
        hidden: json['hidden']! as bool,
        nextUid: json['next_uid']! as int,
        status: QueueStatus.values.byName(json['status']! as String),
      );
    } on FormatException {
      rethrow;
    } catch (e) {
      throw FormatException('Invalid queue state: $e');
    }
  }

  static const int jsonVersion = 1;

  /// Original order (always preserved; §6.2).
  final List<QueueItem> items;

  /// Shuffle copy, non-null exactly when [order] is shuffle (§6.2).
  final List<QueueItem>? shuffled;

  /// Index of the current item in [active], or -1 when the queue is empty.
  final int currentIndex;

  final RepeatMode repeat;
  final QueueSourceMode source;

  /// Label for the "Next from: <label>" section.
  final String? sourceLabel;

  /// Placeholder for recommendation seeds (track ids) — used by the external
  /// generator, only stored here.
  final List<int> seeds;

  /// High-water mark (index in [active]) of what the user has reached or been
  /// shown (reveal in hidden mode). Reset at the start of each pass.
  final int seenUntil;

  /// Hidden-queue option (§6.3).
  final bool hidden;

  /// Next uid to assign (persisted so uids stay unique after restore).
  final int nextUid;

  final QueueStatus status;

  QueueOrder get order =>
      shuffled == null ? QueueOrder.sequential : QueueOrder.shuffle;

  /// The list playback walks: the shuffle copy in shuffle mode, else [items].
  List<QueueItem> get active => shuffled ?? items;

  QueueItem? get current => currentIndex < 0 ? null : active[currentIndex];

  /// Items after the current one in [active].
  List<QueueItem> get upcoming =>
      currentIndex < 0 ? const [] : active.sublist(currentIndex + 1);

  bool get isEmpty => items.isEmpty;

  Map<String, Object?> toJson() => {
        'version': jsonVersion,
        'items': [for (final i in items) i.toJson()],
        'shuffled': shuffled == null ? null : [for (final i in shuffled!) i.toJson()],
        'current_index': currentIndex,
        'repeat': repeat.name,
        'order': order.name,
        'source': source.name,
        'source_label': sourceLabel,
        'seeds': seeds,
        'seen_until': seenUntil,
        'hidden': hidden,
        'next_uid': nextUid,
        'status': status.name,
      };
}
