/// Optional per-track inputs for the book classifier (§4.1).
library;

/// A chapter embedded in a container file (M4B chapter atom, etc.).
///
/// [startMs]/[endMs] are offsets inside the file. When [endMs] is null the
/// chapter ends where the next one starts (or at the end of the file).
class EmbeddedChapter {
  const EmbeddedChapter({required this.title, required this.startMs, this.endMs});

  final String title;
  final int startMs;
  final int? endMs;

  @override
  bool operator ==(Object other) =>
      other is EmbeddedChapter && other.title == title && other.startMs == startMs && other.endMs == endMs;

  @override
  int get hashCode => Object.hash(title, startMs, endMs);

  @override
  String toString() => 'EmbeddedChapter($title, $startMs..$endMs)';
}

/// Extra data about one track that does not live in [Track] itself.
class TrackExtras {
  const TrackExtras({this.voiceScore, this.musicality, this.chapters = const []});

  /// Probability (0..1) that the audio is voice, from the voice_instrumental
  /// embedder head. Null when ML analysis has not run yet.
  final double? voiceScore;

  /// "Musicality" (0..1): how much music is present. Null when unknown.
  final double? musicality;

  /// Chapters embedded in the file (M4B). Empty when none.
  final List<EmbeddedChapter> chapters;
}
