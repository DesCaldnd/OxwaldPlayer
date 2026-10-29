import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_player/oxwald_player.dart';

import '../../domain/providers.dart';
import 'listening_context.dart';

export 'listening_context.dart';

/// Current [PlaybackSnapshot]: the facade's snapshot right away, then every
/// update. Errors (e.g. no facade bound yet) surface as [AsyncError].
final playbackSnapshotProvider = StreamProvider<PlaybackSnapshot>((ref) async* {
  final facade = ref.watch(playbackProvider);
  yield facade.snapshot;
  yield* facade.snapshots;
});

/// Live [SleepTimerState] straight from the facade's [SleepTimerController].
final sleepTimerStateProvider = StreamProvider<SleepTimerState>((ref) async* {
  final timer = ref.watch(playbackProvider).sleepTimer;
  yield timer.state;
  yield* timer.states;
});

/// Listening context for the player chips; null hides the chips row.
/// Overridden by the context integration.
final listeningContextProvider = Provider<ListeningContext?>((ref) => null);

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
