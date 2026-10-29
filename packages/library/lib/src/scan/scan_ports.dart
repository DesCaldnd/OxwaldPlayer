/// Platform ports used by the scanner (§3.1). Implemented by `platform`/`data`;
/// in-memory fakes live in the tests.
library;

import 'dart:typed_data';

import 'package:oxwald_core/oxwald_core.dart';

import '../books/book_inputs.dart';

/// One audio row of Android MediaStore (`MediaStore.Audio.Media`).
class MediaStoreEntry {
  const MediaStoreEntry({
    required this.path,
    required this.size,
    required this.mtimeMs,
    this.durationMs = 0,
    this.title,
    this.artist,
    this.album,
    this.mimeType,
  });

  /// Absolute path (`_data` / RELATIVE_PATH + DISPLAY_NAME resolved by the plugin).
  final String path;
  final int size;

  /// DATE_MODIFIED, converted to ms (MediaStore stores seconds).
  final int mtimeMs;

  /// 0 when unknown.
  final int durationMs;
  final String? title;
  final String? artist;
  final String? album;
  final String? mimeType;
}

/// Read access to MediaStore.
abstract interface class MediaStorePort {
  /// All audio entries currently indexed.
  Future<List<MediaStoreEntry>> listAudio();

  /// Emits whenever the audio collection changes (ContentObserver). Events
  /// arrive in bursts; consumers debounce.
  Stream<void> get changes;
}

/// Result of a `stat`.
class FsStat {
  const FsStat({required this.size, required this.mtimeMs, this.isDirectory = false});

  final int size;
  final int mtimeMs;
  final bool isDirectory;
}

/// One child of a directory listing (no stat: that is a separate, more
/// expensive call the scanner makes only when needed).
class FsChild {
  const FsChild(this.name, {this.isDirectory = false});

  final String name;
  final bool isDirectory;
}

/// File-system access for user-selected roots (SD card, Download, Telegram…).
abstract interface class FileSystemPort {
  /// Immediate children of [dir], hidden ones (`.nomedia`) included.
  /// Recursion is done by the scanner so it can prune excluded folders.
  Future<List<FsChild>> listDir(String dir);

  /// Null when [path] does not exist.
  Future<FsStat?> stat(String path);

  /// Up to [maxBytes] first bytes of the file.
  Future<Uint8List> readHead(String path, int maxBytes);

  Future<bool> exists(String path);
}

/// Full tags of one file.
class TagData {
  const TagData({
    this.title = '',
    this.artist = '',
    this.albumArtist = '',
    this.album = '',
    this.year,
    this.genre = '',
    this.trackNo,
    this.discNo,
    this.durationMs = 0,
    this.bitrate,
    this.sampleRate,
    this.codec,
    this.hasEmbeddedCover = false,
    this.chapters = const [],
    this.drmProtected = false,
    this.rgTrackGain,
    this.rgAlbumGain,
    this.rgTrackPeak,
    this.rgAlbumPeak,
  });

  final String title;
  final String artist;
  final String albumArtist;
  final String album;
  final int? year;
  final String genre;
  final int? trackNo;
  final int? discNo;

  /// 0 when unknown.
  final int durationMs;
  final int? bitrate;
  final int? sampleRate;

  /// Codec name, e.g. `alac`, `aac`, `flac` (lower case). Null when unknown.
  final String? codec;
  final bool hasEmbeddedCover;
  final List<EmbeddedChapter> chapters;
  final bool drmProtected;

  /// ReplayGain (dB relative to −18 LUFS / linear peak); null when untagged.
  final double? rgTrackGain;
  final double? rgAlbumGain;
  final double? rgTrackPeak;
  final double? rgAlbumPeak;
}

/// Reads tags (TagLib/FFmpeg on device). Throws on unreadable files.
abstract interface class TagReaderPort {
  Future<TagData> read(String path);
}

/// Why a track is written.
enum ScanChange { added, updated, moved }

/// A track to insert or update, plus data that does not fit in [Track].
class ScannedTrack {
  const ScannedTrack(this.track, this.change, {this.chapters = const []});

  /// `id == 0` for [ScanChange.added] (the store assigns one); otherwise the
  /// existing id, which must be kept so statistics survive.
  final Track track;
  final ScanChange change;
  final List<EmbeddedChapter> chapters;
}

/// What the scanner needs from the database.
abstract interface class ScanStorePort {
  /// All present (not missing) tracks.
  Future<List<Track>> loadTracks();

  /// Folder path → last seen folder mtime (ms) for folders scanned before.
  Future<Map<String, int>> loadFolderMtimes();

  /// Tracks (present or previously marked missing) with this head hash and a
  /// duration within [toleranceMs] of [durationMs].
  Future<List<Track>> findByHeadHash(String headHash, int durationMs, {int toleranceMs = 1000});

  /// Creates folders that do not exist and returns path → folder id. A non-null
  /// mtime is stored; null leaves the stored mtime as is.
  Future<Map<String, int>> ensureFolders(Map<String, int?> mtimeByPath);

  /// Inserts/updates a batch in one transaction.
  Future<void> upsertTracks(List<ScannedTrack> batch);

  /// The files are gone (or now excluded). The store decides whether to
  /// soft-delete (keep statistics for a later move match) or delete.
  Future<void> markMissing(List<int> trackIds);
}
