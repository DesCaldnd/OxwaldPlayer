import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxwald_core/oxwald_core.dart';

import '../../domain/providers.dart';

/// Navigation / integration hooks of the queue screen. Everything is
/// optional; a null callback hides nothing but does nothing.
@immutable
class QueueCallbacks {
  const QueueCallbacks({
    this.onOpenArtist,
    this.onOpenAlbum,
    this.onSimilar,
    this.onAddToPlaylist,
    this.onSaveAsPlaylist,
    this.onRecommendationsSeen,
  });

  /// «Перейти к исполнителю» (display artist).
  final ValueChanged<String>? onOpenArtist;

  /// «Перейти к альбому» (album, artist).
  final void Function(String album, String artist)? onOpenAlbum;

  /// «Похожие» for a track id.
  final ValueChanged<int>? onSimilar;

  /// Multiselect «В плейлист»: selected track ids in queue order.
  final ValueChanged<List<int>>? onAddToPlaylist;

  /// «Сохранить как плейлист»: `QueueController.snapshotTrackIds()`.
  final ValueChanged<List<int>>? onSaveAsPlaylist;

  /// §8.1.3: the recommendations block was on screen (≥ 1 row, ≥ 1 s).
  /// Receives the largest index in `QueueState.active` of a recommendation
  /// row seen so far; items up to it should be fixed as seen.
  final ValueChanged<int>? onRecommendationsSeen;
}

/// Callbacks used by the routed queue screen; overridden by the integration.
final queueCallbacksProvider = Provider<QueueCallbacks>((ref) => const QueueCallbacks());

/// Track metadata for queue rows, loaded lazily by id and cached.
final queueTrackCacheProvider = NotifierProvider<QueueTrackCache, Map<int, Track>>(QueueTrackCache.new);

/// Cache of [Track]s by id; [ensure] fetches what is missing in one batch.
class QueueTrackCache extends Notifier<Map<int, Track>> {
  final _loading = <int>{};

  @override
  Map<int, Track> build() {
    ref.watch(libraryRepositoryProvider);
    _loading.clear();
    return const {};
  }

  /// Loads the ids from [ids] that are neither cached nor in flight.
  Future<void> ensure(Iterable<int> ids) async {
    final have = state;
    final missing = <int>{
      for (final id in ids)
        if (!have.containsKey(id) && !_loading.contains(id)) id,
    }.toList();
    if (missing.isEmpty) return;
    _loading.addAll(missing);
    try {
      final tracks = await ref.read(libraryRepositoryProvider).tracksByIds(missing);
      if (!ref.mounted) return;
      state = {...state, for (final t in tracks) t.id: t};
    } catch (_) {
      // Rows show placeholders; the next queue change retries.
    } finally {
      _loading.removeAll(missing);
    }
  }
}
