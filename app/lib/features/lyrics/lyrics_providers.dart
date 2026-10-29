import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/lyrics.dart';
import '../../domain/providers.dart';
import '../player/player_providers.dart';

/// Id of the playing track (null when idle); changes only on track change.
final lyricsTrackIdProvider = Provider<int?>(
  (ref) => ref.watch(playbackSnapshotProvider.select((s) => s.value?.current?.id)),
);

/// Lyrics of the current track: local chain (+ auto online on Wi-Fi); `null` while idle.
final currentLyricsProvider = AsyncNotifierProvider<CurrentLyricsNotifier, LyricsLookup?>(CurrentLyricsNotifier.new);

class CurrentLyricsNotifier extends AsyncNotifier<LyricsLookup?> {
  @override
  Future<LyricsLookup?> build() async {
    final id = ref.watch(lyricsTrackIdProvider);
    final track = ref.read(playbackProvider).snapshot.current;
    if (id == null || track == null) return null;
    return ref.read(lyricsRepositoryProvider).resolve(track);
  }

  /// User pressed «Найти текст онлайн».
  Future<LyricsLookup?> findOnline() async {
    final track = ref.read(playbackProvider).snapshot.current;
    if (track == null) return null;
    state = const AsyncLoading<LyricsLookup?>();
    final lookup = await ref.read(lyricsRepositoryProvider).resolve(track, userInitiated: true);
    state = AsyncData(lookup);
    return lookup;
  }
}

/// Whether the manual online lookup can run now.
final lyricsOnlineAllowedProvider = FutureProvider.autoDispose<bool>(
  (ref) => ref.watch(lyricsRepositoryProvider).onlineLookupAllowed(),
);
