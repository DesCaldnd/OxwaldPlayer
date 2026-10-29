/// M3U / M3U8 playlist parsing (§10.1). Pure Dart.
library;

import 'dart:convert';

/// How an entry's location should be interpreted.
enum M3uLocationKind {
  /// POSIX absolute path (`/storage/…`), also from a `file://` URI.
  absolute,

  /// Relative to the playlist file's directory (`Music/a.mp3`, `..\a.mp3`).
  relative,

  /// Absolute path of another OS (`C:\Music\a.mp3`, `\\server\share\a.mp3`):
  /// only the file name and the tags can match.
  foreign,

  /// A URL with a non-file scheme (`http://`, `content://`…): never resolved.
  url,
}

/// One playlist entry.
class M3uEntry {
  const M3uEntry({
    required this.location,
    required this.raw,
    required this.kind,
    this.durationMs,
    this.title,
    this.artist,
    this.album,
  });

  /// Normalized location: forward slashes, `file://` decoded; for
  /// [M3uLocationKind.url] the raw line.
  final String location;

  /// The line as written in the file (trimmed).
  final String raw;
  final M3uLocationKind kind;

  /// From `#EXTINF`; null when absent or `-1`.
  final int? durationMs;

  /// Title part of `#EXTINF` (`Artist - Title` is split).
  final String? title;

  /// Artist part of `#EXTINF` or `#EXTART`.
  final String? artist;

  /// From `#EXTALB`.
  final String? album;

  /// Last path segment of [location].
  String get fileName {
    final i = location.lastIndexOf('/');
    return i < 0 ? location : location.substring(i + 1);
  }

  @override
  String toString() => 'M3uEntry($raw)';
}

/// A parsed playlist.
class M3uPlaylist {
  const M3uPlaylist({required this.entries, this.extended = false, this.name});

  final List<M3uEntry> entries;

  /// The file starts with `#EXTM3U`.
  final bool extended;

  /// From `#PLAYLIST:`.
  final String? name;
}

/// Lenient M3U/M3U8 parser.
///
/// Handles a UTF-8 BOM, CRLF/CR/LF line ends, blank lines, comments,
/// `#EXTINF:<seconds> [attributes],<Artist - Title>` (duration `-1` or `0` =
/// unknown; decimal seconds allowed), `#EXTART`, `#EXTALB`, `#PLAYLIST`,
/// absolute and relative paths with `/` or `\`, Windows drive/UNC paths and
/// `file://` URIs (percent-decoded; `file://localhost/…`, `file:/…`).
abstract final class M3uParser {
  static final _scheme = RegExp(r'^([a-zA-Z][a-zA-Z0-9+.\-]+):');
  static final _drive = RegExp(r'^[a-zA-Z]:([\\/]|$)');
  static final _duration = RegExp(r'^\s*(-?\d+(?:\.\d+)?)');
  static const _separators = [' - ', ' – ', ' — '];

  /// Decodes playlist bytes: UTF-8 (BOM optional), UTF-16 with a BOM, and
  /// Windows-1251 as the fallback for non-UTF-8 legacy `.m3u` files.
  static String decode(List<int> bytes) {
    if (bytes.length >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF) {
      return utf8.decode(bytes.sublist(3), allowMalformed: true);
    }
    if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) return _utf16(bytes, littleEndian: true);
    if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) return _utf16(bytes, littleEndian: false);
    try {
      return utf8.decode(bytes);
    } on FormatException {
      return decodeCp1251(bytes);
    }
  }

  static String _utf16(List<int> bytes, {required bool littleEndian}) {
    final units = <int>[];
    for (var i = 2; i + 1 < bytes.length; i += 2) {
      units.add(littleEndian ? bytes[i] | bytes[i + 1] << 8 : bytes[i] << 8 | bytes[i + 1]);
    }
    return String.fromCharCodes(units);
  }

  /// Parses playlist text (a leading U+FEFF is ignored).
  static M3uPlaylist parse(String content) {
    var text = content;
    if (text.startsWith('\uFEFF')) text = text.substring(1);
    final lines = text.split(RegExp(r'\r\n|\r|\n'));
    final entries = <M3uEntry>[];
    var extended = false;
    String? name;
    int? duration;
    String? title, artist, album;
    var first = true;
    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final isFirst = first;
      first = false;
      if (line.startsWith('#')) {
        final upper = line.toUpperCase();
        if (upper.startsWith('#EXTM3U')) {
          if (isFirst) extended = true;
        } else if (upper.startsWith('#EXTINF:')) {
          final info = _extinf(line.substring(8));
          duration = info.durationMs;
          title = info.title;
          if (info.artist != null) artist = info.artist;
        } else if (upper.startsWith('#EXTART:')) {
          artist = _nonEmpty(line.substring(8));
        } else if (upper.startsWith('#EXTALB:')) {
          album = _nonEmpty(line.substring(8));
        } else if (upper.startsWith('#PLAYLIST:')) {
          name = _nonEmpty(line.substring(10));
        }
        continue;
      }
      final (kind, location) = parseLocation(line);
      entries.add(
        M3uEntry(
          location: location,
          raw: line,
          kind: kind,
          durationMs: duration,
          title: title,
          artist: artist,
          album: album,
        ),
      );
      duration = null;
      title = artist = album = null;
    }
    return M3uPlaylist(entries: entries, extended: extended, name: name);
  }

  static String? _nonEmpty(String s) {
    final t = s.trim();
    return t.isEmpty ? null : t;
  }

  static ({int? durationMs, String? title, String? artist}) _extinf(String body) {
    final m = _duration.firstMatch(body);
    int? durationMs;
    if (m != null) {
      final ms = (double.parse(m.group(1)!) * 1000).round();
      if (ms > 0) durationMs = ms;
    }
    // Attributes (`tvg-id="a,b"`) may contain commas: the title starts after
    // the first comma outside quotes.
    var inQuotes = false;
    var comma = -1;
    for (var i = 0; i < body.length; i++) {
      final c = body[i];
      if (c == '"') inQuotes = !inQuotes;
      if (c == ',' && !inQuotes) {
        comma = i;
        break;
      }
    }
    final display = comma < 0 ? null : _nonEmpty(body.substring(comma + 1));
    if (display == null) return (durationMs: durationMs, title: null, artist: null);
    for (final sep in _separators) {
      final i = display.indexOf(sep);
      if (i > 0) {
        final artist = _nonEmpty(display.substring(0, i));
        final title = _nonEmpty(display.substring(i + sep.length));
        if (artist != null && title != null) return (durationMs: durationMs, title: title, artist: artist);
      }
    }
    return (durationMs: durationMs, title: display, artist: null);
  }

  /// Classifies one location line and normalizes it (see [M3uEntry.location]).
  static (M3uLocationKind, String) parseLocation(String line) {
    final s = line.trim();
    if (_drive.hasMatch(s)) return (M3uLocationKind.foreign, s.replaceAll(r'\', '/'));
    if (s.startsWith(r'\\')) return (M3uLocationKind.foreign, s.replaceAll(r'\', '/'));
    final scheme = _scheme.firstMatch(s);
    if (scheme != null) {
      if (scheme.group(1)!.toLowerCase() != 'file') return (M3uLocationKind.url, s);
      return _fileUri(s.substring(5));
    }
    final path = s.replaceAll(r'\', '/');
    return (path.startsWith('/') ? M3uLocationKind.absolute : M3uLocationKind.relative, path);
  }

  static (M3uLocationKind, String) _fileUri(String rest) {
    var p = rest;
    if (p.startsWith('//')) {
      // file://host/path — the authority is dropped (localhost or empty).
      final slash = p.indexOf('/', 2);
      p = slash < 0 ? '/' : p.substring(slash);
    }
    p = _percentDecode(p.replaceAll(r'\', '/'));
    // file:///C:/Music/a.mp3
    if (RegExp(r'^/[a-zA-Z]:(/|$)').hasMatch(p)) return (M3uLocationKind.foreign, p.substring(1));
    if (!p.startsWith('/')) return (M3uLocationKind.relative, p);
    return (M3uLocationKind.absolute, p);
  }

  static String _percentDecode(String s) {
    if (!s.contains('%')) return s;
    try {
      return Uri.decodeComponent(s);
    } catch (_) {
      // Bad escapes (`%zz`) or escaped bytes that are not UTF-8.
      return s;
    }
  }
}

/// Windows-1251 decoding (bytes ≥ 0x80 map to Cyrillic and punctuation).
String decodeCp1251(List<int> bytes) {
  final buf = StringBuffer();
  for (final b in bytes) {
    buf.writeCharCode(b < 0x80 ? b : _cp1251High.codeUnitAt(b - 0x80));
  }
  return buf.toString();
}

// 0x80…0xFF of Windows-1251 (0x98 is undefined → U+FFFD).
const _cp1251High =
    'ЂЃ‚ѓ„…†‡€‰Љ‹ЊЌЋЏђ‘’“”•–—\uFFFD™љ›њќћџ\u00A0ЎўЈ¤Ґ¦§Ё©Є«¬\u00AD®Ї°±Ііґµ¶·ё№є»јЅѕї'
    'АБВГДЕЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯабвгдежзийклмнопрстуфхцчшщъыьэюя';
