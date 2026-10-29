import 'dart:math';
import 'dart:typed_data';

import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';

import '../../../domain/tag_editor.dart';
import '../logic/tag_backup.dart';
import '../logic/tag_values.dart';

/// Reads a track's embedded cover (platform); null when there is none.
typedef TrackCoverReader = Future<Uint8List?> Function(Track track);

/// [TagEditorRepository] over [OxwaldDatabase] (`track`, `tag_backup`) and a [TagWriter] port.
class DbTagEditorRepository implements TagEditorRepository {
  DbTagEditorRepository(this._db, this._writer, {TrackCoverReader? coverReader, Random? random})
    : _coverReader = coverReader,
      _random = random ?? Random();

  final OxwaldDatabase _db;
  final TagWriter _writer;
  final TrackCoverReader? _coverReader;
  final Random _random;

  @override
  Future<List<Track>> loadTracks(List<int> ids) => _db.tracksDao.byIds(ids, includeMissing: true);

  @override
  Future<Uint8List?> trackCover(int trackId) async {
    final reader = _coverReader;
    final track = await _db.tracksDao.byId(trackId);
    if (reader == null || track == null) return null;
    try {
      return await reader(track);
    } on Object {
      return null;
    }
  }

  Future<void> _purge() => _db.tagBackupDao.purgeOlderThan(_db.clock.nowMs() - tagBackupRetention.inMilliseconds);

  @override
  Future<BatchInfo?> lastBatchInfo() async {
    await _purge();
    final ids = await _db.tagBackupDao.batchIds();
    if (ids.isEmpty) return null;
    final rows = await _db.tagBackupDao.batchById(ids.first);
    if (rows.isEmpty) return null;
    return BatchInfo(batchId: ids.first, createdAt: batchTime(ids.first) ?? _db.clock.now(), trackCount: rows.length);
  }

  @override
  Future<BatchReport> apply(List<TrackTagEdit> edits) async {
    await _purge();
    final batchId = newBatchId(_db.clock.nowMs(), _random);
    final tracks = {
      for (final t in await loadTracks([for (final e in edits) e.trackId])) t.id: t,
    };
    final outcomes = <TrackOutcome>[];
    final todo = <(Track, TrackTagEdit)>[];
    final backups = <int, String>{};
    for (final e in edits) {
      final t = tracks[e.trackId];
      if (t == null) {
        outcomes.add(TrackOutcome(trackId: e.trackId, path: '', error: 'track not found'));
        continue;
      }
      final coverChanged = e.cover is! CoverUnchanged;
      Uint8List? oldCover;
      if (coverChanged) oldCover = await trackCover(t.id);
      backups[t.id] = TrackBackup.of(t, e.fields.keys, coverChanged: coverChanged, cover: oldCover).toJson();
      todo.add((t, e));
    }
    if (todo.isEmpty) return BatchReport(batchId: batchId, outcomes: outcomes);

    await _db.tagBackupDao.saveBatch(batchId, backups);
    final results = await _write([
      for (final (t, e) in todo) TagWriteRequest(t.path, fields: e.fields, cover: e.cover),
    ]);
    final okIds = <int>[];
    for (var i = 0; i < todo.length; i++) {
      final (t, e) = todo[i];
      final r = results[i];
      if (r.ok) {
        okIds.add(t.id);
        await _db.tracksDao.updateTrack(applyTagFields(t, e.fields));
      }
      outcomes.add(TrackOutcome(trackId: t.id, path: t.path, error: r.message));
    }
    // Only successfully written tracks can be undone.
    if (okIds.length != todo.length) {
      await _db.tagBackupDao.deleteBatch(batchId);
      if (okIds.isNotEmpty) await _db.tagBackupDao.saveBatch(batchId, {for (final id in okIds) id: backups[id]!});
    }
    return BatchReport(batchId: batchId, outcomes: outcomes);
  }

  @override
  Future<BatchReport> undoLast() async {
    final info = await lastBatchInfo();
    if (info == null) return const BatchReport(batchId: '', outcomes: [], isUndo: true);
    final rows = await _db.tagBackupDao.batchById(info.batchId);
    final tracks = {for (final t in await loadTracks(rows.keys.toList())) t.id: t};
    final outcomes = <TrackOutcome>[];
    final todo = <(Track, TrackTagEdit)>[];
    final remaining = <int, String>{};
    for (final MapEntry(key: id, value: json) in rows.entries) {
      final t = tracks[id];
      final backup = TrackBackup.tryParse(json);
      if (t == null || backup == null) {
        outcomes.add(
          TrackOutcome(trackId: id, path: t?.path ?? '', error: t == null ? 'track not found' : 'bad backup'),
        );
        // Nothing can be restored for it; drop the backup.
        continue;
      }
      todo.add((t, backup.toEdit(id)));
    }
    final results = await _write([
      for (final (t, e) in todo) TagWriteRequest(t.path, fields: e.fields, cover: e.cover),
    ]);
    for (var i = 0; i < todo.length; i++) {
      final (t, e) = todo[i];
      final r = results[i];
      if (r.ok) {
        await _db.tracksDao.updateTrack(applyTagFields(t, e.fields));
      } else {
        remaining[t.id] = rows[t.id]!;
      }
      outcomes.add(TrackOutcome(trackId: t.id, path: t.path, error: r.message));
    }
    await _db.tagBackupDao.deleteBatch(info.batchId);
    if (remaining.isNotEmpty) await _db.tagBackupDao.saveBatch(info.batchId, remaining);
    return BatchReport(batchId: info.batchId, outcomes: outcomes, isUndo: true);
  }

  /// One writer call; a thrown error or a short answer becomes per-file failures.
  Future<List<TagWriteResult>> _write(List<TagWriteRequest> requests) async {
    if (requests.isEmpty) return const [];
    List<TagWriteResult> raw;
    try {
      raw = await _writer.writeTags(requests);
    } on Object catch (e) {
      final msg = e.toString();
      return [for (final r in requests) TagWriteResult.failure(r.path, msg)];
    }
    return [
      for (var i = 0; i < requests.length; i++)
        i < raw.length ? raw[i] : TagWriteResult.failure(requests[i].path, 'no result'),
    ];
  }
}
