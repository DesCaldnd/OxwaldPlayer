import 'package:oxwald_core/oxwald_core.dart';

import 'queue_item.dart';
import 'queue_state.dart';

/// Number of consecutive manual items right after [currentIndex] in [list]:
/// the "Added by you" block (§6.4, YouTube Music logic).
int manualBlockLength(List<QueueItem> list, int currentIndex) {
  var n = 0;
  for (var i = currentIndex + 1; i < list.length && list[i].isManual; i++) {
    n++;
  }
  return n;
}

/// Full queue split into UI sections (§6.4), in playback order:
/// [history] → [nowPlaying] → [addedByYou] → [nextFrom] → [recommendations].
class QueueSections {
  const QueueSections({
    required this.history,
    required this.nowPlaying,
    required this.addedByYou,
    required this.nextFromLabel,
    required this.nextFrom,
    required this.recommendations,
  });

  factory QueueSections.of(QueueState s) {
    final list = s.active;
    final cur = s.currentIndex;
    if (cur < 0) {
      return QueueSections(
        history: const [],
        nowPlaying: null,
        addedByYou: const [],
        nextFromLabel: s.sourceLabel,
        nextFrom: const [],
        recommendations: const [],
      );
    }
    final blockEnd = cur + 1 + manualBlockLength(list, cur);
    // Trailing run of recommendation items forms its own section when the
    // recommendations source is enabled.
    var recStart = list.length;
    if (s.source == QueueSourceMode.recommendations) {
      while (recStart > blockEnd && list[recStart - 1].isRecommendation) {
        recStart--;
      }
    }
    return QueueSections(
      history: List.unmodifiable(list.sublist(0, cur)),
      nowPlaying: list[cur],
      addedByYou: List.unmodifiable(list.sublist(cur + 1, blockEnd)),
      nextFromLabel: s.sourceLabel,
      nextFrom: List.unmodifiable(list.sublist(blockEnd, recStart)),
      recommendations: List.unmodifiable(list.sublist(recStart)),
    );
  }

  /// Already played items of the current pass (above "Now playing").
  final List<QueueItem> history;
  final QueueItem? nowPlaying;

  /// "Added by you" — manual block right after the current item.
  final List<QueueItem> addedByYou;

  /// Label for "Next from: <label>".
  final String? nextFromLabel;
  final List<QueueItem> nextFrom;

  /// "Recommendations" — empty unless the recommendations source is on.
  final List<QueueItem> recommendations;
}

/// What the queue screen / mini-player / notification may show (§6.3).
///
/// When [concealed] is true only [current], [surpriseNext], [remainingCount]
/// and [addedByYou] carry information; [sections] is null and [visibleNext]
/// is null unless the next item is one the user added themselves.
class QueueView {
  const QueueView._({
    required this.concealed,
    required this.current,
    required this.surpriseNext,
    required this.remainingCount,
    required this.addedByYou,
    required this.sections,
    required this.visibleNext,
  });

  factory QueueView.of(QueueState s, {required bool revealed}) {
    final sections = QueueSections.of(s);
    final upcoming = s.upcoming;
    final next = _nextAfterCurrent(s);
    final concealed = s.hidden && !revealed;
    if (!concealed) {
      return QueueView._(
        concealed: false,
        current: s.current,
        surpriseNext: false,
        remainingCount: upcoming.length,
        addedByYou: sections.addedByYou,
        sections: sections,
        visibleNext: next,
      );
    }
    final manual = List<QueueItem>.unmodifiable(upcoming.where((i) => i.isManual));
    return QueueView._(
      concealed: true,
      current: s.current,
      surpriseNext: next != null && !next.isManual,
      remainingCount: upcoming.length,
      addedByYou: manual,
      sections: null,
      visibleNext: next != null && next.isManual ? next : null,
    );
  }

  /// Hidden mode is on and the queue is not temporarily revealed.
  final bool concealed;
  final QueueItem? current;

  /// Show a "surprise next" marker instead of the next track.
  final bool surpriseNext;

  /// Number of items after the current one.
  final int remainingCount;

  /// Manual items (visible and editable even when concealed). When concealed
  /// this lists every upcoming manual item, not only the leading block.
  final List<QueueItem> addedByYou;

  /// Full sections; null when concealed.
  final QueueSections? sections;

  /// Next item for the mini-player / notification; null when concealed
  /// (unless it is a manual item) or when there is no next item.
  final QueueItem? visibleNext;
}

QueueItem? _nextAfterCurrent(QueueState s) {
  final up = s.upcoming;
  if (up.isNotEmpty) return up.first;
  if (s.repeat == RepeatMode.all &&
      s.source == QueueSourceMode.normal &&
      s.shuffled == null &&
      s.items.length > 1) {
    // Sequential repeat-all wraps to the start (a shuffled pass is not yet
    // generated, so its first item is unknown).
    return s.items.first;
  }
  return null;
}
