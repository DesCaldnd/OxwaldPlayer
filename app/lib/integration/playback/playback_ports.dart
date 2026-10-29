import 'package:oxwald_core/oxwald_core.dart';

/// Input of the recommendation generator (§6.1, source axis "recommendations").
class RecommendationRequest {
  const RecommendationRequest({required this.seeds, required this.excludeIds, this.count = defaultCount});

  /// Number of tracks requested per batch.
  static const int defaultCount = 20;

  /// Seed track ids (queue seeds, else the current track).
  final List<int> seeds;

  /// Track ids already in the queue; the generator must not return them.
  final List<int> excludeIds;
  final int count;

  @override
  String toString() => 'RecommendationRequest(seeds: $seeds, exclude: ${excludeIds.length}, count: $count)';
}

/// Produces up to `request.count` track ids to append to the queue.
typedef RecommendationSource = Future<List<int>> Function(RecommendationRequest request);

/// Book id of a book [track] (chapter file → book), null when unknown.
typedef BookIdResolver = Future<int?> Function(Track track);

/// Snapshot of the current listening context; may be slow, never awaited before playback.
typedef ListeningContextSource = Future<ListeningContext?> Function();

/// A track that could not be played (missing file, DRM, decoder error) or another playback failure.
class PlaybackError {
  const PlaybackError(this.message, {this.trackId});

  /// Null for failures not tied to a track (e.g. the recommendation generator).
  final int? trackId;
  final String message;

  @override
  String toString() => 'PlaybackError(${trackId ?? '-'}: $message)';
}
