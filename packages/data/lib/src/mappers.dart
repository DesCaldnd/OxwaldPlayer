import 'package:drift/drift.dart';
import 'package:oxwald_core/oxwald_core.dart';

import 'database.dart';

/// Normalizes text for case-insensitive, Cyrillic-safe substring search:
/// lower-cases (Unicode-aware, done in Dart, not by SQLite) and folds `ё`→`е`.
String normalizeForSearch(String s) => s.toLowerCase().replaceAll('ё', 'е').trim();

/// The value stored in `track.search_text` for [t].
String trackSearchText(Track t) =>
    normalizeForSearch([t.title, t.artist, t.albumArtist, t.album, t.path].join('\u0001'));

extension TrackRowMapping on TrackRow {
  Track toModel() => Track(
    id: id,
    path: path,
    size: size,
    mtime: mtime,
    headHash: headHash,
    durationMs: durationMs,
    title: title,
    artist: artist,
    albumArtist: albumArtist,
    album: album,
    year: year,
    genre: genre,
    trackNo: trackNo,
    discNo: discNo,
    format: format,
    bitrate: bitrate,
    sampleRate: sampleRate,
    coverRef: coverRef,
    folderId: folderId,
    kind: kind,
    kindManual: kindManual,
    hidden: hidden,
    drmProtected: drmProtected,
    rgTrackGain: rgTrackGain,
    rgAlbumGain: rgAlbumGain,
    rgTrackPeak: rgTrackPeak,
    rgAlbumPeak: rgAlbumPeak,
    addedAt: addedAt,
  );
}

extension TrackModelMapping on Track {
  /// Companion with all columns; `id` is omitted when `id <= 0`.
  TracksCompanion toCompanion() => TracksCompanion(
    id: id > 0 ? Value(id) : const Value.absent(),
    path: Value(path),
    size: Value(size),
    mtime: Value(mtime),
    headHash: Value(headHash),
    durationMs: Value(durationMs),
    title: Value(title),
    artist: Value(artist),
    albumArtist: Value(albumArtist),
    album: Value(album),
    year: Value(year),
    genre: Value(genre),
    trackNo: Value(trackNo),
    discNo: Value(discNo),
    format: Value(format),
    bitrate: Value(bitrate),
    sampleRate: Value(sampleRate),
    coverRef: Value(coverRef),
    folderId: Value(folderId),
    kind: Value(kind),
    kindManual: Value(kindManual),
    hidden: Value(hidden),
    drmProtected: Value(drmProtected),
    rgTrackGain: Value(rgTrackGain),
    rgAlbumGain: Value(rgAlbumGain),
    rgTrackPeak: Value(rgTrackPeak),
    rgAlbumPeak: Value(rgAlbumPeak),
    addedAt: Value(addedAt),
    searchText: Value(trackSearchText(this)),
  );
}

extension PlayEventRowMapping on PlayEventRow {
  PlayEvent toModel() => PlayEvent(
    id: id,
    trackId: trackId,
    startedAt: startedAt,
    endedAt: endedAt,
    playedMs: playedMs,
    durationMs: durationMs,
    endReason: endReason,
    source: source,
    speed: speed,
    exitPositionMs: exitPositionMs,
    context: _context(),
  );

  ListeningContext? _context() {
    final dp = ctxDaypart, dt = ctxDaytype, s = ctxSeason;
    final h = ctxHour, doy = ctxDoy;
    if (dp == null || dt == null || s == null || h == null || doy == null) {
      return null;
    }
    return ListeningContext(
      dayPart: dp,
      hour: h,
      dayType: dt,
      season: s,
      dayOfYear: doy,
      weather: ctxWeather ?? Weather.unknown,
      temperatureBucket: ctxTemp,
      isDark: ctxDark,
      place: ctxPlace ?? Place.unknown,
      output: ctxOutput ?? AudioOutput.unknown,
    );
  }
}

extension PlayEventModelMapping on PlayEvent {
  PlayEventsCompanion toCompanion() {
    final c = context;
    return PlayEventsCompanion.insert(
      id: id,
      trackId: trackId,
      startedAt: startedAt,
      endedAt: endedAt,
      playedMs: playedMs,
      durationMs: durationMs,
      exitPositionMs: Value(exitPositionMs),
      endReason: endReason,
      source: source,
      speed: Value(speed),
      counted: counted,
      quickSkip: quickSkip,
      ctxDaypart: Value(c?.dayPart),
      ctxHour: Value(c?.hour),
      ctxDaytype: Value(c?.dayType),
      ctxSeason: Value(c?.season),
      ctxDoy: Value(c?.dayOfYear),
      ctxWeather: Value(c?.weather),
      ctxTemp: Value(c?.temperatureBucket),
      ctxDark: Value(c?.isDark),
      ctxPlace: Value(c?.place),
      ctxOutput: Value(c?.output),
    );
  }
}

extension BookRowMapping on BookRow {
  Book toModel() => Book(
    id: id,
    title: title,
    author: author,
    folderId: folderId,
    cover: cover,
    totalMs: totalMs,
    speed: speed,
    status: status,
    positionMs: positionMs,
    chapterIdx: chapterIdx,
    updatedAt: updatedAt,
  );
}

extension BookModelMapping on Book {
  BooksCompanion toCompanion() => BooksCompanion(
    id: id > 0 ? Value(id) : const Value.absent(),
    title: Value(title),
    author: Value(author),
    folderId: Value(folderId),
    cover: Value(cover),
    totalMs: Value(totalMs),
    speed: Value(speed),
    status: Value(status),
    positionMs: Value(positionMs),
    chapterIdx: Value(chapterIdx),
    updatedAt: Value(updatedAt),
  );
}

extension BookChapterRowMapping on BookChapterRow {
  BookChapter toModel() =>
      BookChapter(bookId: bookId, idx: idx, title: title, trackId: trackId, startMs: startMs, endMs: endMs);
}

extension BookmarkRowMapping on BookmarkRow {
  Bookmark toModel() => Bookmark(id: id, bookId: bookId, positionMs: positionMs, note: note, createdAt: createdAt);
}
