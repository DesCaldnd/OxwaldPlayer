import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/providers.dart';
import '../../l10n/l10n.dart';
import '../../router/app_routes.dart';
import '../books/book_player_screen.dart';
import '../../state/now_playing.dart';
import '../../ui/widgets/mini_player.dart';
import 'player_providers.dart';

/// Builds the mini-player model from a snapshot; null when nothing is loaded.
/// The next track is hidden when the queue view is concealed (§6.3).
MiniPlayerViewModel? miniPlayerViewModelFrom(PlaybackSnapshot s, AppLocalizations l10n, {String? nextTitle}) {
  final track = s.current;
  if (track == null) return null;
  final hint = switch (s.sourceHint) {
    SourceHint.newForYou => l10n.commonNewForYou,
    SourceHint.longNotHeard => l10n.playerLongNotHeard,
    null => null,
  };
  final artist = track.displayArtist;
  final subtitle = switch ((artist.isEmpty, hint)) {
    (true, null) => null,
    (true, final String h) => h,
    (false, null) => artist,
    (false, final String h) => l10n.commonMetaJoin(artist, h),
  };
  final duration = s.durationMs > 0 ? s.durationMs : track.durationMs;
  final queue = s.queue;
  final hideNext = queue != null && queue.concealed && queue.visibleNext == null;
  return MiniPlayerViewModel(
    title: track.title,
    subtitle: subtitle,
    isPlaying: s.playing,
    progress: duration <= 0 ? 0 : (s.positionMs / duration).clamp(0.0, 1.0),
    coverSeed: '${track.id}',
    coverRef: track.coverRef,
    coverPath: track.path,
    nextTitle: hideNext ? null : nextTitle,
    hideNextTrack: hideNext,
  );
}

/// Mini-player model derived from [playbackSnapshotProvider] for [AppLocalizations].
///
/// Until a [PlaybackFacade] is bound (provider error) it falls back to the
/// manual [nowPlayingProvider].
final miniPlayerViewModelProvider = Provider.family<MiniPlayerViewModel?, AppLocalizations>((ref, l10n) {
  final snap = ref.watch(playbackSnapshotProvider);
  if (snap.hasError) return ref.watch(nowPlayingProvider);
  final s = snap.value;
  return s == null ? null : miniPlayerViewModelFrom(s, l10n);
});

bool _bound(WidgetRef ref) => ref.read(playbackSnapshotProvider).hasValue;

/// Mini player play/pause.
void miniPlayerPlayPause(WidgetRef ref) {
  if (_bound(ref)) {
    ref.read(playbackProvider).playPause();
  } else {
    ref.read(nowPlayingProvider.notifier).togglePlayPause();
  }
}

/// Mini player "next".
void miniPlayerNext(WidgetRef ref) {
  if (_bound(ref)) {
    ref.read(playbackProvider).next();
  } else {
    ref.read(nowPlayingProvider.notifier).skipNext();
  }
}

/// Where tapping the mini player goes: the book player while a book is loaded, else the music player.
String miniPlayerRoute(WidgetRef ref) {
  try {
    final book = ref.read(bookPlaybackProvider).state;
    if (book != null) return BookPlayerScreen.location(book.bookId);
  } on Object {
    // No book playback bound (tests / placeholder mode).
  }
  return AppRoutes.player;
}
