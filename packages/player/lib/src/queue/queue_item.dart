/// Which section of the queue an item was added through (§6.4).
enum QueueOrigin {
  /// Added explicitly by the user ("Play next" / "Add to end"): "Added by you".
  manual,

  /// Part of the context the queue was started from ("Next from: <label>").
  source,

  /// Produced by the recommendation generator (§6.1, source axis).
  recommendation,
}

/// Input description of a track to enqueue.
class QueueTrack {
  const QueueTrack(this.trackId, {this.artistKey});

  final int trackId;

  /// Normalised artist key used for shuffle spacing; `null` = unknown (never
  /// considered equal to any other artist).
  final String? artistKey;
}

/// One entry of the queue. The same [trackId] may appear several times; [uid]
/// is unique within a queue.
class QueueItem {
  const QueueItem({
    required this.uid,
    required this.trackId,
    required this.origin,
    this.artistKey,
  });

  factory QueueItem.fromJson(Map<String, Object?> json) => QueueItem(
        uid: json['uid']! as int,
        trackId: json['track_id']! as int,
        origin: QueueOrigin.values.byName(json['origin']! as String),
        artistKey: json['artist'] as String?,
      );

  final int uid;
  final int trackId;
  final QueueOrigin origin;
  final String? artistKey;

  bool get isManual => origin == QueueOrigin.manual;
  bool get isRecommendation => origin == QueueOrigin.recommendation;

  Map<String, Object?> toJson() => {
        'uid': uid,
        'track_id': trackId,
        'origin': origin.name,
        if (artistKey != null) 'artist': artistKey,
      };

  @override
  bool operator ==(Object other) =>
      other is QueueItem &&
      other.uid == uid &&
      other.trackId == trackId &&
      other.origin == origin &&
      other.artistKey == artistKey;

  @override
  int get hashCode => Object.hash(uid, trackId, origin, artistKey);

  @override
  String toString() => 'QueueItem(#$uid track=$trackId ${origin.name}'
      '${artistKey == null ? '' : ' $artistKey'})';
}
