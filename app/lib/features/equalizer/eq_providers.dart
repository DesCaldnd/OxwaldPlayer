import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/providers.dart';
import 'logic/eq_controller.dart';

/// The app-wide controller. Read it once at startup (bootstrap) so profiles follow the output even
/// while the equalizer screen is closed.
final equalizerControllerProvider = Provider<EqualizerController>((ref) {
  final c = EqualizerController(
    engine: ref.watch(equalizerEngineProvider),
    store: ref.watch(equalizerStoreProvider),
    devices: ref.watch(equalizerDevicesProvider),
    sessionIds: ref.watch(equalizerSessionIdsProvider),
    bookMode: ref.watch(equalizerBookModeProvider),
  );
  c.start();
  ref.onDispose(c.dispose);
  return c;
});

/// Current [EqView]; re-emits on every change.
final equalizerViewProvider = StreamProvider<EqView>((ref) => ref.watch(equalizerControllerProvider).watch());
