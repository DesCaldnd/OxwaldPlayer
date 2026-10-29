import 'package:oxwald_core/oxwald_core.dart';

import '../../../domain/tag_editor.dart';

/// The value of [key] in [t]: a String (possibly empty) or an int?.
Object? tagValueOf(Track t, TagKey key) => switch (key) {
  TagKey.title => t.title,
  TagKey.artist => t.artist,
  TagKey.albumArtist => t.albumArtist,
  TagKey.album => t.album,
  TagKey.year => t.year,
  TagKey.genre => t.genre,
  TagKey.trackNo => t.trackNo,
  TagKey.discNo => t.discNo,
};

/// Canonical form used for comparing: trimmed non-empty string, positive int, else null.
Object? normalizeTagValue(TagKey key, Object? v) {
  if (key.numeric) return v is int && v > 0 ? v : null;
  if (v is! String) return null;
  final s = v.trim();
  return s.isEmpty ? null : s;
}

/// Display text of a value (empty for "no value").
String tagText(TagKey key, Object? v, {int pad = 0}) {
  final n = normalizeTagValue(key, v);
  if (n == null) return '';
  return n is int && pad > 0 ? n.toString().padLeft(pad, '0') : n.toString();
}

/// Parses digits; null when [text] is not a plain non-negative integer.
int? parseNumber(String text) {
  final s = text.trim();
  if (s.isEmpty || s.length > 9 || !RegExp(r'^\d+$').hasMatch(s)) return null;
  return int.parse(s);
}

/// File name without directory and extension («01 - Song.mp3» → «01 - Song»).
String baseNameOf(String path) {
  final slash = path.lastIndexOf('/');
  final name = slash < 0 ? path : path.substring(slash + 1);
  final dot = name.lastIndexOf('.');
  if (dot > 0 && RegExp(r'^[A-Za-z0-9]{1,5}$').hasMatch(name.substring(dot + 1))) return name.substring(0, dot);
  return name;
}

/// [t] with [fields] applied the way the database stores them (empty string / null for removed values).
Track applyTagFields(Track t, Map<TagKey, Object?> fields) {
  String str(TagKey k, String old) => fields.containsKey(k) ? (normalizeTagValue(k, fields[k]) as String?) ?? '' : old;
  int? num(TagKey k, int? old) => fields.containsKey(k) ? normalizeTagValue(k, fields[k]) as int? : old;
  var title = str(TagKey.title, t.title);
  if (title.isEmpty) title = baseNameOf(t.path);
  return Track(
    id: t.id,
    path: t.path,
    size: t.size,
    mtime: t.mtime,
    headHash: t.headHash,
    durationMs: t.durationMs,
    title: title,
    artist: str(TagKey.artist, t.artist),
    albumArtist: str(TagKey.albumArtist, t.albumArtist),
    album: str(TagKey.album, t.album),
    year: num(TagKey.year, t.year),
    genre: str(TagKey.genre, t.genre),
    trackNo: num(TagKey.trackNo, t.trackNo),
    discNo: num(TagKey.discNo, t.discNo),
    format: t.format,
    bitrate: t.bitrate,
    sampleRate: t.sampleRate,
    coverRef: t.coverRef,
    folderId: t.folderId,
    kind: t.kind,
    kindManual: t.kindManual,
    hidden: t.hidden,
    drmProtected: t.drmProtected,
    addedAt: t.addedAt,
  );
}
