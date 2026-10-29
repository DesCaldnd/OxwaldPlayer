/// Characters not allowed in file names on common file systems (FAT/exFAT on SD cards included).
final RegExp _illegal = RegExp(r'[<>:"/\\|?*\x00-\x1f]');

/// Max length of one path segment (runes); names stay well below the 255-byte limit even in Cyrillic.
const int maxSegmentLength = 80;

/// A safe single file or directory name: illegal characters → `_`, whitespace collapsed, no leading/trailing dots or
/// spaces, never empty / `.` / `..`.
String sanitizeFileName(String input, {String fallback = '_'}) {
  var s = input.replaceAll(_illegal, '_').replaceAll(RegExp(r'\s+'), ' ').trim();
  s = s.replaceAll(RegExp(r'^[.\s]+|[.\s]+$'), '');
  final runes = s.runes.toList();
  if (runes.length > maxSegmentLength) s = String.fromCharCodes(runes.take(maxSegmentLength)).trimRight();
  return s.isEmpty ? fallback : s;
}

/// `<musicRoot>/OxwaldPlayer/<artist>/<album>/<NN - title>.<ext>` (track number prefix only when known).
String downloadPath({
  required String musicRoot,
  required String artist,
  required String album,
  required String title,
  int? trackNo,
  String ext = 'mp3',
}) {
  final root = musicRoot.endsWith('/') ? musicRoot.substring(0, musicRoot.length - 1) : musicRoot;
  final no = trackNo == null ? '' : '${trackNo.toString().padLeft(2, '0')} - ';
  final cleanExt = sanitizeFileName(ext, fallback: 'mp3');
  return '$root/OxwaldPlayer/${sanitizeFileName(artist, fallback: 'Unknown artist')}/'
      '${sanitizeFileName(album, fallback: 'Singles')}/${sanitizeFileName('$no$title', fallback: 'track')}.$cleanExt';
}
