/// Scanner configuration, progress and result types (§3.1).
library;

import 'scan_paths.dart';

/// User-controlled scan settings.
class ScanConfig {
  const ScanConfig({
    this.roots = const [],
    this.blacklist = const [],
    this.minDurationMs = 30 * 1000,
    this.useMediaStore = true,
    this.respectNoMedia = true,
    this.batchSize = 500,
    this.moveToleranceMs = 1000,
    this.concurrency = 4,
    this.normalizer = const PathNormalizer(),
  }) : assert(batchSize > 0),
       assert(concurrency > 0);

  /// Folders walked directly in addition to MediaStore.
  final List<String> roots;

  /// Excluded folders (prefix match on whole path segments).
  final List<String> blacklist;

  /// Files shorter than this are dropped (ringtones, voice notes). Files of
  /// unknown duration (0) are kept.
  final int minDurationMs;
  final bool useMediaStore;

  /// Skip walked folders containing `.nomedia` (and their subfolders), except
  /// folders the user selected as a root explicitly.
  final bool respectNoMedia;

  /// Tracks per [ScanStorePort.upsertTracks] call.
  final int batchSize;

  /// Duration tolerance for rename/move matching.
  final int moveToleranceMs;

  /// Files whose tags are read in parallel.
  final int concurrency;
  final PathNormalizer normalizer;
}

/// What a scan does.
enum ScanMode {
  /// Trusts unchanged folder mtimes: known files in such folders are not
  /// stat-ed. MediaStore entries are always compared by key (free).
  incremental,

  /// Stats every file; ignores folder mtimes.
  full,

  /// Like [full], and also re-reads the tags (cover, ReplayGain, codec, ...) of files whose key (path, size,
  /// mtime) is unchanged, keeping their id, kind and stored head hash. Used after [kTagSchemaVersion] bumps.
  reread,
}

/// Version of what the scanner extracts from a file's tags. Bump it when new `Track` fields are read, so
/// the app re-reads tags of already scanned files once ([ScanMode.reread]).
const kTagSchemaVersion = 2;

/// Why a scan ran.
enum ScanTrigger { launch, manual, mediaStoreChange }

enum ScanPhase {
  /// Listing MediaStore and walking roots; `total` is 0 (unknown).
  enumerating,

  /// Reading tags/hashes of new and changed files.
  processing,

  /// Writing removals and folder state.
  finishing,
  done,
}

class ScanProgress {
  const ScanProgress(this.phase, this.processed, this.total, [this.currentPath]);

  final ScanPhase phase;
  final int processed;
  final int total;
  final String? currentPath;

  /// 0..1, or null when the total is unknown.
  double? get fraction => total == 0 ? null : processed / total;

  @override
  bool operator ==(Object other) =>
      other is ScanProgress &&
      other.phase == phase &&
      other.processed == processed &&
      other.total == total &&
      other.currentPath == currentPath;

  @override
  int get hashCode => Object.hash(phase, processed, total, currentPath);

  @override
  String toString() => 'ScanProgress(${phase.name} $processed/$total ${currentPath ?? ''})';
}

/// A file that could not be processed. The scan continues past it.
class ScanError {
  const ScanError(this.path, this.message);

  final String path;
  final String message;

  @override
  String toString() => 'ScanError($path: $message)';
}

/// Summary of one scan.
class ScanResult {
  const ScanResult({
    required this.mode,
    this.added = 0,
    this.updated = 0,
    this.moved = 0,
    this.removed = 0,
    this.unchanged = 0,
    this.skippedExcluded = 0,
    this.skippedTooShort = 0,
    this.errors = const [],
    this.playlistPaths = const [],
    this.elapsed = Duration.zero,
  });

  final ScanMode mode;
  final int added;
  final int updated;

  /// Renamed/moved files matched to an existing track (id kept).
  final int moved;
  final int removed;
  final int unchanged;

  /// In a blacklisted folder (or under `.nomedia`).
  final int skippedExcluded;
  final int skippedTooShort;
  final List<ScanError> errors;

  /// `.m3u`/`.m3u8` files found while walking, for import.
  final List<String> playlistPaths;
  final Duration elapsed;

  int get skipped => skippedExcluded + skippedTooShort;

  @override
  String toString() =>
      'ScanResult(${mode.name}: +$added ~$updated >$moved -$removed =$unchanged '
      'skip $skippedExcluded/$skippedTooShort err ${errors.length})';
}
