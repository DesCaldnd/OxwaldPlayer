import 'package:oxwald_core/oxwald_core.dart';

import 'book_inputs.dart';

/// A chapter of a [BookDraft]: a whole file or a span inside one file.
class ChapterDraft {
  const ChapterDraft({
    required this.idx,
    required this.title,
    required this.trackId,
    required this.startMs,
    required this.endMs,
    required this.offsetMs,
  });

  final int idx;
  final String title;
  final int trackId;

  /// Span inside the file.
  final int startMs;
  final int endMs;

  /// Cumulative start of this chapter from the beginning of the book.
  final int offsetMs;

  int get durationMs => endMs - startMs;

  BookChapter toBookChapter(int bookId) =>
      BookChapter(bookId: bookId, idx: idx, title: title, trackId: trackId, startMs: startMs, endMs: endMs);

  @override
  String toString() => 'ChapterDraft($idx "$title" #$trackId $startMs..$endMs @$offsetMs)';
}

/// A book detected by the classifier, before it gets a database id.
class BookDraft {
  const BookDraft({
    required this.key,
    required this.directory,
    required this.title,
    required this.author,
    required this.chapters,
    required this.trackIds,
  });

  /// Builds a draft from [tracks] (already in chapter order).
  ///
  /// * title: most common non-empty album tag; else the folder name for a
  ///   multi-file book, or the title tag / file name for a single file;
  /// * author: most common of (album artist, else artist), ties → first seen;
  /// * chapters: embedded chapters from [extras] when present, else one per file.
  factory BookDraft.fromTracks({
    required String directory,
    required String key,
    required List<Track> tracks,
    Map<int, TrackExtras> extras = const {},
  }) {
    final chapters = <ChapterDraft>[];
    var offset = 0;
    void add(String title, int trackId, int start, int end) {
      chapters.add(
        ChapterDraft(
          idx: chapters.length,
          title: title,
          trackId: trackId,
          startMs: start,
          endMs: end,
          offsetMs: offset,
        ),
      );
      offset += end - start;
    }

    for (final t in tracks) {
      final embedded = _normalize(extras[t.id]?.chapters ?? const [], t.durationMs);
      if (embedded.isEmpty) {
        add(_trackTitle(t), t.id, 0, t.durationMs < 0 ? 0 : t.durationMs);
      } else {
        for (final c in embedded) {
          add(c.title.trim().isEmpty ? 'Chapter ${chapters.length + 1}' : c.title.trim(), t.id, c.startMs, c.endMs!);
        }
      }
    }

    final album = _majority(tracks.map((t) => t.album.trim()));
    final String title;
    if (album != null) {
      title = album;
    } else if (tracks.length == 1) {
      title = _trackTitle(tracks.single);
    } else {
      title = _lastSegment(directory);
    }
    final author = _majority(tracks.map((t) => (t.albumArtist.trim().isNotEmpty ? t.albumArtist : t.artist).trim()));
    return BookDraft(
      key: key,
      directory: directory,
      title: title,
      author: author ?? '',
      chapters: List.unmodifiable(chapters),
      trackIds: List.unmodifiable({for (final t in tracks) t.id}),
    );
  }

  /// Stable identity: the folder path, `folder#album`, or the file path.
  final String key;
  final String directory;
  final String title;
  final String author;
  final List<ChapterDraft> chapters;

  /// Distinct track ids in chapter order.
  final List<int> trackIds;

  int get totalMs => chapters.fold(0, (s, c) => s + c.durationMs);
  bool get isSingleFile => trackIds.length == 1;

  List<BookChapter> toBookChapters(int bookId) => [for (final c in chapters) c.toBookChapter(bookId)];

  @override
  String toString() => 'BookDraft("$title" by "$author", ${chapters.length} ch, $totalMs ms)';

  static String _trackTitle(Track t) {
    if (t.title.trim().isNotEmpty) return t.title.trim();
    final name = t.fileName;
    final dot = name.lastIndexOf('.');
    return dot <= 0 ? name : name.substring(0, dot);
  }

  static String _lastSegment(String dir) {
    final trimmed = dir.endsWith('/') && dir.length > 1 ? dir.substring(0, dir.length - 1) : dir;
    final seg = trimmed.substring(trimmed.lastIndexOf('/') + 1);
    return seg.isEmpty ? trimmed : seg;
  }

  static String? _majority(Iterable<String> values) {
    final counts = <String, int>{};
    for (final v in values) {
      if (v.isNotEmpty) counts[v] = (counts[v] ?? 0) + 1;
    }
    String? best;
    var bestCount = 0;
    for (final e in counts.entries) {
      if (e.value > bestCount) {
        best = e.key;
        bestCount = e.value;
      }
    }
    return best;
  }

  /// Sorts by start, fills missing ends, clamps to the file and drops empty spans.
  static List<EmbeddedChapter> _normalize(List<EmbeddedChapter> raw, int fileMs) {
    if (raw.isEmpty) return const [];
    final sorted = [...raw]..sort((a, b) => a.startMs.compareTo(b.startMs));
    // Unknown file length: trust the chapter list itself.
    if (fileMs <= 0) {
      fileMs = sorted.fold(0, (m, c) => [m, c.startMs, c.endMs ?? 0].reduce((a, b) => a > b ? a : b));
    }
    final out = <EmbeddedChapter>[];
    for (var i = 0; i < sorted.length; i++) {
      final c = sorted[i];
      final nextStart = i + 1 < sorted.length ? sorted[i + 1].startMs : fileMs;
      final start = c.startMs.clamp(0, fileMs);
      final end = (c.endMs ?? nextStart).clamp(start, fileMs);
      if (end > start) out.add(EmbeddedChapter(title: c.title, startMs: start, endMs: end));
    }
    return out;
  }
}
