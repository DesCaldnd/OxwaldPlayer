import 'enums.dart';

/// A scanned audio file (§12 `track`).
class Track {
  const Track({
    required this.id,
    required this.path,
    required this.size,
    required this.mtime,
    required this.durationMs,
    required this.title,
    this.headHash,
    this.artist = '',
    this.albumArtist = '',
    this.album = '',
    this.year,
    this.genre = '',
    this.trackNo,
    this.discNo,
    this.format = '',
    this.bitrate,
    this.sampleRate,
    this.coverRef,
    this.folderId,
    this.kind = TrackKind.music,
    this.kindManual = false,
    this.hidden = false,
    this.drmProtected = false,
    this.rgTrackGain,
    this.rgAlbumGain,
    this.rgTrackPeak,
    this.rgAlbumPeak,
    required this.addedAt,
  });

  final int id;
  final String path;
  final int size;

  /// Modification time, ms since epoch.
  final int mtime;

  /// Hex SHA-1 of the first 64 KiB (§3.1.3).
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
  final int? bitrate;
  final int? sampleRate;
  final String? coverRef;
  final int? folderId;
  final TrackKind kind;
  final bool kindManual;
  final bool hidden;
  final bool drmProtected;

  /// ReplayGain track gain in dB (relative to the −18 LUFS reference), null when untagged.
  final double? rgTrackGain;

  /// ReplayGain album gain in dB, null when untagged.
  final double? rgAlbumGain;

  /// ReplayGain track peak as linear sample amplitude (1.0 = full scale), null when untagged.
  final double? rgTrackPeak;

  /// ReplayGain album peak (linear), null when untagged.
  final double? rgAlbumPeak;

  /// ms since epoch.
  final int addedAt;

  bool get isBook => kind == TrackKind.book;

  /// Artist shown in lists: track artist, else album artist.
  String get displayArtist => artist.isNotEmpty ? artist : albumArtist;

  String get fileName {
    final i = path.lastIndexOf('/');
    return i < 0 ? path : path.substring(i + 1);
  }

  String get directory {
    final i = path.lastIndexOf('/');
    return i <= 0 ? '/' : path.substring(0, i);
  }

  Track copyWith({
    int? id,
    String? path,
    int? size,
    int? mtime,
    String? headHash,
    int? durationMs,
    String? title,
    String? artist,
    String? albumArtist,
    String? album,
    int? year,
    String? genre,
    int? trackNo,
    int? discNo,
    String? format,
    int? bitrate,
    int? sampleRate,
    String? coverRef,
    int? folderId,
    TrackKind? kind,
    bool? kindManual,
    bool? hidden,
    bool? drmProtected,
    double? rgTrackGain,
    double? rgAlbumGain,
    double? rgTrackPeak,
    double? rgAlbumPeak,
    int? addedAt,
  }) =>
      Track(
        id: id ?? this.id,
        path: path ?? this.path,
        size: size ?? this.size,
        mtime: mtime ?? this.mtime,
        headHash: headHash ?? this.headHash,
        durationMs: durationMs ?? this.durationMs,
        title: title ?? this.title,
        artist: artist ?? this.artist,
        albumArtist: albumArtist ?? this.albumArtist,
        album: album ?? this.album,
        year: year ?? this.year,
        genre: genre ?? this.genre,
        trackNo: trackNo ?? this.trackNo,
        discNo: discNo ?? this.discNo,
        format: format ?? this.format,
        bitrate: bitrate ?? this.bitrate,
        sampleRate: sampleRate ?? this.sampleRate,
        coverRef: coverRef ?? this.coverRef,
        folderId: folderId ?? this.folderId,
        kind: kind ?? this.kind,
        kindManual: kindManual ?? this.kindManual,
        hidden: hidden ?? this.hidden,
        drmProtected: drmProtected ?? this.drmProtected,
        rgTrackGain: rgTrackGain ?? this.rgTrackGain,
        rgAlbumGain: rgAlbumGain ?? this.rgAlbumGain,
        rgTrackPeak: rgTrackPeak ?? this.rgTrackPeak,
        rgAlbumPeak: rgAlbumPeak ?? this.rgAlbumPeak,
        addedAt: addedAt ?? this.addedAt,
      );

  @override
  bool operator ==(Object other) =>
      other is Track &&
      other.id == id &&
      other.path == path &&
      other.size == size &&
      other.mtime == mtime &&
      other.headHash == headHash &&
      other.durationMs == durationMs &&
      other.title == title &&
      other.artist == artist &&
      other.albumArtist == albumArtist &&
      other.album == album &&
      other.year == year &&
      other.genre == genre &&
      other.trackNo == trackNo &&
      other.discNo == discNo &&
      other.format == format &&
      other.bitrate == bitrate &&
      other.sampleRate == sampleRate &&
      other.coverRef == coverRef &&
      other.folderId == folderId &&
      other.kind == kind &&
      other.kindManual == kindManual &&
      other.hidden == hidden &&
      other.drmProtected == drmProtected &&
      other.rgTrackGain == rgTrackGain &&
      other.rgAlbumGain == rgAlbumGain &&
      other.rgTrackPeak == rgTrackPeak &&
      other.rgAlbumPeak == rgAlbumPeak &&
      other.addedAt == addedAt;

  @override
  int get hashCode => Object.hashAll([
        id, path, size, mtime, headHash, durationMs, title, artist, albumArtist, album, year,
        genre, trackNo, discNo, format, bitrate, sampleRate, coverRef, folderId, kind,
        kindManual, hidden, drmProtected, rgTrackGain, rgAlbumGain, rgTrackPeak, rgAlbumPeak, addedAt,
      ]);

  @override
  String toString() => 'Track($id, $artist — $title)';
}
