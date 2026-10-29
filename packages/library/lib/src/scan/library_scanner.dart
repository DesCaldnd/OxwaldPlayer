/// Library scanner (§3.1): MediaStore + walked roots → tracks in the store.
library;

import 'dart:async';

import 'package:crypto/crypto.dart';
import 'package:oxwald_core/oxwald_core.dart';

import 'audio_formats.dart';
import 'scan_models.dart';
import 'scan_paths.dart';
import 'scan_ports.dart';

/// `coverRef` value meaning "the picture embedded in the track's own file".
const embeddedCoverRef = 'embedded';

/// Bytes hashed for rename/move detection (§3.1.3).
const headHashBytes = 64 * 1024;

/// Hex SHA-1 of [bytes] (the first [headHashBytes] of a file).
String headHashOf(List<int> bytes) => sha1.convert(bytes).toString();

class _Candidate {
  _Candidate(this.path);

  final String path;
  MediaStoreEntry? media;
  bool walked = false;

  /// Folder mtime unchanged in incremental mode: a known file here is assumed
  /// unchanged without a stat.
  bool trusted = false;
}

class _Work {
  _Work(this.path, this.size, this.mtimeMs, this.media, this.known, {this.sameKey = false});

  final String path;
  final int size;
  final int mtimeMs;
  final MediaStoreEntry? media;
  final Track? known;

  /// [known] has the file's current key: only the tags are re-read, the head hash is reused.
  final bool sameKey;
}

/// Runs scans. One scan at a time; [ScanScheduler] serializes triggers.
class LibraryScanner {
  LibraryScanner({
    required this.store,
    required this.fileSystem,
    required this.tagReader,
    this.mediaStore,
    Clock? clock,
  }) : clock = clock ?? const SystemClock();

  final ScanStorePort store;
  final FileSystemPort fileSystem;
  final TagReaderPort tagReader;
  final MediaStorePort? mediaStore;
  final Clock clock;

  final _progress = StreamController<ScanProgress>.broadcast();
  bool _scanning = false;

  /// Phase/counter updates for the library screen progress bar.
  Stream<ScanProgress> get progress => _progress.stream;

  bool get isScanning => _scanning;

  /// Scans with [config]. Throws [StateError] when a scan is already running.
  Future<ScanResult> scan(ScanConfig config, {ScanMode mode = ScanMode.incremental}) async {
    if (_scanning) throw StateError('A scan is already running');
    _scanning = true;
    try {
      return await _Scan(this, config, mode).run();
    } finally {
      _scanning = false;
    }
  }

  void _emit(ScanProgress p) {
    if (!_progress.isClosed) _progress.add(p);
  }

  Future<void> dispose() => _progress.close();
}

/// State of a single scan run.
class _Scan {
  _Scan(this.s, this.config, this.mode) : startMs = s.clock.nowMs();

  final LibraryScanner s;
  final ScanConfig config;
  final ScanMode mode;
  final int startMs;

  late final List<String> blacklist = [for (final b in config.blacklist) _norm(b)];
  final known = <String, Track>{};
  var folderMtimes = <String, int>{};
  final candidates = <String, _Candidate>{};
  final walkedDirs = <String, int>{};
  final listings = <String, List<String>>{};
  final unavailableRoots = <String>[];
  var mediaStoreOk = true;

  final seen = <String>{};
  final removeIds = <int>{};
  final claimed = <int>{};
  final work = <_Work>[];
  final buffer = <ScannedTrack>[];
  final errors = <ScanError>[];
  final playlists = <String>[];
  var folderIds = <String, int>{};

  var added = 0, updated = 0, moved = 0, unchanged = 0, excluded = 0, tooShort = 0;

  String _norm(String p) => config.normalizer.normalize(p);
  bool _excluded(String path) => blacklist.any((b) => isSameOrUnder(path, b));
  bool _tooShort(int durationMs) => durationMs > 0 && durationMs < config.minDurationMs;

  Future<ScanResult> run() async {
    for (final t in await s.store.loadTracks()) {
      known[_norm(t.path)] = t;
    }
    folderMtimes = {for (final e in (await s.store.loadFolderMtimes()).entries) _norm(e.key): e.value};

    s._emit(const ScanProgress(ScanPhase.enumerating, 0, 0));
    await _listMediaStore();
    await _walkRoots();
    await _classify();
    await _process();
    await _finish();

    final result = ScanResult(
      mode: mode,
      added: added,
      updated: updated,
      moved: moved,
      removed: removeIds.length,
      unchanged: unchanged,
      skippedExcluded: excluded,
      skippedTooShort: tooShort,
      errors: List.unmodifiable(errors),
      playlistPaths: List.unmodifiable(playlists..sort()),
      elapsed: Duration(milliseconds: s.clock.nowMs() - startMs),
    );
    s._emit(ScanProgress(ScanPhase.done, work.length, work.length));
    return result;
  }

  // ---------------------------------------------------------------- enumerate

  Future<void> _listMediaStore() async {
    final ms = s.mediaStore;
    if (ms == null || !config.useMediaStore) {
      mediaStoreOk = false;
      return;
    }
    try {
      for (final e in await ms.listAudio()) {
        final path = _norm(e.path);
        if (AudioFormats.categorize(path) != FileCategory.audio) continue;
        candidates.putIfAbsent(path, () => _Candidate(path)).media = e;
      }
    } catch (e) {
      mediaStoreOk = false;
      errors.add(ScanError('mediastore:', '$e'));
    }
    s._emit(ScanProgress(ScanPhase.enumerating, candidates.length, 0));
  }

  Future<void> _walkRoots() async {
    final roots = {for (final r in config.roots) _norm(r)};
    for (final root in roots) {
      if (_excluded(root)) continue;
      final queue = [root];
      while (queue.isNotEmpty) {
        final dir = queue.removeLast();
        if (walkedDirs.containsKey(dir)) continue;
        final isRoot = roots.contains(dir);
        final FsStat? st;
        final List<FsChild> children;
        try {
          st = await s.fileSystem.stat(dir);
          children = st == null || !st.isDirectory ? const [] : await s.fileSystem.listDir(dir);
        } catch (e) {
          errors.add(ScanError(dir, '$e'));
          if (isRoot) unavailableRoots.add(dir);
          continue;
        }
        if (st == null || !st.isDirectory) {
          if (isRoot) unavailableRoots.add(dir);
          continue;
        }
        if (config.respectNoMedia && !isRoot && children.any((c) => !c.isDirectory && c.name == '.nomedia')) {
          continue;
        }
        walkedDirs[dir] = st.mtimeMs;
        listings[dir] = [for (final c in children) c.name];
        final trusted = mode == ScanMode.incremental && folderMtimes[dir] == st.mtimeMs;
        final subdirs = <String>[];
        for (final c in children) {
          final path = dir == '/' ? '/${c.name}' : '$dir/${c.name}';
          if (c.isDirectory) {
            if (!_excluded(path)) subdirs.add(path);
            continue;
          }
          switch (AudioFormats.categorize(path)) {
            case FileCategory.playlist:
              if (!_excluded(path)) playlists.add(path);
            case FileCategory.audio:
              final cand = candidates.putIfAbsent(path, () => _Candidate(path));
              cand.walked = true;
              cand.trusted = trusted;
            case FileCategory.other:
              break;
          }
        }
        // Depth-first in name order.
        subdirs.sort();
        queue.addAll(subdirs.reversed);
        s._emit(ScanProgress(ScanPhase.enumerating, candidates.length, 0, dir));
      }
    }
  }

  // ---------------------------------------------------------------- classify

  Future<void> _classify() async {
    final paths = candidates.keys.toList()..sort();
    for (final path in paths) {
      final c = candidates[path]!;
      final k = known[path];
      if (_excluded(path)) {
        excluded++;
        if (k != null) removeIds.add(k.id);
        continue;
      }
      seen.add(path);
      final media = c.media;
      if (media != null && _tooShort(media.durationMs)) {
        tooShort++;
        if (k != null) removeIds.add(k.id);
        continue;
      }
      if (k != null && _tooShort(k.durationMs)) {
        tooShort++;
        removeIds.add(k.id);
        continue;
      }
      if (k != null && c.trusted && media == null) {
        unchanged++;
        continue;
      }
      int size, mtime;
      if (media != null) {
        size = media.size;
        mtime = media.mtimeMs;
      } else {
        final FsStat? st;
        try {
          st = await s.fileSystem.stat(path);
        } catch (e) {
          errors.add(ScanError(path, '$e'));
          continue;
        }
        if (st == null) {
          seen.remove(path);
          continue;
        }
        size = st.size;
        mtime = st.mtimeMs;
      }
      if (k != null && k.size == size && k.mtime ~/ 1000 == mtime ~/ 1000) {
        if (mode == ScanMode.reread) {
          work.add(_Work(path, size, mtime, media, k, sameKey: true));
          continue;
        }
        unchanged++;
        await _refreshCover(k, path);
        continue;
      }
      work.add(_Work(path, size, mtime, media, k));
    }
  }

  /// An unchanged track in a walked folder whose content changed may have
  /// gained or lost an external cover file.
  Future<void> _refreshCover(Track k, String path) async {
    final dir = parentDir(path);
    final mtime = walkedDirs[dir];
    if (mtime == null || folderMtimes[dir] == mtime || k.coverRef == embeddedCoverRef) return;
    final cover = _coverIn(dir, listings[dir]!);
    if (cover == k.coverRef) return;
    updated++;
    buffer.add(ScannedTrack(_copy(k, coverRef: cover), ScanChange.updated));
  }

  // ---------------------------------------------------------------- process

  Future<void> _process() async {
    if (work.isEmpty) return;
    folderIds = await s.store.ensureFolders({for (final w in work) parentDir(w.path): null});
    final total = work.length;
    var done = 0;
    s._emit(ScanProgress(ScanPhase.processing, 0, total));
    for (var i = 0; i < work.length; i += config.concurrency) {
      final chunk = work.sublist(i, (i + config.concurrency).clamp(0, work.length));
      final results = await Future.wait(chunk.map(_processOne));
      for (var j = 0; j < chunk.length; j++) {
        final r = results[j];
        if (r != null) buffer.add(r);
        s._emit(ScanProgress(ScanPhase.processing, ++done, total, chunk[j].path));
      }
      await _flush(force: false);
    }
  }

  Future<ScannedTrack?> _processOne(_Work w) async {
    final path = w.path;
    try {
      final tags = await s.tagReader.read(path);
      final duration = tags.durationMs > 0 ? tags.durationMs : (w.media?.durationMs ?? 0);
      if (_tooShort(duration)) {
        tooShort++;
        if (w.known != null) removeIds.add(w.known!.id);
        return null;
      }
      final hash = w.sameKey ? (w.known!.headHash ?? '') : headHashOf(await s.fileSystem.readHead(path, headHashBytes));
      final dir = parentDir(path);
      final cover = tags.hasEmbeddedCover ? embeddedCoverRef : await _externalCover(dir);
      var base = w.known;
      var change = ScanChange.updated;
      if (base == null) {
        base = await _findMove(path, hash, duration);
        change = base == null ? ScanChange.added : ScanChange.moved;
      }
      final media = w.media;
      String pick(String tag, String? fallback) => tag.isNotEmpty ? tag : (fallback ?? '');
      final title = pick(tags.title, media?.title);
      final track = Track(
        id: base?.id ?? 0,
        path: path,
        size: w.size,
        mtime: w.mtimeMs,
        headHash: hash,
        durationMs: duration,
        title: title.isNotEmpty ? title : stem(path),
        artist: pick(tags.artist, media?.artist),
        albumArtist: tags.albumArtist,
        album: pick(tags.album, media?.album),
        year: tags.year,
        genre: tags.genre,
        trackNo: tags.trackNo,
        discNo: tags.discNo,
        format: tags.codec ?? extensionOf(path),
        bitrate: tags.bitrate,
        sampleRate: tags.sampleRate,
        coverRef: cover,
        folderId: folderIds[dir],
        kind: base?.kind ?? TrackKind.music,
        kindManual: base?.kindManual ?? false,
        hidden: base?.hidden ?? false,
        drmProtected: tags.drmProtected || AudioFormats.isDrmProtected(path),
        rgTrackGain: tags.rgTrackGain,
        rgAlbumGain: tags.rgAlbumGain,
        rgTrackPeak: tags.rgTrackPeak,
        rgAlbumPeak: tags.rgAlbumPeak,
        addedAt: base?.addedAt ?? s.clock.nowMs(),
      );
      switch (change) {
        case ScanChange.added:
          added++;
        case ScanChange.updated:
          updated++;
        case ScanChange.moved:
          moved++;
      }
      return ScannedTrack(track, change, chapters: tags.chapters);
    } catch (e) {
      errors.add(ScanError(path, '$e'));
      return null;
    }
  }

  /// A new file whose head hash and duration match a track whose old path is
  /// gone is that track, renamed or moved (§3.1.3). A missing track found again
  /// at its own path (SD card re-inserted) is restored the same way.
  Future<Track?> _findMove(String path, String hash, int durationMs) async {
    final found = await s.store.findByHeadHash(hash, durationMs, toleranceMs: config.moveToleranceMs);
    found.sort((a, b) => a.id.compareTo(b.id));
    for (final t in found) {
      if ((t.durationMs - durationMs).abs() > config.moveToleranceMs || claimed.contains(t.id)) continue;
      final old = _norm(t.path);
      if (old != path) {
        if (seen.contains(old) || await s.fileSystem.exists(old)) continue;
        if (claimed.contains(t.id)) continue;
      }
      claimed.add(t.id);
      return t;
    }
    return null;
  }

  Future<String?> _externalCover(String dir) async {
    var names = listings[dir];
    if (names == null) {
      try {
        names = [for (final c in await s.fileSystem.listDir(dir)) c.name];
      } catch (_) {
        names = const [];
      }
      listings[dir] = names;
    }
    return _coverIn(dir, names);
  }

  String? _coverIn(String dir, List<String> names) {
    final name = AudioFormats.pickCover(names);
    return name == null ? null : (dir == '/' ? '/$name' : '$dir/$name');
  }

  Future<void> _flush({required bool force}) async {
    while (buffer.length >= config.batchSize || (force && buffer.isNotEmpty)) {
      final n = buffer.length < config.batchSize ? buffer.length : config.batchSize;
      final batch = buffer.sublist(0, n);
      buffer.removeRange(0, n);
      await s.store.upsertTracks(batch);
    }
  }

  // ---------------------------------------------------------------- finish

  Future<void> _finish() async {
    s._emit(ScanProgress(ScanPhase.finishing, work.length, work.length));
    await _flush(force: true);
    for (final MapEntry(key: path, value: t) in known.entries) {
      if (seen.contains(path) || claimed.contains(t.id)) continue;
      if (unavailableRoots.any((r) => isSameOrUnder(path, r))) continue;
      final underWalked = config.roots.any((r) => isSameOrUnder(path, _norm(r)));
      if (!underWalked && !mediaStoreOk) continue;
      removeIds.add(t.id);
    }
    removeIds.removeAll(claimed);
    final ids = removeIds.toList()..sort();
    for (var i = 0; i < ids.length; i += config.batchSize) {
      await s.store.markMissing(ids.sublist(i, (i + config.batchSize).clamp(0, ids.length)));
    }
    if (walkedDirs.isNotEmpty) await s.store.ensureFolders(walkedDirs);
  }
}

Track _copy(Track t, {required String? coverRef}) => Track(
  id: t.id,
  path: t.path,
  size: t.size,
  mtime: t.mtime,
  headHash: t.headHash,
  durationMs: t.durationMs,
  title: t.title,
  artist: t.artist,
  albumArtist: t.albumArtist,
  album: t.album,
  year: t.year,
  genre: t.genre,
  trackNo: t.trackNo,
  discNo: t.discNo,
  format: t.format,
  bitrate: t.bitrate,
  sampleRate: t.sampleRate,
  coverRef: coverRef,
  folderId: t.folderId,
  kind: t.kind,
  kindManual: t.kindManual,
  hidden: t.hidden,
  drmProtected: t.drmProtected,
  rgTrackGain: t.rgTrackGain,
  rgAlbumGain: t.rgAlbumGain,
  rgTrackPeak: t.rgTrackPeak,
  rgAlbumPeak: t.rgAlbumPeak,
  addedAt: t.addedAt,
);
