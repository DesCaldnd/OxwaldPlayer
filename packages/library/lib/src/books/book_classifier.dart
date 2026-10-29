import 'dart:math' as math;

import 'package:oxwald_core/oxwald_core.dart';

import 'book_draft.dart';
import 'book_inputs.dart';

/// Which rule of §4.1 contributed points.
enum ScoreSignal {
  /// `.m4b` / `.aa` / `.aax`: +5.
  containerExtension,

  /// Genre tag Audiobook / Spoken / Аудиокнига: +4.
  genreTag,

  /// Duration > 20 min: +2.
  longDuration,

  /// Duration > 60 min: +3 (replaces [longDuration], not cumulative).
  veryLongDuration,

  /// Path mentions audiobook / книг / books: +2.
  bookPath,

  /// File is part of a numbered series of similar-length files: +2.
  numberedSeries,

  /// Embedder says voice without music: +2.
  voiceWithoutMusic,
}

/// One explained contribution to a track's score.
class ScoreReason {
  const ScoreReason(this.signal, this.points, this.detail);

  final ScoreSignal signal;
  final int points;

  /// Human-readable (developer-facing) explanation, e.g. `extension .m4b`.
  final String detail;

  @override
  String toString() => '+$points ${signal.name} ($detail)';
}

/// Explainable result of scoring a single track.
class ScoreBreakdown {
  const ScoreBreakdown({required this.trackId, required this.reasons, required this.threshold});

  final int trackId;
  final List<ScoreReason> reasons;
  final int threshold;

  int get total => reasons.fold(0, (s, r) => s + r.points);
  bool get isBook => total >= threshold;
  bool has(ScoreSignal signal) => reasons.any((r) => r.signal == signal);

  @override
  String toString() => 'ScoreBreakdown(#$trackId $total/$threshold: ${reasons.join(', ')})';
}

/// Why a track ended up with its kind.
enum KindSource {
  /// User marked it manually (`Track.kindManual`); always wins.
  manual,

  /// Its own score.
  score,

  /// Promoted to a book because ≥ [BookClassifierConfig.folderBookRatio] of
  /// its folder are books.
  folderRule,
}

/// Tunable thresholds for [BookClassifier]. Defaults follow §4.1.
class BookClassifierConfig {
  const BookClassifierConfig({
    this.threshold = 3,
    this.longDurationMs = 20 * 60 * 1000,
    this.veryLongDurationMs = 60 * 60 * 1000,
    this.minSeriesFiles = 5,
    this.maxSeriesCv = 0.5,
    this.minVoiceScore = 0.7,
    this.maxMusicality = 0.3,
    this.folderBookRatio = 0.7,
  });

  /// Score at which a track counts as a book.
  final int threshold;
  final int longDurationMs;
  final int veryLongDurationMs;

  /// Minimum numbered files in a folder for [ScoreSignal.numberedSeries].
  final int minSeriesFiles;

  /// "Similar durations": the coefficient of variation (population standard
  /// deviation divided by the mean) of the numbered files' durations must be
  /// ≤ this value.
  final double maxSeriesCv;

  /// [ScoreSignal.voiceWithoutMusic] fires when voiceScore ≥ [minVoiceScore]
  /// and musicality ≤ [maxMusicality] (both must be known).
  final double minVoiceScore;
  final double maxMusicality;

  /// Share of book files that turns a whole folder into one book.
  final double folderBookRatio;
}

/// Output of [BookClassifier.classifyLibrary].
class ClassificationResult {
  const ClassificationResult({required this.kinds, required this.sources, required this.scores, required this.books});

  /// Final kind per track id.
  final Map<int, TrackKind> kinds;

  /// Why each track got its kind.
  final Map<int, KindSource> sources;

  /// Score breakdown per track id (computed for manual tracks too).
  final Map<int, ScoreBreakdown> scores;

  /// Books assembled from the book tracks.
  final List<BookDraft> books;

  /// Returns [tracks] with `kind` set to the classified value. Manual flags
  /// are left untouched; unknown tracks are returned unchanged.
  List<Track> applyTo(Iterable<Track> tracks) => [
    for (final t in tracks) kinds[t.id] == null || kinds[t.id] == t.kind ? t : t.copyWith(kind: kinds[t.id]),
  ];
}

/// Audiobook detection by scoring (§4.1).
///
/// Grouping rules for [classifyLibrary]:
/// * Tracks are grouped by directory (`Track.directory`).
/// * If ≥ 70% of a folder's tracks are books (manual kinds counted as set by
///   the user), every non-manual track of the folder becomes a book.
/// * Book tracks of such a folder form **one** book with chapters in natural
///   filename order — except container files (`.m4b/.aa/.aax`), which are
///   self-contained: they are grouped by a non-empty album tag, and a container
///   with no album tag is a book on its own.
/// * In other folders every book track is a separate single-file book.
/// * A file with embedded chapters contributes those chapters; otherwise the
///   file is one chapter.
class BookClassifier {
  const BookClassifier({this.config = const BookClassifierConfig()});

  final BookClassifierConfig config;

  static const containerExtensions = {'m4b', 'aa', 'aax'};
  static const _genreTokens = [
    'audiobook',
    'audio book',
    'audio-book',
    'spoken',
    'аудиокниг',
    'аудио книг',
    'аудио-книг',
  ];
  static const _pathTokens = ['audiobook', 'audio book', 'книг', 'books'];

  static final _keywordNumbering = RegExp(
    r'(?:^|[^a-zа-яё])(?:глава|гл|chapter|chap|ch|часть|ч|part|pt|track|трек|disc|cd)'
    r'[\s._#№-]*\d+',
  );
  static final _leadingNumbering = RegExp(r'^\d{1,4}(?:[\s._\-–—)]|$)');

  /// Lower-cased extension of [path] without the dot, or '' when none.
  static String extensionOf(String path) {
    final name = path.substring(path.lastIndexOf('/') + 1);
    final dot = name.lastIndexOf('.');
    return dot <= 0 ? '' : name.substring(dot + 1).toLowerCase();
  }

  static String _baseName(String fileName) {
    final dot = fileName.lastIndexOf('.');
    return dot <= 0 ? fileName : fileName.substring(0, dot);
  }

  /// Whether a file name looks like part of a numbered series:
  /// «Глава 3», «Chapter 03», «Часть 2», «Part 1», «01_…», «001 - …», «Track 01».
  static bool isNumberedName(String fileName) {
    final base = _baseName(fileName).toLowerCase().trim();
    return _leadingNumbering.hasMatch(base) || _keywordNumbering.hasMatch(base);
  }

  /// Coefficient of variation (population σ / mean) of [values]; infinity for
  /// an empty list or a non-positive mean.
  static double coefficientOfVariation(List<int> values) {
    if (values.isEmpty) return double.infinity;
    final mean = values.fold<double>(0, (s, v) => s + v) / values.length;
    if (mean <= 0) return double.infinity;
    final variance = values.fold<double>(0, (s, v) => s + (v - mean) * (v - mean)) / values.length;
    return math.sqrt(variance) / mean;
  }

  /// Ids of [folder]'s tracks that earn [ScoreSignal.numberedSeries]: the
  /// numbered files, if there are ≥ `minSeriesFiles` of them and their
  /// durations have CV ≤ `maxSeriesCv`. Empty otherwise.
  Set<int> numberedSeriesIds(Iterable<Track> folder) {
    final numbered = folder.where((t) => isNumberedName(t.fileName)).toList();
    if (numbered.length < config.minSeriesFiles) return const {};
    final cv = coefficientOfVariation([for (final t in numbered) t.durationMs]);
    if (cv > config.maxSeriesCv) return const {};
    return {for (final t in numbered) t.id};
  }

  /// Scores one track. [folder] are the tracks in the same directory (may
  /// include [track]); it is only needed for [ScoreSignal.numberedSeries].
  ScoreBreakdown scoreTrack(Track track, {TrackExtras? extras, Iterable<Track> folder = const []}) =>
      _score(track, extras, numberedSeriesIds(folder).contains(track.id));

  ScoreBreakdown _score(Track track, TrackExtras? extras, bool inSeries) {
    final reasons = <ScoreReason>[];
    final ext = extensionOf(track.path);
    if (containerExtensions.contains(ext)) {
      reasons.add(ScoreReason(ScoreSignal.containerExtension, 5, 'extension .$ext'));
    }
    final genre = track.genre.toLowerCase();
    if (_genreTokens.any(genre.contains)) {
      reasons.add(ScoreReason(ScoreSignal.genreTag, 4, 'genre "${track.genre}"'));
    }
    final minutes = track.durationMs ~/ 60000;
    if (track.durationMs > config.veryLongDurationMs) {
      reasons.add(ScoreReason(ScoreSignal.veryLongDuration, 3, 'duration $minutes min'));
    } else if (track.durationMs > config.longDurationMs) {
      reasons.add(ScoreReason(ScoreSignal.longDuration, 2, 'duration $minutes min'));
    }
    final path = track.path.toLowerCase();
    for (final token in _pathTokens) {
      if (path.contains(token)) {
        reasons.add(ScoreReason(ScoreSignal.bookPath, 2, 'path contains "$token"'));
        break;
      }
    }
    if (inSeries) {
      reasons.add(const ScoreReason(ScoreSignal.numberedSeries, 2, 'numbered series in folder'));
    }
    final voice = extras?.voiceScore, music = extras?.musicality;
    if (voice != null && music != null && voice >= config.minVoiceScore && music <= config.maxMusicality) {
      reasons.add(ScoreReason(ScoreSignal.voiceWithoutMusic, 2, 'voice $voice, musicality $music'));
    }
    return ScoreBreakdown(trackId: track.id, reasons: reasons, threshold: config.threshold);
  }

  /// Classifies every track and assembles books. [extras] is keyed by track id.
  ClassificationResult classifyLibrary(List<Track> tracks, {Map<int, TrackExtras> extras = const {}}) {
    final folders = <String, List<Track>>{};
    for (final t in tracks) {
      folders.putIfAbsent(t.directory, () => []).add(t);
    }
    final kinds = <int, TrackKind>{};
    final sources = <int, KindSource>{};
    final scores = <int, ScoreBreakdown>{};
    final books = <BookDraft>[];

    for (final entry in folders.entries) {
      final folder = entry.value;
      final series = numberedSeriesIds(folder);
      for (final t in folder) {
        final s = _score(t, extras[t.id], series.contains(t.id));
        scores[t.id] = s;
        if (t.kindManual) {
          kinds[t.id] = t.kind;
          sources[t.id] = KindSource.manual;
        } else {
          kinds[t.id] = s.isBook ? TrackKind.book : TrackKind.music;
          sources[t.id] = KindSource.score;
        }
      }
      final bookCount = folder.where((t) => kinds[t.id] == TrackKind.book).length;
      final folderIsBook = bookCount / folder.length >= config.folderBookRatio;
      if (folderIsBook) {
        for (final t in folder) {
          if (sources[t.id] == KindSource.score && kinds[t.id] == TrackKind.music) {
            kinds[t.id] = TrackKind.book;
            sources[t.id] = KindSource.folderRule;
          }
        }
      }
      final bookTracks = folder.where((t) => kinds[t.id] == TrackKind.book).toList()
        ..sort((a, b) {
          final c = naturalCompare(a.fileName, b.fileName);
          return c != 0 ? c : a.path.compareTo(b.path);
        });
      books.addAll(_assemble(entry.key, bookTracks, folderIsBook, extras));
    }
    books.sort((a, b) {
      final c = naturalCompare(a.directory, b.directory);
      return c != 0 ? c : naturalCompare(a.key, b.key);
    });
    return ClassificationResult(kinds: kinds, sources: sources, scores: scores, books: books);
  }

  List<BookDraft> _assemble(String dir, List<Track> bookTracks, bool folderIsBook, Map<int, TrackExtras> extras) {
    if (bookTracks.isEmpty) return const [];
    if (!folderIsBook) {
      return [
        for (final t in bookTracks) BookDraft.fromTracks(directory: dir, key: t.path, tracks: [t], extras: extras),
      ];
    }
    final regular = <Track>[];
    final byAlbum = <String, List<Track>>{};
    final out = <BookDraft>[];
    for (final t in bookTracks) {
      if (!containerExtensions.contains(extensionOf(t.path))) {
        regular.add(t);
      } else if (t.album.trim().isEmpty) {
        out.add(BookDraft.fromTracks(directory: dir, key: t.path, tracks: [t], extras: extras));
      } else {
        byAlbum.putIfAbsent(t.album.trim(), () => []).add(t);
      }
    }
    if (regular.isNotEmpty) {
      out.add(BookDraft.fromTracks(directory: dir, key: dir, tracks: regular, extras: extras));
    }
    for (final e in byAlbum.entries) {
      out.add(BookDraft.fromTracks(directory: dir, key: '$dir#${e.key}', tracks: e.value, extras: extras));
    }
    return out;
  }
}
