import 'dart:async';

import 'package:flutter/services.dart';
import 'package:oxwald_library/oxwald_library.dart';

/// Which native reader produced a file's tags.
enum TagSource {
  /// JAudioTagger (MP3, FLAC, Ogg Vorbis, MP4/M4A/M4B, WMA, WAV, AIFF, DSF/DFF).
  jaudiotagger,

  /// Android MediaMetadataRetriever (APE, WavPack, Opus, TTA, MPC, AC3, DTS… or files JAudioTagger rejects).
  retriever,

  /// Nothing could parse the file: title (and track number) derived from the file name.
  path,
}

/// Everything the native reader returns for one file: [TagData] plus lyrics and provenance.
class NativeTags {
  const NativeTags({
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
    this.lyrics,
    this.lyricsSynced = false,
    this.rgTrackGain,
    this.rgAlbumGain,
    this.rgTrackPeak,
    this.rgAlbumPeak,
    this.source = TagSource.path,
  });

  /// Parses the native wire map (see `TrackTags.toWire` in the plugin). Missing/malformed fields get defaults.
  factory NativeTags.fromMap(Map<Object?, Object?> m) {
    final chapters = m['chapters'];
    return NativeTags(
      title: _str(m['title']),
      artist: _str(m['artist']),
      albumArtist: _str(m['albumArtist']),
      album: _str(m['album']),
      year: _intOrNull(m['year']),
      genre: _str(m['genre']),
      trackNo: _intOrNull(m['trackNo']),
      discNo: _intOrNull(m['discNo']),
      durationMs: _intOrNull(m['durationMs']) ?? 0,
      bitrate: _intOrNull(m['bitrate']),
      sampleRate: _intOrNull(m['sampleRate']),
      codec: m['codec'] is String && (m['codec'] as String).isNotEmpty ? m['codec'] as String : null,
      hasEmbeddedCover: m['hasEmbeddedCover'] == true,
      chapters: chapters is List ? chapters.map(_chapter).whereType<EmbeddedChapter>().toList() : const [],
      drmProtected: m['drmProtected'] == true,
      lyrics: m['lyrics'] is String && (m['lyrics'] as String).isNotEmpty ? m['lyrics'] as String : null,
      lyricsSynced: m['lyricsSynced'] == true,
      rgTrackGain: _doubleOrNull(m['rgTrackGain']),
      rgAlbumGain: _doubleOrNull(m['rgAlbumGain']),
      rgTrackPeak: _doubleOrNull(m['rgTrackPeak']),
      rgAlbumPeak: _doubleOrNull(m['rgAlbumPeak']),
      source: TagSource.values.where((s) => s.name == m['source']).firstOrNull ?? TagSource.path,
    );
  }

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

  /// kbit/s.
  final int? bitrate;
  final int? sampleRate;

  /// Lower case (`mp3`, `aac`, `alac`, `flac`, `vorbis`, `opus`, `ape`, `wavpack`, `dsd`, `pcm`, …).
  final String? codec;
  final bool hasEmbeddedCover;

  /// MP4/M4B chapters (QuickTime chapter track, else Nero `chpl`).
  final List<EmbeddedChapter> chapters;
  final bool drmProtected;

  /// Lyrics text; LRC (`[mm:ss.xx]line`) when [lyricsSynced].
  final String? lyrics;
  final bool lyricsSynced;

  /// ReplayGain in dB relative to the −18 LUFS reference (Opus R128 already converted) / linear peak.
  final double? rgTrackGain;
  final double? rgAlbumGain;
  final double? rgTrackPeak;
  final double? rgAlbumPeak;
  final TagSource source;

  TagData toTagData() => TagData(
    title: title,
    artist: artist,
    albumArtist: albumArtist,
    album: album,
    year: year,
    genre: genre,
    trackNo: trackNo,
    discNo: discNo,
    durationMs: durationMs,
    bitrate: bitrate,
    sampleRate: sampleRate,
    codec: codec,
    hasEmbeddedCover: hasEmbeddedCover,
    chapters: chapters,
    drmProtected: drmProtected,
    rgTrackGain: rgTrackGain,
    rgAlbumGain: rgAlbumGain,
    rgTrackPeak: rgTrackPeak,
    rgAlbumPeak: rgAlbumPeak,
  );
}

/// Outcome for one path of [TagReaderPlatform.readBatch]: [tags] or [error].
class TagReadResult {
  const TagReadResult.success(this.path, NativeTags this.tags) : error = null;

  const TagReadResult.failure(this.path, String this.error) : tags = null;

  factory TagReadResult.fromMap(Object? raw, String fallbackPath) {
    if (raw is! Map) return TagReadResult.failure(fallbackPath, 'malformed result');
    final path = raw['path'] is String ? raw['path'] as String : fallbackPath;
    final tags = raw['tags'];
    if (tags is Map) return TagReadResult.success(path, NativeTags.fromMap(tags));
    final error = raw['error'];
    return TagReadResult.failure(path, error is String ? error : 'unknown error');
  }

  final String path;
  final NativeTags? tags;
  final String? error;

  bool get ok => tags != null;
}

/// The file could not be read at all (missing, unreadable). Unparseable files still yield path-derived tags.
class TagReadException implements Exception {
  const TagReadException(this.path, this.message);

  final String path;
  final String message;

  @override
  String toString() => 'TagReadException($path: $message)';
}

/// [TagReaderPort] backed by the `oxwald/tags` channel. Reads run on a native background pool.
///
/// [read] calls made in the same event-loop turn (the scanner reads `concurrency` files at once) are coalesced into
/// one `readTags` round-trip of up to [maxBatch] paths. [readBatch] is the explicit batch API.
class TagReaderPlatform implements TagReaderPort {
  TagReaderPlatform({MethodChannel? channel, this.maxBatch = 64})
    : assert(maxBatch > 0),
      _channel = channel ?? const MethodChannel(channelName);

  static const channelName = 'oxwald/tags';

  final int maxBatch;
  final MethodChannel _channel;
  final List<(String, Completer<NativeTags>)> _pending = [];
  bool _flushScheduled = false;

  @override
  Future<TagData> read(String path) async => (await readFull(path)).toTagData();

  /// Like [read], with lyrics and [TagSource]. Throws [TagReadException].
  Future<NativeTags> readFull(String path) {
    final completer = Completer<NativeTags>();
    _pending.add((path, completer));
    if (!_flushScheduled) {
      _flushScheduled = true;
      scheduleMicrotask(_flush);
    }
    return completer.future;
  }

  Future<void> _flush() async {
    _flushScheduled = false;
    while (_pending.isNotEmpty) {
      final n = _pending.length < maxBatch ? _pending.length : maxBatch;
      final batch = _pending.sublist(0, n);
      _pending.removeRange(0, n);
      try {
        final results = await readBatch([for (final (p, _) in batch) p]);
        for (var i = 0; i < batch.length; i++) {
          final r = results[i];
          final c = batch[i].$2;
          if (r.ok) {
            c.complete(r.tags);
          } else {
            c.completeError(TagReadException(r.path, r.error!));
          }
        }
      } catch (e, st) {
        for (final (path, c) in batch) {
          c.completeError(e is TagReadException ? e : TagReadException(path, '$e'), st);
        }
      }
    }
  }

  /// One result per input path, in order (duplicates included). Large inputs are split into [maxBatch] calls.
  Future<List<TagReadResult>> readBatch(List<String> paths) async {
    final out = <TagReadResult>[];
    for (var i = 0; i < paths.length; i += maxBatch) {
      final chunk = paths.sublist(i, i + maxBatch > paths.length ? paths.length : i + maxBatch);
      final raw = await _channel.invokeMethod<List<Object?>>('readTags', {'paths': chunk});
      for (var j = 0; j < chunk.length; j++) {
        out.add(raw != null && j < raw.length ? TagReadResult.fromMap(raw[j], chunk[j]) : _missing(chunk[j]));
      }
    }
    return out;
  }

  /// Embedded cover as a cached JPEG (longer side ≤ [maxPx]); null when the file has none.
  Future<String?> extractCover(String path, {int maxPx = 512}) =>
      _channel.invokeMethod<String>('extractCover', {'path': path, 'maxPx': maxPx});

  /// Deletes cached covers; returns how many files were removed.
  Future<int> clearCoverCache() async => await _channel.invokeMethod<int>('clearCoverCache') ?? 0;
}

TagReadResult _missing(String path) => TagReadResult.failure(path, 'no result');

EmbeddedChapter? _chapter(Object? raw) {
  if (raw is! Map) return null;
  final start = _intOrNull(raw['startMs']);
  if (start == null) return null;
  return EmbeddedChapter(title: _str(raw['title']), startMs: start, endMs: _intOrNull(raw['endMs']));
}

String _str(Object? v) => v is String ? v : '';

int? _intOrNull(Object? v) => v is int ? v : (v is num ? v.toInt() : null);

double? _doubleOrNull(Object? v) => v is num ? v.toDouble() : null;
