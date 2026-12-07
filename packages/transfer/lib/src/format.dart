import 'dart:convert';
import 'dart:typed_data';

import 'package:oxwald_core/oxwald_core.dart';

/// Current `.oxbak` format version (manifest `formatVersion`).
const oxbakFormatVersion = 1;

const manifestEntry = 'manifest.json';
const tracksEntry = 'data/tracks.json';
const eventsEntry = 'data/events.json';
const ratingsEntry = 'data/ratings.json';
const playlistsEntry = 'data/playlists.json';
const queueEntry = 'data/queue.json';
const booksEntry = 'data/books.json';
const settingsEntry = 'data/settings.json';
const embeddingsEntry = 'embeddings.bin';
const audioPrefix = 'audio/';

/// Local recovery state for audiobook files the device has yet to index.
const pendingBookRestoresKey = 'device.transfer.pending_books';

bool isInternalDeviceSetting(String key) =>
    key == pendingBookRestoresKey || key.startsWith('device.sync.rating.') || key.startsWith('device.integrations.');

/// Settings that describe the source device (library roots); exported as a
/// hint and never applied automatically.
bool isDeviceSetting(String key) =>
    key == 'library.scan_roots' || key == 'library.folder_blacklist' || key.startsWith('device.');

/// Base of all archive problems.
class BackupException implements Exception {
  const BackupException(this.message);

  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// Structurally invalid archive (not a ZIP, missing/odd entries, bad JSON).
class BackupFormatException extends BackupException {
  const BackupFormatException(super.message);
}

/// Content does not match the checksum recorded in the manifest.
class BackupCorruptException extends BackupException {
  const BackupCorruptException(this.entry, super.message);

  final String entry;
}

/// Archive written by a newer app.
class UnsupportedBackupVersion extends BackupException {
  const UnsupportedBackupVersion(this.version) : super('unsupported .oxbak version');

  final int version;
}

/// Manifest record of one archive entry.
class ManifestEntry {
  const ManifestEntry({required this.name, required this.size, required this.sha256});

  factory ManifestEntry.fromJson(Map<String, Object?> j) =>
      ManifestEntry(name: j['name']! as String, size: j['size']! as int, sha256: j['sha256']! as String);

  final String name;

  /// Uncompressed size.
  final int size;
  final String sha256;

  Map<String, Object?> toJson() => {'name': name, 'size': size, 'sha256': sha256};
}

/// `manifest.json`: written as the last entry (checksums are known only after
/// the data was streamed).
class Manifest {
  const Manifest({
    required this.formatVersion,
    required this.appVersion,
    required this.createdAt,
    required this.device,
    required this.counts,
    required this.entries,
  });

  factory Manifest.fromJson(Map<String, Object?> j) {
    try {
      return Manifest(
        formatVersion: j['formatVersion']! as int,
        appVersion: j['appVersion']! as String,
        createdAt: j['createdAt']! as int,
        device: j['device']! as String,
        counts: (j['counts']! as Map).cast<String, int>(),
        entries: [for (final e in j['entries']! as List<Object?>) ManifestEntry.fromJson((e! as Map).cast())],
      );
    } on TypeError {
      throw const BackupFormatException('manifest.json has an unexpected shape');
    }
  }

  final int formatVersion;
  final String appVersion;

  /// ms since epoch.
  final int createdAt;
  final String device;

  /// tracks, events, ratings, playlists, playlistItems, books, bookmarks, embeddings, settings, audioFiles,
  /// audioBytes.
  final Map<String, int> counts;
  final List<ManifestEntry> entries;

  ManifestEntry? entry(String name) {
    for (final e in entries) {
      if (e.name == name) return e;
    }
    return null;
  }

  Map<String, Object?> toJson() => {
    'format': 'oxbak',
    'formatVersion': formatVersion,
    'appVersion': appVersion,
    'createdAt': createdAt,
    'device': device,
    'counts': counts,
    'entries': [for (final e in entries) e.toJson()],
  };
}

/// Track identity as stored in the catalog (§11.2.2).
class CatalogTrack {
  const CatalogTrack({
    required this.id,
    required this.path,
    required this.size,
    required this.headHash,
    required this.durationMs,
    required this.title,
    this.artist = '',
    this.albumArtist = '',
    this.album = '',
    this.year,
    this.genre = '',
    this.trackNo,
    this.discNo,
    this.format = '',
    this.kind = TrackKind.music,
    this.kindManual = false,
    this.hidden = false,
    this.audio,
  });

  factory CatalogTrack.fromTrack(Track t, {String? audio}) => CatalogTrack(
    id: t.id,
    path: t.path,
    size: t.size,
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
    kind: t.kind,
    kindManual: t.kindManual,
    hidden: t.hidden,
    audio: audio,
  );

  factory CatalogTrack.fromJson(Map<String, Object?> j) => CatalogTrack(
    id: j['id']! as int,
    path: j['path']! as String,
    size: j['size']! as int,
    headHash: j['headHash'] as String?,
    durationMs: j['durationMs']! as int,
    title: j['title']! as String,
    artist: j['artist'] as String? ?? '',
    albumArtist: j['albumArtist'] as String? ?? '',
    album: j['album'] as String? ?? '',
    year: j['year'] as int?,
    genre: j['genre'] as String? ?? '',
    trackNo: j['trackNo'] as int?,
    discNo: j['discNo'] as int?,
    format: j['format'] as String? ?? '',
    kind: enumByName(TrackKind.values, j['kind'], 'kind'),
    kindManual: j['kindManual'] as bool? ?? false,
    hidden: j['hidden'] as bool? ?? false,
    audio: j['audio'] as String?,
  );

  /// Id on the source device; events, playlists etc. refer to it.
  final int id;
  final String path;
  final int size;
  final String? headHash;
  final int durationMs;
  final String title;
  final String artist;
  final String albumArtist;
  final String album;
  final int? year;
  final String genre;
  final int? trackNo;
  final int? discNo;
  final String format;
  final TrackKind kind;
  final bool kindManual;
  final bool hidden;

  /// Archive entry holding the audio file, when it was included.
  final String? audio;

  Map<String, Object?> toJson() => {
    'id': id,
    'path': path,
    'size': size,
    if (headHash != null) 'headHash': headHash,
    'durationMs': durationMs,
    'title': title,
    'artist': artist,
    'albumArtist': albumArtist,
    'album': album,
    if (year != null) 'year': year,
    'genre': genre,
    if (trackNo != null) 'trackNo': trackNo,
    if (discNo != null) 'discNo': discNo,
    'format': format,
    'kind': kind.name,
    'kindManual': kindManual,
    'hidden': hidden,
    if (audio != null) 'audio': audio,
  };
}

/// Playlist with its items as source track ids, in order.
class BackupPlaylist {
  const BackupPlaylist({
    required this.name,
    required this.isAuto,
    required this.createdAt,
    required this.updatedAt,
    required this.trackIds,
    this.cover,
    this.rule,
  });

  factory BackupPlaylist.fromJson(Map<String, Object?> j) => BackupPlaylist(
    name: j['name']! as String,
    isAuto: j['isAuto']! as bool,
    createdAt: j['createdAt']! as int,
    updatedAt: j['updatedAt']! as int,
    trackIds: [for (final i in j['items']! as List<Object?>) i! as int],
    cover: j['cover'] as String?,
    rule: j['rule'] as String?,
  );

  final String name;
  final bool isAuto;
  final int createdAt;
  final int updatedAt;
  final List<int> trackIds;
  final String? cover;
  final String? rule;

  Map<String, Object?> toJson() => {
    'name': name,
    'isAuto': isAuto,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    'items': trackIds,
    if (cover != null) 'cover': cover,
    if (rule != null) 'rule': rule,
  };
}

/// Book with progress, chapters and bookmarks.
class BackupBook {
  const BackupBook({
    required this.title,
    required this.author,
    required this.totalMs,
    required this.speed,
    required this.status,
    required this.positionMs,
    required this.chapterIdx,
    required this.updatedAt,
    required this.chapters,
    required this.bookmarks,
    this.cover,
  });

  factory BackupBook.fromJson(Map<String, Object?> j) => BackupBook(
    title: j['title']! as String,
    author: j['author']! as String,
    totalMs: j['totalMs']! as int,
    speed: (j['speed']! as num).toDouble(),
    status: enumByName(BookStatus.values, j['status'], 'status'),
    positionMs: j['positionMs']! as int,
    chapterIdx: j['chapterIdx']! as int,
    updatedAt: j['updatedAt']! as int,
    cover: j['cover'] as String?,
    chapters: [
      for (final c in j['chapters']! as List<Object?>) BackupChapter.fromJson((c! as Map).cast<String, Object?>()),
    ],
    bookmarks: [
      for (final c in j['bookmarks']! as List<Object?>) BackupBookmark.fromJson((c! as Map).cast<String, Object?>()),
    ],
  );

  final String title;
  final String author;
  final int totalMs;
  final double speed;
  final BookStatus status;
  final int positionMs;
  final int chapterIdx;
  final int updatedAt;
  final String? cover;
  final List<BackupChapter> chapters;
  final List<BackupBookmark> bookmarks;

  Map<String, Object?> toJson() => {
    'title': title,
    'author': author,
    'totalMs': totalMs,
    'speed': speed,
    'status': status.name,
    'positionMs': positionMs,
    'chapterIdx': chapterIdx,
    'updatedAt': updatedAt,
    if (cover != null) 'cover': cover,
    'chapters': [for (final c in chapters) c.toJson()],
    'bookmarks': [for (final b in bookmarks) b.toJson()],
  };
}

class BackupChapter {
  const BackupChapter({
    required this.idx,
    required this.title,
    required this.startMs,
    required this.endMs,
    this.trackId,
  });

  factory BackupChapter.fromJson(Map<String, Object?> j) => BackupChapter(
    idx: j['idx']! as int,
    title: j['title']! as String,
    startMs: j['startMs']! as int,
    endMs: j['endMs']! as int,
    trackId: j['trackId'] as int?,
  );

  final int idx;
  final String title;
  final int startMs;
  final int endMs;

  /// Source track id.
  final int? trackId;

  Map<String, Object?> toJson() => {
    'idx': idx,
    'title': title,
    'startMs': startMs,
    'endMs': endMs,
    if (trackId != null) 'trackId': trackId,
  };
}

class BackupBookmark {
  const BackupBookmark({required this.positionMs, required this.note, required this.createdAt});

  factory BackupBookmark.fromJson(Map<String, Object?> j) => BackupBookmark(
    positionMs: j['positionMs']! as int,
    note: j['note']! as String,
    createdAt: j['createdAt']! as int,
  );

  final int positionMs;
  final String note;
  final int createdAt;

  Map<String, Object?> toJson() => {'positionMs': positionMs, 'note': note, 'createdAt': createdAt};
}

/// The persisted queue. JSON payloads are opaque except `track_id` of items
/// and `seeds` which the importer remaps to target ids.
class BackupQueue {
  const BackupQueue({
    required this.itemsJson,
    required this.currentIdx,
    required this.modesJson,
    required this.positionMs,
    this.shuffleItemsJson,
    this.seedsJson,
    this.seenUntil,
  });

  factory BackupQueue.fromJson(Map<String, Object?> j) => BackupQueue(
    itemsJson: j['items']! as String,
    shuffleItemsJson: j['shuffleItems'] as String?,
    currentIdx: j['currentIdx']! as int,
    seedsJson: j['seeds'] as String?,
    seenUntil: j['seenUntil'] as int?,
    modesJson: j['modes']! as String,
    positionMs: j['positionMs']! as int,
  );

  final String itemsJson;
  final String? shuffleItemsJson;
  final int currentIdx;
  final String? seedsJson;
  final int? seenUntil;
  final String modesJson;
  final int positionMs;

  Map<String, Object?> toJson() => {
    'items': itemsJson,
    if (shuffleItemsJson != null) 'shuffleItems': shuffleItemsJson,
    'currentIdx': currentIdx,
    if (seedsJson != null) 'seeds': seedsJson,
    if (seenUntil != null) 'seenUntil': seenUntil,
    'modes': modesJson,
    'positionMs': positionMs,
  };
}

/// Settings split into portable values and device-specific hints.
class BackupSettings {
  const BackupSettings({this.values = const {}, this.deviceHints = const {}});

  factory BackupSettings.fromJson(Map<String, Object?> j) => BackupSettings(
    values: (j['values']! as Map).cast<String, String>(),
    deviceHints: (j['deviceHints']! as Map).cast<String, String>(),
  );

  final Map<String, String> values;
  final Map<String, String> deviceHints;

  Map<String, Object?> toJson() => {'values': values, 'deviceHints': deviceHints};
}

/// Vector blobs of one track (float16 little-endian, as stored).
class BackupEmbedding {
  const BackupEmbedding({
    required this.trackId,
    required this.backbone,
    required this.mood,
    required this.style,
    required this.valence,
    required this.arousal,
    required this.modelVer,
    required this.analyzedAt,
  });

  /// Source track id.
  final int trackId;
  final Uint8List backbone;
  final Uint8List mood;
  final Uint8List style;
  final double valence;
  final double arousal;
  final String modelVer;
  final int analyzedAt;
}

/// Looks up an enum value by name, failing with [BackupFormatException].
E enumByName<E extends Enum>(List<E> values, Object? name, String what) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  throw BackupFormatException('unknown $what "$name"');
}

// ------------------------------------------------------------------ events

Map<String, Object?> eventToJson(PlayEvent e) {
  final c = e.context;
  return {
    'id': e.id,
    't': e.trackId,
    's': e.startedAt,
    'e': e.endedAt,
    'p': e.playedMs,
    'd': e.durationMs,
    if (e.exitPositionMs != null) 'x': e.exitPositionMs,
    'r': e.endReason.name,
    'src': e.source.name,
    if (e.speed != 1.0) 'sp': e.speed,
    if (c != null)
      'c': [
        c.dayPart.name,
        c.hour,
        c.dayType.name,
        c.season.name,
        c.dayOfYear,
        c.weather.name,
        c.temperatureBucket,
        c.isDark,
        c.place.name,
        c.output.name,
      ],
  };
}

PlayEvent eventFromJson(Map<String, Object?> j) {
  final c = j['c'] as List<Object?>?;
  return PlayEvent(
    id: j['id']! as String,
    trackId: j['t']! as int,
    startedAt: j['s']! as int,
    endedAt: j['e']! as int,
    playedMs: j['p']! as int,
    durationMs: j['d']! as int,
    exitPositionMs: j['x'] as int?,
    endReason: enumByName(EndReason.values, j['r'], 'end reason'),
    source: enumByName(PlaySource.values, j['src'], 'play source'),
    speed: (j['sp'] as num?)?.toDouble() ?? 1.0,
    context: c == null
        ? null
        : ListeningContext(
            dayPart: enumByName(DayPart.values, c[0], 'day part'),
            hour: c[1]! as int,
            dayType: enumByName(DayType.values, c[2], 'day type'),
            season: enumByName(Season.values, c[3], 'season'),
            dayOfYear: c[4]! as int,
            weather: enumByName(Weather.values, c[5], 'weather'),
            temperatureBucket: c[6] as int?,
            isDark: c[7] as bool?,
            place: enumByName(Place.values, c[8], 'place'),
            output: enumByName(AudioOutput.values, c[9], 'audio output'),
          ),
  );
}

// -------------------------------------------------------------- embeddings

const _embMagic = 0x4D45584F; // "OXEM" little-endian

/// `embeddings.bin`: u32 magic "OXEM", u32 version, u32 count, then per
/// record: u32 catalog index (position in tracks.json), u32 lengths of
/// backbone/mood/style blobs, f64 valence, f64 arousal, i64 analyzedAt,
/// u16 modelVer length, modelVer UTF-8, the three blobs. Little-endian.
Uint8List encodeEmbeddings(List<BackupEmbedding> list, Map<int, int> indexOfTrack) {
  final out = BytesBuilder(copy: false);
  final head = ByteData(12)
    ..setUint32(0, _embMagic, Endian.little)
    ..setUint32(4, 1, Endian.little)
    ..setUint32(8, list.length, Endian.little);
  out.add(head.buffer.asUint8List());
  for (final e in list) {
    final ver = utf8.encode(e.modelVer);
    final h = ByteData(42)
      ..setUint32(0, indexOfTrack[e.trackId]!, Endian.little)
      ..setUint32(4, e.backbone.length, Endian.little)
      ..setUint32(8, e.mood.length, Endian.little)
      ..setUint32(12, e.style.length, Endian.little)
      ..setFloat64(16, e.valence, Endian.little)
      ..setFloat64(24, e.arousal, Endian.little)
      ..setInt64(32, e.analyzedAt, Endian.little)
      ..setUint16(40, ver.length, Endian.little);
    out.add(h.buffer.asUint8List());
    out.add(ver);
    out.add(e.backbone);
    out.add(e.mood);
    out.add(e.style);
  }
  return out.toBytes();
}

/// Inverse of [encodeEmbeddings]; [trackIdAt] maps a catalog index to the
/// source track id.
List<BackupEmbedding> decodeEmbeddings(Uint8List data, int Function(int index) trackIdAt, int trackCount) {
  try {
    final b = ByteData.sublistView(data);
    if (data.length < 12 || b.getUint32(0, Endian.little) != _embMagic) {
      throw const BackupFormatException('embeddings.bin: bad magic');
    }
    if (b.getUint32(4, Endian.little) != 1) throw const BackupFormatException('embeddings.bin: bad version');
    final n = b.getUint32(8, Endian.little);
    final out = <BackupEmbedding>[];
    var p = 12;
    for (var i = 0; i < n; i++) {
      final idx = b.getUint32(p, Endian.little);
      if (idx >= trackCount) throw const BackupFormatException('embeddings.bin: bad track index');
      final lb = b.getUint32(p + 4, Endian.little);
      final lm = b.getUint32(p + 8, Endian.little);
      final ls = b.getUint32(p + 12, Endian.little);
      final lv = b.getUint16(p + 40, Endian.little);
      final valence = b.getFloat64(p + 16, Endian.little);
      final arousal = b.getFloat64(p + 24, Endian.little);
      final at = b.getInt64(p + 32, Endian.little);
      p += 42;
      if (p + lv + lb + lm + ls > data.length) throw const BackupFormatException('embeddings.bin: truncated');
      final ver = utf8.decode(data.sublist(p, p + lv));
      p += lv;
      Uint8List take(int len) {
        final s = Uint8List.fromList(data.sublist(p, p + len));
        p += len;
        return s;
      }

      out.add(
        BackupEmbedding(
          trackId: trackIdAt(idx),
          backbone: take(lb),
          mood: take(lm),
          style: take(ls),
          valence: valence,
          arousal: arousal,
          modelVer: ver,
          analyzedAt: at,
        ),
      );
    }
    return out;
  } on RangeError {
    throw const BackupFormatException('embeddings.bin: truncated');
  }
}
