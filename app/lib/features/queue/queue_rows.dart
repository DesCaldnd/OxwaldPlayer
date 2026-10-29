import 'package:oxwald_player/oxwald_player.dart';

/// Upcoming sections of the queue screen (§6.4).
enum QueueSectionKind {
  /// «Добавлено вами».
  addedByYou,

  /// «Далее из: <источник>».
  nextFrom,

  /// «Рекомендации» / «Волна · по N трекам».
  recommendations,
}

/// One row of the flattened upcoming list: a section header or an item.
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

/// Item row with its index in [QueueState.active].
class QueueItemRow extends QueueRow {
  const QueueItemRow(super.section, this.item, this.activeIndex);

  final QueueItem item;
  final int activeIndex;
}

/// Flattens the upcoming part of [sections] (everything after "Now playing")
/// into header + item rows, skipping empty sections. [currentIndex] is the
/// index of the current item in the active list.
List<QueueRow> buildUpcomingRows(QueueSections sections, int currentIndex) {
  final rows = <QueueRow>[];
  var index = currentIndex + 1;
  void add(QueueSectionKind kind, List<QueueItem> items) {
    if (items.isEmpty) return;
    rows.add(QueueHeaderRow(kind, items.length));
    for (final item in items) {
      rows.add(QueueItemRow(kind, item, index++));
    }
  }

  add(QueueSectionKind.addedByYou, sections.addedByYou);
  add(QueueSectionKind.nextFrom, sections.nextFrom);
  add(QueueSectionKind.recommendations, sections.recommendations);
  return rows;
}

/// Maps a reorder of [rows] (`ReorderableList` convention: [newIndex] is
/// counted before removal) to a `QueueController.move` target: the dragged
/// item's uid and its final index in the active list. Null when the dragged
/// row is a header or nothing moves.
({int uid, int toIndex})? reorderTarget(List<QueueRow> rows, int currentIndex, int oldIndex, int newIndex) {
  if (oldIndex < 0 || oldIndex >= rows.length) return null;
  final dragged = rows[oldIndex];
  if (dragged is! QueueItemRow) return null;
  final to = newIndex > oldIndex ? newIndex - 1 : newIndex;
  if (to == oldIndex) return null;
  final reordered = List.of(rows)
    ..removeAt(oldIndex)
    ..insert(to.clamp(0, rows.length - 1), dragged);
  var before = 0;
  for (final row in reordered) {
    if (identical(row, dragged)) break;
    if (row is QueueItemRow) before++;
  }
  final toIndex = currentIndex + 1 + before;
  if (toIndex == dragged.activeIndex) return null;
  return (uid: dragged.item.uid, toIndex: toIndex);
}
