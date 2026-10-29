import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_player/oxwald_player.dart';

import '../../domain/providers.dart';
import 'listening_context.dart';

export 'listening_context.dart';

/// Current [PlaybackSnapshot]: the facade's snapshot right away, then every
/// update. Errors (e.g. no facade bound yet) surface as [AsyncError].
final playbackSnapshotProvider = StreamProvider<PlaybackSnapshot>((ref) {
  final facade = ref.watch(playbackProvider);
  return _startWith(facade.snapshot, () => facade.snapshots);
});

/// Live [SleepTimerState] straight from the facade's [SleepTimerController].
final sleepTimerStateProvider = StreamProvider<SleepTimerState>((ref) {
  final timer = ref.watch(playbackProvider).sleepTimer;
  return _startWith(timer.state, () => timer.states);
});

/// [first], then [rest] — subscribed synchronously on listen so no update
/// between reading [first] and subscribing is lost.
Stream<T> _startWith<T>(T first, Stream<T> Function() rest) => Stream<T>.multi((c) {
  c.add(first);
  final sub = rest().listen(c.addSync, onError: c.addErrorSync, onDone: c.closeSync);
  c
    ..onPause = sub.pause
    ..onResume = sub.resume
    ..onCancel = sub.cancel;
});

/// Listening context for the player chips; null hides the chips row.
/// Overridden by the context integration.
final listeningContextProvider = Provider<PlayerContext?>((ref) => null);

/// Mood badge text of the current track («тёмное · эпичное»); null hides it.
final currentMoodLabelProvider = Provider<String?>((ref) => null);

/// Share of new tracks in the wave (0..1) for the balance bar; null hides it.
final waveFreshShareProvider = Provider<double?>((ref) => null);

/// "Shake → +10 min" preference of the sleep timer sheet.
final shakeToExtendProvider = NotifierProvider<ShakeToExtendNotifier, bool>(ShakeToExtendNotifier.new);

/// Holds the shake-to-extend flag (persistence/sensor wiring comes later).
class ShakeToExtendNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  // ignore: use_setters_to_change_properties
  void set(bool value) => state = value;
}
