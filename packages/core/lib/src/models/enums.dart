/// Kind of an audio file: music track or audiobook part (§4).
enum TrackKind { music, book }

/// Repeat axis (§6.1).
enum RepeatMode { off, all, one }

/// Order axis (§6.1).
enum QueueOrder { sequential, shuffle }

/// Source axis (§6.1).
enum QueueSourceMode { normal, recommendations }

/// User rating of a track (§9.1): -1 dislike, 0 none, 1 like.
enum Rating {
  dislike(-1),
  none(0),
  like(1);

  const Rating(this.value);
  final int value;

  static Rating fromValue(int v) =>
      Rating.values.firstWhere((r) => r.value == v, orElse: () => Rating.none);

  /// Pressing the same button again clears the rating (§9.1).
  Rating toggle(Rating pressed) => this == pressed ? Rating.none : pressed;
}

/// Why playback of a track ended (§9.2).
enum EndReason { completed, next, prev, selectedOther, timer, stopped }

/// Where a play came from (§9.2).
enum PlaySource { library, folder, album, artist, playlist, recommendations, shuffle, book, search }

/// Book listening status (§4.2).
enum BookStatus { notStarted, listening, finished }

/// Behaviour when another app takes audio focus (§5.3).
enum FocusLossBehavior { pause, duck, keepPlaying }

/// ReplayGain mode (§5.1).
enum ReplayGainMode { off, track, album }
