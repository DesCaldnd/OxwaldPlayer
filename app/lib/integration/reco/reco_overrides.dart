import 'package:flutter_riverpod/misc.dart' show Override;

import '../../features/music/music_recommended_providers.dart';
import '../../features/player/player_providers.dart';
import '../../features/queue/queue_providers.dart';
import 'reco_integration.dart';

/// Provider overrides fed by [reco]: the mood badge (`currentMoodLabelProvider`), the share of new tracks in the
/// wave (`waveFreshShareProvider`), and the recommender snapshot (`recommendedSnapshotProvider`). All refresh when
/// the integration's value changes.
List<Override> recoOverrides(RecoIntegration reco) => [
  currentMoodLabelProvider.overrideWith((ref) {
    final sub = reco.moodLabelChanges.listen((_) => ref.invalidateSelf());
    ref.onDispose(sub.cancel);
    return reco.moodLabel;
  }),
  waveFreshShareProvider.overrideWith((ref) {
    final sub = reco.freshShareChanges.listen((_) => ref.invalidateSelf());
    ref.onDispose(sub.cancel);
    return reco.freshShare;
  }),
  recommendedSnapshotProvider.overrideWith((ref) {
    final sub = reco.snapshotChanges.listen((_) => ref.invalidateSelf());
    ref.onDispose(sub.cancel);
    return reco.snapshot;
  }),
];

/// [base] with the recommendation hooks of the queue screen added: `onRecommendationsSeen` (fixes the generated
/// items that were shown) and `onSimilar` (a wave starting from the track) unless [base] already has one.
QueueCallbacks recoQueueCallbacks(RecoIntegration reco, [QueueCallbacks base = const QueueCallbacks()]) =>
    QueueCallbacks(
      onOpenArtist: base.onOpenArtist,
      onOpenAlbum: base.onOpenAlbum,
      onSimilar: base.onSimilar ?? (id) => reco.startWave(id),
      onAddToPlaylist: base.onAddToPlaylist,
      onSaveAsPlaylist: base.onSaveAsPlaylist,
      onRecommendationsSeen: reco.onRecommendationsSeen,
    );
