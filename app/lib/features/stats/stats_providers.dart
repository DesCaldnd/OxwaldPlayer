import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../domain/providers.dart';
import '../../domain/stats.dart';

/// Wall clock for relative dates («3 дня назад»); overridden in tests.
final statsClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Selected period chip and how many periods back (0 = current, −1 = previous…).
class StatsSelection {
  const StatsSelection(this.period, [this.shift = 0]);

  final StatsPeriod period;
  final int shift;

  bool get canGoForward => shift < 0 && period != StatsPeriod.allTime;
  bool get canGoBack => period != StatsPeriod.allTime;

  @override
  bool operator ==(Object other) => other is StatsSelection && other.period == period && other.shift == shift;

  @override
  int get hashCode => Object.hash(period, shift);
}

final statsSelectionProvider = NotifierProvider<StatsSelectionNotifier, StatsSelection>(StatsSelectionNotifier.new);

class StatsSelectionNotifier extends Notifier<StatsSelection> {
  @override
  StatsSelection build() => const StatsSelection(StatsPeriod.month);

  /// Selects a chip and returns to the current period.
  void select(StatsPeriod period) => state = StatsSelection(period);

  void previous() {
    if (state.canGoBack) state = StatsSelection(state.period, state.shift - 1);
  }

  void next() {
    if (state.canGoForward) state = StatsSelection(state.period, state.shift + 1);
  }
}

/// «Я» screen stats of a period.
final userStatsProvider = FutureProvider.autoDispose.family<UserStats, StatsSelection>(
  (ref, sel) => ref.watch(statsRepositoryProvider).userStats(sel.period, shift: sel.shift),
);

/// Track info screen stats.
final trackStatsProvider = FutureProvider.autoDispose.family<TrackStats, int>(
  (ref, id) => ref.watch(statsRepositoryProvider).trackStats(id),
);

/// One track (null when unknown).
final statsTrackProvider = FutureProvider.autoDispose.family<Track?, int>((ref, id) async {
  final list = await ref.watch(statsRepositoryProvider).tracksByIds([id]);
  return list.isEmpty ? null : list.first;
});
