/// M3U8 export (§10.1). Pure Dart.
library;

import 'package:oxwald_core/oxwald_core.dart';

import '../scan/scan_paths.dart';

/// How exported entries reference files.
enum M3uPathMode {
  /// Relative to the export directory (`../Music/a.mp3`): survives copying
  /// the folder tree to another device.
  relative,

  /// Absolute paths as stored in the library.
  absolute,
}

/// Writes extended M3U8 (UTF-8 text, LF line ends, no BOM).
abstract final class M3uWriter {
  /// `#EXTM3U`, optional `#PLAYLIST:<name>`, then `#EXTINF:<sec>,<Artist - Title>`
  /// and the path for each track. Unknown durations are written as `-1`.
  /// [exportDir] is required for [M3uPathMode.relative].
  static String write(
    List<Track> tracks, {
    String? name,
    M3uPathMode mode = M3uPathMode.relative,
    String? exportDir,
    PathNormalizer normalizer = const PathNormalizer(),
  }) {
    if (mode == M3uPathMode.relative && exportDir == null) {
      throw ArgumentError.notNull('exportDir');
    }
    final dir = exportDir == null ? null : normalizer.normalize(exportDir);
    final buf = StringBuffer('#EXTM3U\n');
    final n = _oneLine(name ?? '');
    if (n.isNotEmpty) buf.write('#PLAYLIST:$n\n');
    for (final t in tracks) {
      final secs = t.durationMs > 0 ? (t.durationMs / 1000).round() : -1;
      final title = _oneLine(t.title.isNotEmpty ? t.title : stem(t.path));
      final artist = _oneLine(t.displayArtist);
      buf.write('#EXTINF:$secs,${artist.isEmpty ? title : '$artist - $title'}\n');
      final path = normalizer.normalize(t.path);
      buf.write('${mode == M3uPathMode.absolute ? path : relativePath(dir!, path)}\n');
    }
    return buf.toString();
  }

  static String _oneLine(String s) => s.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();

  /// Safe file name for a playlist called [name] (`<name>.m3u8`): characters
  /// illegal on FAT/Windows are replaced by `_`.
  static String fileNameFor(String name) {
    var base = name.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_').trim();
    base = base.replaceAll(RegExp(r'^\.+'), '');
    if (base.isEmpty) base = 'playlist';
    if (base.length > 120) base = base.substring(0, 120);
    return '$base.m3u8';
  }
}

/// Path of [path] relative to directory [fromDir] (both normalized, absolute).
String relativePath(String fromDir, String path) {
  final from = fromDir.split('/').where((s) => s.isNotEmpty).toList();
  final to = path.split('/').where((s) => s.isNotEmpty).toList();
  var common = 0;
  while (common < from.length && common < to.length && from[common] == to[common]) {
    common++;
  }
  return [for (var i = common; i < from.length; i++) '..', ...to.skip(common)].join('/');
}
