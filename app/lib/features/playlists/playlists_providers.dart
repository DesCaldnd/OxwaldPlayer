import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../domain/playlists.dart';
import '../../domain/providers.dart';

/// No automatic retries: a failing repository shows an empty state instead of polling.
Duration? _noRetry(int _, Object _) => null;

/// All playlists (auto and manual).
final playlistsProvider = StreamProvider<List<PlaylistSummary>>(
  (ref) => ref.watch(playlistsRepositoryProvider).watchPlaylists(),
  retry: _noRetry,
);

/// One playlist, null when it is gone (or the list has not loaded yet).
final playlistProvider = Provider.family<PlaylistSummary?, int>((ref, id) {
  final list = ref.watch(playlistsProvider).value;
  if (list == null) return null;
  for (final p in list) {
    if (p.id == id) return p;
  }
  return null;
});

/// Tracks of a playlist in stored order.
final playlistTracksProvider = StreamProvider.family<List<PlaylistTrack>, int>(
  (ref, id) => ref.watch(playlistsRepositoryProvider).watchTracks(id),
  retry: _noRetry,
);

/// Random source for «Перемешать» (overridden in tests).
final playlistsRandomProvider = Provider<Random>((ref) => Random());

/// Sort options of the playlist page; [manual] is the stored order (the only one that can be reordered).
enum PlaylistSort { manual, title, artist, duration, dateAdded }

/// [tracks] ordered by [sort] (manual keeps the stored order).
List<PlaylistTrack> sortPlaylistTracks(List<PlaylistTrack> tracks, PlaylistSort sort) {
  if (sort == PlaylistSort.manual) return tracks;
  int byTitle(PlaylistTrack a, PlaylistTrack b) => naturalCompare(a.track.title, b.track.title);
  final sorted = [...tracks];
  switch (sort) {
    case PlaylistSort.manual:
      break;
    case PlaylistSort.title:
      sorted.sort(byTitle);
    case PlaylistSort.artist:
      sorted.sort((a, b) {
        final c = naturalCompare(a.track.displayArtist, b.track.displayArtist);
        return c != 0 ? c : byTitle(a, b);
      });
    case PlaylistSort.duration:
      sorted.sort((a, b) => a.track.durationMs.compareTo(b.track.durationMs));
    case PlaylistSort.dateAdded:
      sorted.sort((a, b) => b.track.addedAt.compareTo(a.track.addedAt));
  }
  return sorted;
}

/// Playback commands for playlists.
final playlistActionsProvider = Provider<PlaylistActions>((ref) => PlaylistActions(ref));

class PlaylistActions {
  PlaylistActions(this._ref);

  final Ref _ref;

  Future<List<int>> _ids(int playlistId) async {
    final tracks = await _ref.read(playlistsRepositoryProvider).watchTracks(playlistId).first;
    return [for (final t in tracks) t.track.id];
  }

  /// Plays the playlist from [startIndex] (of [ids] when given, else the stored order).
  Future<void> play(int playlistId, String name, {List<int>? ids, int startIndex = 0}) async {
    final list = ids ?? await _ids(playlistId);
    if (list.isEmpty) return;
    await _ref
        .read(playbackProvider)
        .playTracks(list, startIndex: startIndex, source: PlaySource.playlist, label: name);
  }

  /// Shuffle-plays the playlist from a random track.
  Future<void> shuffle(int playlistId, String name, {List<int>? ids}) async {
    final list = ids ?? await _ids(playlistId);
    if (list.isEmpty) return;
    final playback = _ref.read(playbackProvider);
    await playback.setOrder(QueueOrder.shuffle);
    final start = _ref.read(playlistsRandomProvider).nextInt(list.length);
    await playback.playTracks(list, startIndex: start, source: PlaySource.shuffle, label: name);
  }
}
