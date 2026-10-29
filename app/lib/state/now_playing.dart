import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ui/widgets/mini_player.dart';

/// What the mini player shows; `null` hides it.
///
/// Placeholder until the player package is wired in: play/pause only flips
/// the flag and [NowPlayingNotifier.skipNext] is a no-op.
final nowPlayingProvider =
    NotifierProvider<NowPlayingNotifier, MiniPlayerViewModel?>(
      NowPlayingNotifier.new,
    );

/// Holds the current [MiniPlayerViewModel].
class NowPlayingNotifier extends Notifier<MiniPlayerViewModel?> {
  @override
  MiniPlayerViewModel? build() => null;

  /// Shows [viewModel] in the mini player.
  void show(MiniPlayerViewModel viewModel) => state = viewModel;

  /// Hides the mini player.
  void clear() => state = null;

  /// Toggles play/pause.
  void togglePlayPause() {
    final current = state;
    if (current != null) {
      state = current.copyWith(isPlaying: !current.isPlaying);
    }
  }

  /// Skips to the next track (wired up by the player integration).
  void skipNext() {}
}
