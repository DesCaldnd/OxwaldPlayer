import 'dart:typed_data';

import 'package:oxwald_core/oxwald_core.dart' show Track;

/// Tag fields of the batch tag editor (§10.2, screen 04).
enum TagKey {
  title,
  artist,
  albumArtist,
  album,
  year(numeric: true),
  genre,
  trackNo(numeric: true),
  discNo(numeric: true);

  const TagKey({this.numeric = false});

  /// Values are `int?` when true, `String?` otherwise (null / blank / ≤ 0 means "no value").
  final bool numeric;
}

/// What happens to the embedded cover.
sealed class CoverChange {
  const CoverChange();

  static const unchanged = CoverUnchanged();
  static const removed = CoverRemoved();
}

final class CoverUnchanged extends CoverChange {
  const CoverUnchanged();
}

final class CoverRemoved extends CoverChange {
  const CoverRemoved();
}

final class CoverReplaced extends CoverChange {
  const CoverReplaced(this.bytes);

  /// JPEG / PNG.
  final Uint8List bytes;
}

/// The change of one track: only the fields to change are present.
class TrackTagEdit {
  const TrackTagEdit(this.trackId, {this.fields = const {}, this.cover = CoverChange.unchanged});

  final int trackId;
  final Map<TagKey, Object?> fields;
  final CoverChange cover;

  bool get isEmpty => fields.isEmpty && cover is CoverUnchanged;
}

/// One file handed to the [TagWriter].
class TagWriteRequest {
  const TagWriteRequest(this.path, {this.fields = const {}, this.cover = CoverChange.unchanged});

  final String path;
  final Map<TagKey, Object?> fields;
  final CoverChange cover;
}

/// Per-file outcome of [TagWriter.writeTags].
class TagWriteResult {
  const TagWriteResult.ok(this.path) : message = null;

  const TagWriteResult.failure(this.path, String this.message);

  final String path;

  /// Null when the file was written.
  final String? message;

  bool get ok => message == null;
}

/// Writes tags into audio files. One call = the whole batch (a single system consent on Android 11+); returns one
/// result per request, in order. May throw for whole-batch failures (all files count as failed then).
abstract interface class TagWriter {
  Future<List<TagWriteResult>> writeTags(List<TagWriteRequest> requests);
}

/// Outcome for one track in a [BatchReport].
class TrackOutcome {
  const TrackOutcome({required this.trackId, required this.path, this.error});

  final int trackId;
  final String path;

  /// Null when written.
  final String? error;

  bool get ok => error == null;
}

/// Report of an applied (or undone) batch.
class BatchReport {
  const BatchReport({required this.batchId, required this.outcomes, this.isUndo = false});

  final String batchId;
  final List<TrackOutcome> outcomes;
  final bool isUndo;

  int get okCount => outcomes.where((o) => o.ok).length;
  int get failedCount => outcomes.length - okCount;
  List<TrackOutcome> get failures => [
    for (final o in outcomes)
      if (!o.ok) o,
  ];
}

/// The last undoable batch.
class BatchInfo {
  const BatchInfo({required this.batchId, required this.createdAt, required this.trackCount});

  final String batchId;
  final DateTime createdAt;
  final int trackCount;
}

/// Batch tag editing and its undo (§10.2). `DbTagEditorRepository` is the database-backed implementation.
abstract interface class TagEditorRepository {
  /// Tracks for [ids], in the order of [ids] (unknown ids are skipped).
  Future<List<Track>> loadTracks(List<int> ids);

  /// Embedded cover of a track, null when it has none.
  Future<Uint8List?> trackCover(int trackId);

  /// Backs up the old tags, writes the whole batch with one writer call and updates the database rows of the
  /// successfully written files.
  Future<BatchReport> apply(List<TrackTagEdit> edits);

  /// Restores the tags of the last batch from its backup (available 7 days).
  Future<BatchReport> undoLast();

  /// The batch [undoLast] would restore; null when there is none (or it is older than 7 days).
  Future<BatchInfo?> lastBatchInfo();
}
