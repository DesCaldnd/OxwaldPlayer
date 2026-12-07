import 'package:oxwald_player/oxwald_player.dart';

/// Sections of the open queue screen (§6.4).
enum QueueSectionKind {
  /// «Проиграно» — already played items of the current pass.
  history,

  /// «Сейчас играет».
  nowPlaying,

  /// «Добавлено вами».
  addedByYou,

  /// «Далее из: <источник>».
  nextFrom,

  /// «Рекомендации» / «Волна · по N трекам».
  recommendations,
}

/// One row of the flattened open queue list: a section header, the non-draggable
/// "Now playing" block, or a draggable track item.
sealed class QueueRow {
  const QueueRow(this.section);

  final QueueSectionKind section;
}

/// Section header row.
class QueueHeaderRow extends QueueRow {
  const QueueHeaderRow(super.section, this.count);

  /// Items in the section.
  final int count;
}

/// Non-draggable "Now playing" row at [activeIndex] in [QueueState.active].
class QueueNowPlayingRow extends QueueRow {
  const QueueNowPlayingRow(this.item, this.activeIndex) : super(QueueSectionKind.nowPlaying);

  final QueueItem item;
  final int activeIndex;
}

/// Draggable track row with its index in [QueueState.active].
class QueueItemRow extends QueueRow {
  const QueueItemRow(super.section, this.item, this.activeIndex);

  final QueueItem item;
  final int activeIndex;

  /// Whether this row belongs to the already-played history section.
  bool get isHistory => section == QueueSectionKind.history;
}

/// Flattens [sections] into a single list of rows in playback order:
/// optional history header + history items (`0 .. currentIndex - 1`),
/// non-draggable [QueueNowPlayingRow] (`currentIndex`), and upcoming sections
/// (`currentIndex + 1 .. active.length - 1`), skipping empty sections.
List<QueueRow> buildQueueRows(QueueSections sections, int currentIndex) {
  final current = sections.nowPlaying;
  if (current == null) return const [];
  final rows = <QueueRow>[];

  if (sections.history.isNotEmpty) {
    rows.add(QueueHeaderRow(QueueSectionKind.history, sections.history.length));
    for (var i = 0; i < sections.history.length; i++) {
      rows.add(QueueItemRow(QueueSectionKind.history, sections.history[i], i));
    }
  }

  rows.add(QueueNowPlayingRow(current, currentIndex));

  var index = currentIndex + 1;
  void addUpcoming(QueueSectionKind kind, List<QueueItem> items) {
    if (items.isEmpty) return;
    rows.add(QueueHeaderRow(kind, items.length));
    for (final item in items) {
      rows.add(QueueItemRow(kind, item, index++));
    }
  }

  addUpcoming(QueueSectionKind.addedByYou, sections.addedByYou);
  addUpcoming(QueueSectionKind.nextFrom, sections.nextFrom);
  addUpcoming(QueueSectionKind.recommendations, sections.recommendations);
  return rows;
}

/// Maps a reorder of [rows] (`onReorderItem` convention: [newIndex] is the
/// final index, already adjusted for the removal) to a `QueueController.move`
/// target: the dragged item's uid and its final index in [QueueState.active].
/// Returns null when the dragged row is not a [QueueItemRow] or nothing moves.
({int uid, int toIndex})? reorderTarget(List<QueueRow> rows, int oldIndex, int newIndex) {
  if (oldIndex < 0 || oldIndex >= rows.length) return null;
  final dragged = rows[oldIndex];
  if (dragged is! QueueItemRow) return null;
  final to = newIndex.clamp(0, rows.length - 1);
  if (to == oldIndex) return null;
  final reordered = List.of(rows)
    ..removeAt(oldIndex)
    ..insert(to, dragged);
  var toIndex = 0;
  for (final row in reordered) {
    if (identical(row, dragged)) break;
    if (row is QueueItemRow || row is QueueNowPlayingRow) toIndex++;
  }
  if (toIndex == dragged.activeIndex) return null;
  return (uid: dragged.item.uid, toIndex: toIndex);
}
