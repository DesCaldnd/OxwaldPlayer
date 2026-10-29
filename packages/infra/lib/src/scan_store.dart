import 'dart:convert';

import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_library/oxwald_library.dart';

/// [ScanStorePort] over [OxwaldDatabase].
///
/// The schema has no "missing" or folder-mtime columns, so this store keeps
/// that state in the `settings` table:
///
/// * `scan.missing` — JSON `{"<trackId>": {"hidden": bool, "since": ms}}`.
///   A missing track is a *soft delete*: the row (with its stats, embedding,
///   playlist items) stays and is set `hidden = true` so library listings skip
///   it; its original `hidden` flag is kept here and restored when the file
///   comes back (same path or a move match).
/// * `scan.folder_mtimes` — JSON `{"<folder path>": mtimeMs}`.
/// * `scan.chapters.<trackId>` — JSON chapters embedded in the file (M4B), so
///   the book step can build single-file books on later incremental scans
///   where the file is not re-read.
class DbScanStore implements ScanStorePort {
  DbScanStore(this.db);

  final OxwaldDatabase db;

  static const missingKey = 'scan.missing';
  static const folderMtimesKey = 'scan.folder_mtimes';
  static const chaptersKeyPrefix = 'scan.chapters.';

  SettingsDao get _settings => db.settingsDao;
  TracksDao get _tracks => db.tracksDao;

  // ------------------------------------------------------------------ state

  Future<Map<int, ({bool hidden, int since})>> _loadMissing() async {
    final raw = await _settings.getString(missingKey);
    if (raw == null) return {};
    try {
      final map = (jsonDecode(raw) as Map).cast<String, Object?>();
      return {
        for (final e in map.entries)
          int.parse(e.key): (
            hidden: ((e.value! as Map)['hidden'] as bool?) ?? false,
            since: ((e.value! as Map)['since'] as int?) ?? 0,
          ),
      };
    } catch (_) {
      return {};
    }
  }

  Future<void> _saveMissing(Map<int, ({bool hidden, int since})> m) => m.isEmpty
      ? _settings.remove(missingKey)
      : _settings.setString(
          missingKey,
          jsonEncode({
            for (final e in m.entries) '${e.key}': {'hidden': e.value.hidden, 'since': e.value.since},
          }),
        );

  /// Ids of tracks currently marked missing.
  Future<Set<int>> missingIds() async => (await _loadMissing()).keys.toSet();

  /// When [trackId] was marked missing (ms), or null when it is present.
  Future<int?> missingSince(int trackId) async => (await _loadMissing())[trackId]?.since;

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
    final missing = await _loadMissing();
    final ids = [
      for (final e in missing.entries)
        if (e.value.since < beforeMs) e.key,
    ]..sort();
    if (ids.isEmpty) return ids;
    await _tracks.deleteByIds(ids);
    for (final id in ids) {
      missing.remove(id);
      await _settings.remove('$chaptersKeyPrefix$id');
    }
    await _saveMissing(missing);
    return ids;
  });

  // ------------------------------------------------------------------ port

  @override
  Future<List<Track>> loadTracks() async {
    final missing = await _loadMissing();
    final all = await _tracks.all(const TrackFilter(hidden: null));
    return [
      for (final t in all)
        if (!missing.containsKey(t.id)) t,
    ];
  }

  @override
  Future<Map<String, int>> loadFolderMtimes() async {
    final raw = await _settings.getString(folderMtimesKey);
    if (raw == null) return {};
    try {
      return (jsonDecode(raw) as Map).map((k, v) => MapEntry(k as String, v as int));
    } catch (_) {
      return {};
    }
  }

  @override
  Future<List<Track>> findByHeadHash(String headHash, int durationMs, {int toleranceMs = 1000}) async {
    final missing = await _loadMissing();
    final found = await _tracks.byHeadHash(headHash, durationMs, toleranceMs: toleranceMs);
    // Report missing tracks with their real hidden flag, so a scanner that
    // copies it from the match writes the right value back.
    return [for (final t in found) missing[t.id] == null ? t : t.copyWith(hidden: missing[t.id]!.hidden)];
  }

  @override
  Future<Map<String, int>> ensureFolders(Map<String, int?> mtimeByPath) => db.transaction(() async {
    final ids = <String, int>{};
    final mtimes = await loadFolderMtimes();
    var changed = false;
    for (final e in mtimeByPath.entries) {
      ids[e.key] = await db.foldersDao.ensurePath(e.key);
      final m = e.value;
      if (m != null && mtimes[e.key] != m) {
        mtimes[e.key] = m;
        changed = true;
      }
    }
    if (changed) await _settings.setString(folderMtimesKey, jsonEncode(mtimes));
    return ids;
  });

  @override
  Future<void> upsertTracks(List<ScannedTrack> batch) => db.transaction(() async {
    final missing = await _loadMissing();
    var missingChanged = false;
    final ids = <int>[];
    final byPath = <ScannedTrack>[];
    for (final s in batch) {
      if (s.change == ScanChange.moved && s.track.id > 0) {
        final t = s.track;
        final clash = await _tracks.byPath(t.path);
        if (clash != null && clash.id != t.id) {
          // A stale (missing) row still holds the new path: the moved track wins.
          await _tracks.deleteByIds([clash.id]);
          await _settings.remove('$chaptersKeyPrefix${clash.id}');
          missingChanged |= missing.remove(clash.id) != null;
        }
        if (await _tracks.updateTrack(t)) {
          ids.add(t.id);
          await _storeChapters(t.id, s.chapters);
          continue;
        }
      }
      byPath.add(s);
    }
    if (byPath.isNotEmpty) {
      final newIds = await _tracks.upsertAll(byPath.map((s) => s.track));
      for (var i = 0; i < newIds.length; i++) {
        await _storeChapters(newIds[i], byPath[i].chapters);
      }
      ids.addAll(newIds);
    }
    for (final id in ids) {
      final m = missing.remove(id);
      if (m == null) continue;
      missingChanged = true;
      await _tracks.setHidden([id], m.hidden);
    }
    if (missingChanged) await _saveMissing(missing);
  });

  Future<void> _storeChapters(int trackId, List<EmbeddedChapter> chapters) => chapters.isEmpty
      ? _settings.remove('$chaptersKeyPrefix$trackId')
      : _settings.setString('$chaptersKeyPrefix$trackId', encodeChapters(chapters));

  @override
  Future<void> markMissing(List<int> trackIds) => db.transaction(() async {
    if (trackIds.isEmpty) return;
    final missing = await _loadMissing();
    final now = db.clock.nowMs();
    final rows = await _tracks.byIds(trackIds);
    final toHide = <int>[];
    for (final t in rows) {
      if (missing.containsKey(t.id)) continue;
      missing[t.id] = (hidden: t.hidden, since: now);
      if (!t.hidden) toHide.add(t.id);
    }
    if (toHide.isNotEmpty) await _tracks.setHidden(toHide, true);
    await _saveMissing(missing);
  });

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
