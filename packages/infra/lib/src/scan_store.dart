import 'dart:convert';

import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_library/oxwald_library.dart';

/// [ScanStorePort] over [OxwaldDatabase].
///
/// * Missing files are a *soft delete* (`track.missing_since`): the row with
///   its stats, embedding and playlist items stays, default listings skip it,
///   and a later move match or re-insert at the same path makes it present
///   again with the same id.
/// * Folder mtimes live in `folder.mtime`.
/// * Chapters embedded in a file (M4B) are kept in `settings` under
///   `scan.chapters.<trackId>` (JSON), so the book step can build single-file
///   books on later incremental scans where the file is not re-read.
class DbScanStore implements ScanStorePort {
  DbScanStore(this.db);

  final OxwaldDatabase db;

  static const chaptersKeyPrefix = 'scan.chapters.';

  SettingsDao get _settings => db.settingsDao;
  TracksDao get _tracks => db.tracksDao;

  /// Ids of tracks currently marked missing.
  Future<Set<int>> missingIds() async => (await _tracks.missingIds()).toSet();

  /// When [trackId] was marked missing (ms), or null when it is present.
  Future<int?> missingSince(int trackId) => _tracks.missingSince(trackId);

  /// Embedded chapters stored for [trackIds] (only tracks that have some).
  Future<Map<int, List<EmbeddedChapter>>> chaptersFor(Iterable<int> trackIds) async {
    final out = <int, List<EmbeddedChapter>>{};
    for (final id in trackIds) {
      final raw = await _settings.getString('$chaptersKeyPrefix$id');
      if (raw == null) continue;
      final list = decodeChapters(raw);
      if (list.isNotEmpty) out[id] = list;
    }
    return out;
  }

  /// Hard-deletes tracks missing since before [beforeMs] (stats cascade).
  /// Returns the deleted ids.
  Future<List<int>> purgeMissing({required int beforeMs}) => db.transaction(() async {
    final ids = await _tracks.purgeMissing(beforeMs);
    for (final id in ids) {
      await _settings.remove('$chaptersKeyPrefix$id');
    }
    return ids;
  });

  // ------------------------------------------------------------------ port

  @override
  Future<List<Track>> loadTracks() => _tracks.all(const TrackFilter(hidden: null));

  @override
  Future<Map<String, int>> loadFolderMtimes() => db.foldersDao.mtimes();

  @override
  Future<List<Track>> findByHeadHash(String headHash, int durationMs, {int toleranceMs = 1000}) =>
      _tracks.byHeadHash(headHash, durationMs, toleranceMs: toleranceMs);

  @override
  Future<Map<String, int>> ensureFolders(Map<String, int?> mtimeByPath) => db.transaction(() async {
    final ids = <String, int>{};
    for (final e in mtimeByPath.entries) {
      final id = ids[e.key] = await db.foldersDao.ensurePath(e.key);
      if (e.value case final m?) await db.foldersDao.setMtime(id, m);
    }
    return ids;
  });

  @override
  Future<void> upsertTracks(List<ScannedTrack> batch) => db.transaction(() async {
    final byPath = <ScannedTrack>[];
    for (final s in batch) {
      if (s.change == ScanChange.moved && s.track.id > 0) {
        final t = s.track;
        final clash = await _tracks.byPath(t.path);
        if (clash != null && clash.id != t.id) {
          // A stale (missing) row still holds the new path: the moved track wins.
          await _tracks.deleteByIds([clash.id]);
          await _settings.remove('$chaptersKeyPrefix${clash.id}');
        }
        if (await _tracks.updateTrack(t)) {
          await _tracks.clearMissing([t.id]);
          await _storeChapters(t.id, s.chapters);
          continue;
        }
      }
      byPath.add(s);
    }
    if (byPath.isEmpty) return;
    // upsertAll clears `missing_since` of rows it matches by path.
    final ids = await _tracks.upsertAll(byPath.map((s) => s.track));
    for (var i = 0; i < ids.length; i++) {
      await _storeChapters(ids[i], byPath[i].chapters);
    }
  });

  Future<void> _storeChapters(int trackId, List<EmbeddedChapter> chapters) => chapters.isEmpty
      ? _settings.remove('$chaptersKeyPrefix$trackId')
      : _settings.setString('$chaptersKeyPrefix$trackId', encodeChapters(chapters));

  @override
  Future<void> markMissing(List<int> trackIds) => _tracks.markMissing(trackIds, db.clock.nowMs());

  // ------------------------------------------------------------------ JSON

  static String encodeChapters(List<EmbeddedChapter> chapters) => jsonEncode([
    for (final c in chapters) {'t': c.title, 's': c.startMs, 'e': ?c.endMs},
  ]);

  /// Lenient: malformed input yields an empty list.
  static List<EmbeddedChapter> decodeChapters(String raw) {
    try {
      return [
        for (final e in (jsonDecode(raw) as List<Object?>).cast<Map<Object?, Object?>>())
          EmbeddedChapter(title: e['t']! as String, startMs: e['s']! as int, endMs: e['e'] as int?),
      ];
    } catch (_) {
      return const [];
    }
  }
}
