import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:oxwald_core/oxwald_core.dart';
import 'package:oxwald_data/oxwald_data.dart';
import 'package:oxwald_library/oxwald_library.dart';
import 'package:oxwald_stats/oxwald_stats.dart';

import 'estimate.dart';
import 'exporter.dart' show loadAllTracks;
import 'format.dart';
import 'matching.dart';
import 'ports.dart';
import 'reader.dart';

class _PendingBookRestore {
  const _PendingBookRestore(this.book, this.tracks);

  factory _PendingBookRestore.fromJson(Map<String, Object?> json) =>
      _PendingBookRestore(BackupBook.fromJson((json['book']! as Map).cast<String, Object?>()), [
        for (final track in json['tracks']! as List<Object?>)
          CatalogTrack.fromJson((track! as Map).cast<String, Object?>()),
      ]);

  final BackupBook book;
  final List<CatalogTrack> tracks;

  Map<String, Object?> toJson() => {
    'book': book.toJson(),
    'tracks': [for (final track in tracks) track.toJson()],
  };
}

/// What to do when the local and the imported rating of a track disagree
/// (like vs dislike). Ratings carry no timestamp, so "newer wins" cannot be
/// decided; instead the union is kept: an unrated side takes the other side's
/// rating, and only a real conflict needs a policy.
enum RatingConflict { keepExisting, preferIncoming }

class ImportOptions {
  const ImportOptions({
    this.applyTags = true,
    this.ratingConflict = RatingConflict.keepExisting,
    this.overwriteSettings = false,
    this.applyDeviceHints = false,
    this.replaceQueue = false,
    this.audioRestorer,
    this.afterAudioRestore,
  });

  /// Copy edited tags (title, artist, album…) onto matched tracks.
  final bool applyTags;
  final RatingConflict ratingConflict;

  /// Apply imported settings even where the target has a non-default value.
  final bool overwriteSettings;

  /// Also apply device-specific settings (scan roots…).
  final bool applyDeviceHints;

  /// Replace a queue that already exists on the target.
  final bool replaceQueue;

  /// Restores the archive's audio files first, then runs [afterAudioRestore]
  /// (typically a library rescan) before tracks are matched.
  final AudioRestorer? audioRestorer;
  final Future<void> Function()? afterAudioRestore;
}

/// What an import did (§11.2.2).
class ImportReport {
  const ImportReport({
    required this.match,
    required this.eventsAdded,
    required this.eventsDuplicate,
    required this.eventsUnmatched,
    required this.statsRecomputed,
    required this.ratingsApplied,
    required this.ratingConflicts,
    required this.tagsUpdated,
    required this.flagsUpdated,
    required this.playlistsCreated,
    required this.playlistsMerged,
    required this.playlistItemsAdded,
    required this.booksCreated,
    required this.booksUpdated,
    required this.booksSkipped,
    required this.bookmarksAdded,
    required this.settingsApplied,
    required this.queueRestored,
    required this.embeddingsImported,
    required this.audioRestored,
  });

  final MatchResult match;
  final int eventsAdded;
  final int eventsDuplicate;

  /// Events dropped because their track was not found.
  final int eventsUnmatched;
  final int statsRecomputed;
  final int ratingsApplied;
  final int ratingConflicts;
  final int tagsUpdated;
  final int flagsUpdated;
  final int playlistsCreated;
  final int playlistsMerged;
  final int playlistItemsAdded;
  final int booksCreated;
  final int booksUpdated;
  final int booksSkipped;
  final int bookmarksAdded;
  final int settingsApplied;
  final bool queueRestored;
  final int embeddingsImported;
  final int audioRestored;

  int get total => match.total;
  int get matched => match.matches.length;
  List<CatalogTrack> get unmatched => match.unmatched;

  /// «Сопоставлено 4 812 из 4 830, 18 не найдено».
  String get summaryRu {
    final base = 'Сопоставлено ${groupThousands(matched)} из ${groupThousands(total)}';
    return unmatched.isEmpty ? base : '$base, ${groupThousands(unmatched.length)} не найдено';
  }
}

/// Imports an `.oxbak` into the database, merging with what is there (§11.2.2).
///
/// Merge rules: events by id ([mergeEvents]) with stats recomputed; ratings
/// as the union (see [RatingConflict]); playlists by name, missing items
/// appended; books by title+author, the newer `updatedAt` decides progress,
/// bookmarks are unioned; settings only where the target has no value (or
/// [ImportOptions.overwriteSettings]); queue only into an empty target;
/// embeddings only for tracks without one. All database changes happen in one
/// transaction.
class BackupImporter {
  BackupImporter(this.db, {this.paths = const PathNormalizer()});

  final OxwaldDatabase db;
  final PathNormalizer paths;

  Future<ImportReport> import(BackupReader reader, [ImportOptions options = const ImportOptions()]) async {
    final data = await reader.readData();
    var audioRestored = 0;
    if (options.audioRestorer case final restorer?) {
      audioRestored = (await reader.restoreAudio(restorer, tracks: data.tracks)).length;
      await options.afterAudioRestore?.call();
    }
    final targets = await loadAllTracks(db);
    final match = TrackMatcher(targets, paths: paths).match(data.tracks);
    final idMap = match.idMap;
    final targetById = {for (final t in targets) t.id: t};

    return db.transaction(() async {
      final tags = await _tracks(match, targetById, options);
      final r = await _ratings(data.ratings, idMap, options);
      final ev = await _events(data.events, idMap);
      final pl = await _playlists(data.playlists, idMap);
      final bk = await _books(data.books, idMap, targetById);
      await _deferBooks(bk.skipped, data.tracks);
      final queue = await _queue(data.queue, idMap, options);
      final settings = await _settings(data.settings, options);
      final emb = await _embeddings(data.embeddings, idMap);
      return ImportReport(
        match: match,
        eventsAdded: ev.added,
        eventsDuplicate: ev.duplicates,
        eventsUnmatched: ev.unmatched,
        statsRecomputed: ev.recomputed,
        ratingsApplied: r.applied,
        ratingConflicts: r.conflicts,
        tagsUpdated: tags.tags,
        flagsUpdated: tags.flags,
        playlistsCreated: pl.created,
        playlistsMerged: pl.merged,
        playlistItemsAdded: pl.items,
        booksCreated: bk.created,
        booksUpdated: bk.updated,
        booksSkipped: bk.skipped.length,
        bookmarksAdded: bk.bookmarks,
        settingsApplied: settings,
        queueRestored: queue,
        embeddingsImported: emb,
        audioRestored: audioRestored,
      );
    });
  }

  // ------------------------------------------------------------------ tracks

  Future<({int tags, int flags})> _tracks(MatchResult match, Map<int, Track> targetById, ImportOptions o) async {
    var tags = 0, flags = 0;
    final hide = <int>[];
    final manual = <TrackKind, List<int>>{};
    for (final m in match.matches) {
      final s = m.source;
      final t = m.target;
      if (o.applyTags) {
        final u = t.copyWith(
          title: s.title,
          artist: s.artist,
          albumArtist: s.albumArtist,
          album: s.album,
          genre: s.genre,
          year: s.year,
          trackNo: s.trackNo,
          discNo: s.discNo,
        );
        if (u != t) {
          await db.tracksDao.updateTrack(u);
          tags++;
        }
      }
      var flagged = false;
      if (s.hidden && !t.hidden) {
        hide.add(t.id);
        flagged = true;
      }
      if (s.kindManual && !t.kindManual) {
        manual.putIfAbsent(s.kind, () => []).add(t.id);
        flagged = true;
      }
      if (flagged) flags++;
    }
    if (hide.isNotEmpty) await db.tracksDao.setHidden(hide, true);
    for (final e in manual.entries) {
      await db.tracksDao.setKindManual(e.value, e.key);
    }
    return (tags: tags, flags: flags);
  }

  // ----------------------------------------------------------------- ratings

  Future<({int applied, int conflicts})> _ratings(Map<int, int> src, Map<int, int> idMap, ImportOptions o) async {
    if (src.isEmpty) return (applied: 0, conflicts: 0);
    final current = {for (final s in await db.statsDao.allStats()) s.trackId: s.rating};
    var applied = 0, conflicts = 0;
    for (final e in src.entries) {
      final tid = idMap[e.key];
      if (tid == null) continue;
      final incoming = Rating.fromValue(e.value);
      if (incoming == Rating.none) continue;
      final cur = current[tid] ?? Rating.none;
      if (cur == incoming) continue;
      if (cur != Rating.none) {
        conflicts++;
        if (o.ratingConflict == RatingConflict.keepExisting) continue;
      }
      await db.statsDao.setRating(tid, incoming);
      applied++;
    }
    return (applied: applied, conflicts: conflicts);
  }

  // ------------------------------------------------------------------ events

  Future<({int added, int duplicates, int unmatched, int recomputed})> _events(
    List<PlayEvent> src,
    Map<int, int> idMap,
  ) async {
    var unmatched = 0;
    final incoming = <PlayEvent>[];
    for (final e in src) {
      final tid = idMap[e.trackId];
      if (tid == null) {
        unmatched++;
        continue;
      }
      incoming.add(_withTrack(e, tid));
    }
    final existing = await db.playEventsDao.eventsBetween(0, 1 << 62);
    final merged = mergeEvents(existing, incoming);
    const chunk = 5000;
    for (var i = 0; i < merged.added.length; i += chunk) {
      final part = merged.added.skip(i).take(chunk);
      await db.batch((b) => b.insertAll(db.playEvents, [for (final e in part) e.toCompanion()]));
    }
    final affected = {for (final e in merged.added) e.trackId};
    for (final t in affected) {
      await db.playEventsDao.recomputeStats(t);
    }
    return (
      added: merged.added.length,
      duplicates: merged.duplicates,
      unmatched: unmatched,
      recomputed: affected.length,
    );
  }

  static PlayEvent _withTrack(PlayEvent e, int trackId) => PlayEvent(
    id: e.id,
    trackId: trackId,
    startedAt: e.startedAt,
    endedAt: e.endedAt,
    playedMs: e.playedMs,
    durationMs: e.durationMs,
    endReason: e.endReason,
    source: e.source,
    speed: e.speed,
    exitPositionMs: e.exitPositionMs,
    context: e.context,
  );

  // --------------------------------------------------------------- playlists

  Future<({int created, int merged, int items})> _playlists(List<BackupPlaylist> src, Map<int, int> idMap) async {
    final dao = db.playlistsDao;
    final byName = <String, PlaylistRow>{for (final p in await dao.all()) '${p.isAuto}\u0001${p.name}': p};
    var created = 0, merged = 0, items = 0;
    for (final p in src) {
      final ids = [for (final t in p.trackIds) ?idMap[t]];
      final existing = byName['${p.isAuto}\u0001${p.name}'];
      if (existing == null) {
        final id = await dao.create(p.name, isAuto: p.isAuto, rule: p.rule, cover: p.cover);
        if (ids.isNotEmpty) await dao.addTracks(id, ids);
        created++;
        items += ids.length;
      } else {
        merged++;
        if (p.isAuto) continue; // rule-driven: nothing to append
        final have = await dao.duplicates(existing.id, ids);
        final add = <int>[];
        for (final id in ids) {
          if (!have.contains(id)) {
            add.add(id);
            have.add(id);
          }
        }
        if (add.isNotEmpty) await dao.addTracks(existing.id, add);
        items += add.length;
      }
    }
    return (created: created, merged: merged, items: items);
  }

  // ------------------------------------------------------------------- books

  static String _bookKey(String title, String author) =>
      '${normalizeForSearch(title)}\u0001${normalizeForSearch(author)}';

  Future<({int created, int updated, List<BackupBook> skipped, int bookmarks})> _books(
    List<BackupBook> src,
    Map<int, int> idMap,
    Map<int, Track> targetById,
  ) async {
    final dao = db.booksDao;
    final existing = {for (final b in await dao.allBooks()) _bookKey(b.title, b.author): b};
    var created = 0, updated = 0, marks = 0;
    final skipped = <BackupBook>[];
    for (final b in src) {
      var target = existing[_bookKey(b.title, b.author)];
      final chapters = [
        for (final c in b.chapters)
          BookChapter(
            bookId: 0,
            idx: c.idx,
            title: c.title,
            trackId: c.trackId == null ? null : idMap[c.trackId],
            startMs: c.startMs,
            endMs: c.endMs,
          ),
      ];
      final complete = !b.chapters.any((c) => c.trackId != null && idMap[c.trackId] == null);
      if (target == null) {
        if (!complete || chapters.isEmpty) {
          skipped.add(b);
          continue;
        }
        final first = chapters.map((c) => c.trackId).whereType<int>().firstOrNull;
        final id = await dao.insertBook(
          Book(
            id: 0,
            title: b.title,
            author: b.author,
            folderId: first == null ? null : targetById[first]?.folderId,
            cover: b.cover,
            totalMs: b.totalMs,
            speed: b.speed,
            status: b.status,
            positionMs: b.positionMs,
            chapterIdx: b.chapterIdx,
            updatedAt: b.updatedAt,
          ),
        );
        await dao.setChapters(id, chapters);
        target = await dao.bookById(id);
        created++;
      } else {
        var changed = false;
        if (b.updatedAt > target.updatedAt) {
          await dao.updateBook(
            target.copyWith(
              positionMs: b.positionMs,
              chapterIdx: b.chapterIdx,
              status: b.status,
              speed: b.speed,
              updatedAt: b.updatedAt,
            ),
          );
          changed = true;
        }
        if (complete && chapters.isNotEmpty && (await dao.chapters(target.id)).isEmpty) {
          await dao.setChapters(target.id, chapters);
          changed = true;
        }
        if (changed) updated++;
      }
      final have = {for (final m in await dao.bookmarksOf(target!.id)) '${m.positionMs}\u0001${m.note}'};
      for (final m in b.bookmarks) {
        if (!have.add('${m.positionMs}\u0001${m.note}')) continue;
        await db
            .into(db.bookmarks)
            .insert(
              BookmarksCompanion.insert(
                bookId: target.id,
                positionMs: m.positionMs,
                note: Value(m.note),
                createdAt: m.createdAt,
              ),
            );
        marks++;
      }
    }
    return (created: created, updated: updated, skipped: skipped, bookmarks: marks);
  }

  /// Applies progress imported before the audiobook's files were indexed.
  /// Still-unmatched entries remain available for the next scan.
  Future<void> restorePendingBooks() => db.transaction(() async {
    final pending = await _pendingBooks();
    if (pending.isEmpty) return;
    final targets = await loadAllTracks(db);
    final matcher = TrackMatcher(targets, paths: paths);
    final targetById = {for (final track in targets) track.id: track};
    final remaining = <_PendingBookRestore>[];
    for (final entry in pending) {
      final match = matcher.match(entry.tracks);
      final report = await _books([entry.book], match.idMap, targetById);
      if (report.skipped.isNotEmpty) remaining.add(entry);
    }
    if (remaining.length != pending.length) await _savePendingBooks(remaining);
  });

  Future<List<_PendingBookRestore>> _pendingBooks() async {
    final encoded = await db.settingsDao.getString(pendingBookRestoresKey);
    if (encoded == null) return [];
    return [
      for (final entry in jsonDecode(encoded) as List<Object?>)
        _PendingBookRestore.fromJson((entry! as Map).cast<String, Object?>()),
    ];
  }

  Future<void> _savePendingBooks(List<_PendingBookRestore> pending) => pending.isEmpty
      ? db.settingsDao.remove(pendingBookRestoresKey)
      : db.settingsDao.setString(pendingBookRestoresKey, jsonEncode([for (final entry in pending) entry.toJson()]));

  Future<void> _deferBooks(List<BackupBook> books, List<CatalogTrack> tracks) async {
    if (books.isEmpty) return;
    final pending = await _pendingBooks();
    final seen = {for (final entry in pending) jsonEncode(entry.toJson())};
    final sourceById = {for (final track in tracks) track.id: track};
    for (final book in books) {
      final ids = {for (final chapter in book.chapters) ?chapter.trackId};
      final entry = _PendingBookRestore(book, [for (final id in ids) ?sourceById[id]]);
      if (seen.add(jsonEncode(entry.toJson()))) pending.add(entry);
    }
    await _savePendingBooks(pending);
  }

  // ------------------------------------------------------------------- queue

  Future<bool> _queue(BackupQueue? q, Map<int, int> idMap, ImportOptions o) async {
    if (q == null) return false;
    if (!o.replaceQueue && await db.queueStateDao.load() != null) return false;
    final mapped = remapQueue(q, idMap);
    if (mapped == null) return false;
    await db.queueStateDao.save(
      SavedQueue(
        itemsJson: mapped.itemsJson,
        shuffleItemsJson: mapped.shuffleItemsJson,
        currentIdx: mapped.currentIdx,
        seedsJson: mapped.seedsJson,
        seenUntil: mapped.seenUntil,
        modesJson: mapped.modesJson,
        positionMs: mapped.positionMs,
      ),
    );
    return true;
  }

  // ---------------------------------------------------------------- settings

  Future<int> _settings(BackupSettings s, ImportOptions o) async {
    var n = 0;
    Future<void> apply(Map<String, String> m) async {
      for (final e in m.entries) {
        if (isInternalDeviceSetting(e.key)) continue;
        if (!o.overwriteSettings && await db.settingsDao.getString(e.key) != null) continue;
        await db.settingsDao.setString(e.key, e.value);
        n++;
      }
    }

    await apply(s.values);
    if (o.applyDeviceHints) await apply(s.deviceHints);
    return n;
  }

  // -------------------------------------------------------------- embeddings

  Future<int> _embeddings(List<BackupEmbedding> src, Map<int, int> idMap) async {
    if (src.isEmpty) return 0;
    final have = {
      for (final r in await db.customSelect('SELECT track_id FROM embedding').get()) r.read<int>('track_id'),
    };
    var n = 0;
    for (final e in src) {
      final tid = idMap[e.trackId];
      if (tid == null || have.contains(tid)) continue;
      have.add(tid);
      await db.embeddingsDao.put(
        EmbeddingRow(
          trackId: tid,
          backbone: e.backbone,
          mood: e.mood,
          style: e.style,
          valence: e.valence,
          arousal: e.arousal,
          modelVer: e.modelVer,
          analyzedAt: e.analyzedAt,
        ),
      );
      n++;
    }
    return n;
  }
}

/// Rewrites track ids of a saved queue to target ids; items whose track was
/// not matched are dropped and the current index follows. Null when nothing
/// is left.
BackupQueue? remapQueue(BackupQueue q, Map<int, int> idMap) {
  List<Map<String, Object?>> items(String json) => [
    for (final e in jsonDecode(json) as List<Object?>) (e! as Map).cast<String, Object?>(),
  ];
  Map<String, Object?>? remap(Map<String, Object?> i) {
    final t = idMap[i['track_id']];
    return t == null ? null : {...i, 'track_id': t};
  }

  final orig = items(q.itemsJson);
  final shuffled = q.shuffleItemsJson == null ? null : items(q.shuffleItemsJson!);
  final active = shuffled ?? orig;
  final keptActive = [for (final i in active) ?remap(i)];
  if (keptActive.isEmpty) return null;
  final uids = {for (final i in keptActive) i['uid']};
  final keptOrig = [
    for (final i in orig)
      if (uids.contains(i['uid'])) ?remap(i),
  ];
  final cur = q.currentIdx;
  var before = 0;
  for (var i = 0; i < cur && i < active.length; i++) {
    if (idMap.containsKey(active[i]['track_id'])) before++;
  }
  final curKept = cur >= 0 && cur < active.length && idMap.containsKey(active[cur]['track_id']);
  final newIdx = before >= keptActive.length ? keptActive.length - 1 : before;
  final seeds = q.seedsJson == null
      ? null
      : jsonEncode([for (final s in jsonDecode(q.seedsJson!) as List<Object?>) ?idMap[s]]);
  return BackupQueue(
    itemsJson: jsonEncode(keptOrig),
    shuffleItemsJson: shuffled == null ? null : jsonEncode(keptActive),
    currentIdx: newIdx,
    seedsJson: seeds,
    seenUntil: q.seenUntil == null ? null : (q.seenUntil! < keptActive.length ? q.seenUntil : -1),
    modesJson: q.modesJson,
    positionMs: curKept ? q.positionMs : 0,
  );
}
